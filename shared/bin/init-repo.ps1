<#
.SYNOPSIS
  Scaffold a new git repository with agent rules before application code.
.DESCRIPTION
  Creates (or prepares) a repo with AGENTS.md, .github/agent-identities.yml,
  git-pr-workflow skill, worktrees/ layout, and optional Spec Kit + Awesome Copilot.

  Local path rules:
  - Name only (MyApp) → S:\GitHub\<Owner>\MyApp if that folder exists, else .\MyApp under cwd
  - -Parent <dir> forces the parent for name-only creates
  - Full path → that path; -Here → current directory
  - Default Owner: RobbBrock (or env GH_DEFAULT_OWNER); default remote: private

  Help: run with no args, --help, -Help, or -h for the full usage text.
  (PowerShell -? shows this comment-based help.)
.PARAMETER Path
  Project name or absolute/relative path. Ignored when -Here is set.
.PARAMETER Owner
  GitHub owner or org for gh repo create (default RobbBrock or GH_DEFAULT_OWNER).
.PARAMETER Private
  Create a private GitHub repo (default).
.PARAMETER Public
  Create a public GitHub repo.
.PARAMETER SpecKit
  Run `specify init --here` (Spec Kit / Spec-Driven Development).
.PARAMETER SpecKitIntegration
  specify --integration value (default copilot).
.PARAMETER AwesomeCopilot
  Install curated skills from github/awesome-copilot via `gh skill install`.
.PARAMETER AwesomeCopilotAll
  Install all skills from github/awesome-copilot (large).
.PARAMETER AwesomeCopilotSkills
  Explicit skill name list (overrides curated default when -AwesomeCopilot).
.PARAMETER NoRemote
  Skip gh repo create / push.
.PARAMETER Here
  Initialize the current directory instead of creating a child folder.
.PARAMETER Force
  Overwrite existing template files.
.PARAMETER Description
  Optional GitHub repo description.
.PARAMETER Parent
  Parent directory for new projects (default: S:\GitHub\<Owner> if present, else cwd).
.PARAMETER Help
  Show usage (also: -h, -?, --help, or run with no arguments).
.EXAMPLE
  init-repo MyApp -Owner RobbBrock -Private -SpecKit -AwesomeCopilot
.EXAMPLE
  init-repo -Here -Force -SpecKit
.EXAMPLE
  init-repo --help
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string] $Path,

    [string] $Owner = $(if ($env:GH_DEFAULT_OWNER) { $env:GH_DEFAULT_OWNER } else { 'RobbBrock' }),

    [switch] $Private,
    [switch] $Public,
    [switch] $SpecKit,
    [string] $SpecKitIntegration = 'copilot',
    [switch] $AwesomeCopilot,
    [switch] $AwesomeCopilotAll,
    [string[]] $AwesomeCopilotSkills,
    [switch] $NoRemote,
    [switch] $Here,
    [switch] $Force,
    [string] $Description = '',
    [string] $Parent,

    [Alias('h')]
    [switch] $Help,

    # Captures --help / -? and similar when not bound as switches
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]] $RemainingArgs
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-InitRepoUsage {
    $ownerDefault = if ($env:GH_DEFAULT_OWNER) { $env:GH_DEFAULT_OWNER } else { 'RobbBrock' }
    $ownerRoot = "S:\GitHub\$ownerDefault"
    $defaultParent = if (Test-Path -LiteralPath $ownerRoot) { $ownerRoot } else { (Get-Location).Path }

    Write-Host @"
init-repo — scaffold a new git repo with agent rules before application code

USAGE
  init-repo <NameOrPath> [options]
  init-repo -Here [options]
  init-repo --help | -Help | -h | -?

WHERE THE LOCAL REPO IS CREATED
  Name only (e.g. MyApp)
    → <Parent>\MyApp
    Parent default:  $defaultParent
      (uses S:\GitHub\<Owner> when that folder exists; else the current directory)
  Full or relative path (e.g. D:\Code\MyApp or .\MyApp)
    → that path
  -Here
    → current directory (no new folder)

  -Owner only changes GitHub owner/org and the default Parent root
    (default Owner: $ownerDefault, override with env GH_DEFAULT_OWNER).
  -Parent <dir> forces the parent for name-only creates.

OPTIONS
  -Owner <login|org>     GitHub owner (default: $ownerDefault)
  -Private / -Public     Remote visibility (default: private)
  -Parent <dir>          Parent directory for name-only creates
  -Here                  Initialize the current directory
  -Force                 Overwrite existing template files
  -NoRemote              Skip gh repo create / push
  -Description <text>    GitHub repo description
  -SpecKit               Run specify init --here (Spec Kit)
  -SpecKitIntegration    specify --integration (default: copilot)
  -AwesomeCopilot        Install curated github/awesome-copilot skills
  -AwesomeCopilotAll     Install all awesome-copilot skills
  -AwesomeCopilotSkills  Explicit skill name list
  -Help, -h, --help      Show this help

EXAMPLES
  init-repo MyApp -Owner RobbBrock -Private -SpecKit -AwesomeCopilot
  init-repo MyApp -Parent D:\Code -NoRemote
  init-repo S:\GitHub\Bulzi-Org\NewService -SpecKit
  init-repo -Here -Force -SpecKit
  init-repo --help

DOCS
  shared/agent-bootstrap/README.md  (Environment-setup repo)
  Get-Help init-repo.ps1 -Full
"@
}

function Write-Step([string] $Message) {
    Write-Host "  $Message" -ForegroundColor Green
}
function Write-Note([string] $Message) {
    Write-Host "  $Message" -ForegroundColor DarkGray
}
function Write-Warn2([string] $Message) {
    Write-Host "  $Message" -ForegroundColor Yellow
}

$helpTokens = @('--help', '-help', '-h', '-?', '/?', 'help', '/help')
$wantHelp = $Help
if ($RemainingArgs) {
    foreach ($a in $RemainingArgs) {
        if ($helpTokens -contains $a -or $helpTokens -contains $a.ToLowerInvariant()) {
            $wantHelp = $true
            break
        }
    }
}
if ($wantHelp -or (-not $Here -and [string]::IsNullOrWhiteSpace($Path))) {
    Show-InitRepoUsage
    if ($wantHelp) { exit 0 }
    # bare init-repo with no name: show help and non-zero so scripts can detect missing args
    exit 2
}

function Get-TemplateRoot {
    $candidates = @()
    if ($PSScriptRoot) {
        $repoFromBin = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
        $candidates += (Join-Path $repoFromBin 'shared\agent-bootstrap\templates')
        $candidates += (Join-Path (Split-Path $PSScriptRoot -Parent) 'agent-bootstrap\templates')
    }
    if ($env:ENV_SETUP_ROOT) {
        $candidates += (Join-Path $env:ENV_SETUP_ROOT 'shared\agent-bootstrap\templates')
    }
    $candidates += 'S:\GitHub\RobbBrock\Environment-setup\shared\agent-bootstrap\templates'
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return (Resolve-Path -LiteralPath $c).Path }
    }
    throw "Cannot find shared/agent-bootstrap/templates. Set ENV_SETUP_ROOT or run from Environment-setup."
}

function Expand-Template([string] $Text, [hashtable] $Map) {
    $out = $Text
    foreach ($k in $Map.Keys) {
        $out = $out.Replace("{{${k}}}", [string]$Map[$k])
    }
    return $out
}

function Write-FileUtf8NoBom([string] $Target, [string] $Content, [switch] $Lf) {
    $dir = Split-Path -Parent $Target
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    if ((Test-Path -LiteralPath $Target) -and -not $Force) {
        Write-Note "skip existing $Target (use -Force to overwrite)"
        return $false
    }
    $body = $Content
    if ($Lf) {
        $body = $body -replace "`r`n", "`n" -replace "`r", "`n"
        if (-not $body.EndsWith("`n")) { $body += "`n" }
    }
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Target, $body, $utf8)
    Write-Step "wrote $Target"
    return $true
}

# Defaults: private unless -Public
if (-not $Public -and -not $Private) { $Private = $true }
if ($Public) { $Private = $false }

if ($Here) {
    $RepoPath = (Get-Location).Path
    $ProjectName = Split-Path -Leaf $RepoPath
} else {
    # Path is guaranteed non-empty by the usage gate above
    if ([System.IO.Path]::IsPathRooted($Path) -or $Path -match '[\\/]') {
        $RepoPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        $ProjectName = Split-Path -Leaf $RepoPath
    } else {
        $ProjectName = $Path
        if (-not $Parent) {
            $ownerRoot = "S:\GitHub\$Owner"
            if (Test-Path -LiteralPath $ownerRoot) { $Parent = $ownerRoot }
            else { $Parent = (Get-Location).Path }
        }
        $RepoPath = Join-Path $Parent $ProjectName
    }
}

$TemplateRoot = Get-TemplateRoot
$CodingUser = if ($env:GH_CODING_USER) { $env:GH_CODING_USER } else { 'RobbBrock-Warp' }
$BillingUser = if ($env:GH_BILLING_USER) { $env:GH_BILLING_USER } else { 'RobbBrock' }
$CodingEmail = if ($env:GH_CODING_EMAIL) { $env:GH_CODING_EMAIL } else { "$CodingUser@users.noreply.github.com" }

Write-Host "init-repo" -ForegroundColor Cyan
Write-Host "  project : $ProjectName"
Write-Host "  path    : $RepoPath"
Write-Host "  owner   : $Owner"
Write-Host "  templates: $TemplateRoot"

if (-not (Test-Path -LiteralPath $RepoPath)) {
    New-Item -ItemType Directory -Force -Path $RepoPath | Out-Null
    Write-Step "created directory"
}

Push-Location $RepoPath
try {
    # git init
    if (-not (Test-Path -LiteralPath (Join-Path $RepoPath '.git'))) {
        git init -b main | Out-Null
        Write-Step "git init -b main"
    } else {
        Write-Note "git already initialized"
    }

    $speckitSection = ''
    $awesomeSection = ''
    if ($SpecKit) {
        $speckitSection = @"

## Spec Kit

This repo includes Spec Kit (``.specify/``). In the agent chat (not the terminal), use ``/speckit-constitution``, ``/speckit-specify``, ``/speckit-plan``, ``/speckit-tasks``, ``/speckit-implement``, ``/speckit-converge`` as needed.
"@
    }
    if ($AwesomeCopilot -or $AwesomeCopilotAll) {
        $awesomeSection = @"

## Awesome Copilot

Skills installed from ``github/awesome-copilot`` under ``.agents/skills`` (and/or agent-specific skill dirs). Inspect before relying on third-party skills.
"@
    }

    $map = @{
        PROJECT_NAME     = $ProjectName
        REPO_PATH        = $RepoPath
        CODING_USER      = $CodingUser
        CODING_EMAIL     = $CodingEmail
        BILLING_USER     = $BillingUser
        SPECKIT_SECTION  = $speckitSection
        AWESOME_SECTION  = $awesomeSection
    }

    $agentsTmpl = Get-Content -LiteralPath (Join-Path $TemplateRoot 'AGENTS.md.tmpl') -Raw
    Write-FileUtf8NoBom (Join-Path $RepoPath 'AGENTS.md') (Expand-Template $agentsTmpl $map) -Lf | Out-Null

    $idTmpl = Get-Content -LiteralPath (Join-Path $TemplateRoot 'agent-identities.yml.tmpl') -Raw
    $githubDir = Join-Path $RepoPath '.github'
    New-Item -ItemType Directory -Force -Path $githubDir | Out-Null
    Write-FileUtf8NoBom (Join-Path $githubDir 'agent-identities.yml') (Expand-Template $idTmpl $map) -Lf | Out-Null

    $skillSrc = Join-Path $TemplateRoot 'skills\git-pr-workflow\SKILL.md'
    $skillDstDir = Join-Path $RepoPath '.agents\skills\git-pr-workflow'
    New-Item -ItemType Directory -Force -Path $skillDstDir | Out-Null
    Write-FileUtf8NoBom (Join-Path $skillDstDir 'SKILL.md') (Get-Content -LiteralPath $skillSrc -Raw) -Lf | Out-Null

    # worktrees
    $wt = Join-Path $RepoPath 'worktrees'
    New-Item -ItemType Directory -Force -Path $wt | Out-Null
    Write-FileUtf8NoBom (Join-Path $wt '.gitkeep') '' -Lf | Out-Null

    # .gitignore baseline
    $giPath = Join-Path $RepoPath '.gitignore'
    $giExtra = @(
        'worktrees/*'
        '!worktrees/.gitkeep'
        '.DS_Store'
        'Thumbs.db'
        '*.tmp'
        'secrets.env'
        '.env'
        '.env.*'
        '!.env.example'
    ) -join "`n"
    if (-not (Test-Path -LiteralPath $giPath)) {
        Write-FileUtf8NoBom $giPath ($giExtra + "`n") -Lf | Out-Null
    } else {
        $existing = Get-Content -LiteralPath $giPath -Raw
        if ($existing -notmatch 'worktrees/\*') {
            Add-Content -LiteralPath $giPath -Value "`n# agent worktrees`nworktrees/*`n!worktrees/.gitkeep`n" -Encoding utf8
            Write-Step "appended worktrees rules to .gitignore"
        }
    }

    # minimal README if missing
    $readme = Join-Path $RepoPath 'README.md'
    if (-not (Test-Path -LiteralPath $readme) -or $Force) {
        if (-not (Test-Path -LiteralPath $readme) -or $Force) {
            $rd = @"
# $ProjectName

Scaffolded with Environment-setup ``init-repo``.

## Agents

- Project rules: [AGENTS.md](AGENTS.md)
- Identities: [.github/agent-identities.yml](.github/agent-identities.yml)

Do not push feature work straight to ``main`` — use a branch/worktree and open a PR.
"@
            Write-FileUtf8NoBom $readme $rd -Lf | Out-Null
        }
    }

    # Spec Kit
    if ($SpecKit) {
        if (-not (Get-Command specify -ErrorAction SilentlyContinue)) {
            Write-Warn2 "specify CLI not found. Install: uv tool install specify-cli"
            Write-Warn2 "Skipping Spec Kit init."
        } else {
            Write-Host "  running specify init..." -ForegroundColor Cyan
            $specArgs = @(
                'init', '--here', '--force', '--non-interactive',
                '--ignore-agent-tools',
                '--integration', $SpecKitIntegration
            )
            # Windows defaults to PowerShell scripts in specify
            if ($IsWindows -or $env:OS -match 'Windows') {
                $specArgs += @('--script', 'ps')
            }
            & specify @specArgs
            if ($LASTEXITCODE -ne 0) {
                Write-Warn2 "specify init exited with code $LASTEXITCODE"
            } else {
                Write-Step "Spec Kit initialized (integration=$SpecKitIntegration)"
            }
        }
    }

    # Awesome Copilot skills
    if ($AwesomeCopilot -or $AwesomeCopilotAll) {
        if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
            Write-Warn2 "gh CLI not found; skip Awesome Copilot skills"
        } else {
            $skillHelp = gh skill --help 2>&1 | Out-String
            if ($skillHelp -notmatch 'install') {
                Write-Warn2 "gh skill not available (need GitHub CLI >= 2.90). Skip Awesome Copilot."
            } else {
                Push-Location $RepoPath
                try {
                    if ($AwesomeCopilotAll) {
                        Write-Host "  installing ALL github/awesome-copilot skills (project scope)..." -ForegroundColor Cyan
                        gh skill install github/awesome-copilot --all --scope project --agent warp --force 2>&1 | Out-Host
                        # also github-copilot default path for dual discovery
                        gh skill install github/awesome-copilot --all --scope project --agent github-copilot --force 2>&1 | Out-Host
                    } else {
                        $skills = $AwesomeCopilotSkills
                        if (-not $skills -or $skills.Count -eq 0) {
                            $skills = @(
                                'documentation-writer',
                                'acquire-codebase-knowledge'
                            )
                        }
                        foreach ($sk in $skills) {
                            Write-Host "  gh skill install github/awesome-copilot $sk" -ForegroundColor Cyan
                            gh skill install github/awesome-copilot $sk --scope project --agent warp --force 2>&1 | Out-Host
                            gh skill install github/awesome-copilot $sk --scope project --agent github-copilot --force 2>&1 | Out-Host
                        }
                    }
                    Write-Step "Awesome Copilot skills install attempted (review .agents/skills)"
                } finally {
                    Pop-Location
                }
            }
        }
    }

    # Initial commit if nothing committed yet
    git add -A
    $status = git --no-pager status --porcelain
    if ($status) {
        git -c user.useConfigOnly=false commit -m "chore: agent bootstrap (AGENTS.md, identities, skills)" | Out-Null
        Write-Step "initial commit"
    } else {
        Write-Note "no changes to commit"
    }

    if (-not $NoRemote) {
        if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
            Write-Warn2 "gh not found; skip remote. Re-run with remote later or use -NoRemote intentionally."
        } else {
            $fullName = "$Owner/$ProjectName"
            $remote = git remote get-url origin 2>$null
            if (-not $remote) {
                $vis = if ($Private) { '--private' } else { '--public' }
                $ghArgs = @('repo', 'create', $fullName, $vis, '--source', '.', '--remote', 'origin')
                if ($Description) { $ghArgs += @('--description', $Description) }
                # First push of empty scaffold to main is intentional bootstrap
                $ghArgs += '--push'
                Write-Host "  gh repo create $fullName ..." -ForegroundColor Cyan
                & gh @ghArgs
                if ($LASTEXITCODE -eq 0) {
                    Write-Step "remote origin created and pushed"
                } else {
                    Write-Warn2 "gh repo create failed (exit $LASTEXITCODE). Create the repo manually if needed."
                }
            } else {
                Write-Note "origin already set: $remote"
                git push -u origin HEAD 2>&1 | Out-Host
            }
        }
    } else {
        Write-Note "skipped remote (-NoRemote)"
    }

    Write-Host ""
    Write-Host "Done." -ForegroundColor Cyan
    Write-Host "  cd `"$RepoPath`""
    Write-Host "  Open in Warp and run /index (or /init) so AGENTS.md is picked up."
    Write-Host "  First feature work: branch/worktree + PR — do not keep shipping on main."
    if ($SpecKit) {
        Write-Host "  Spec Kit: run /speckit-constitution in agent chat when ready."
    }
}
finally {
    Pop-Location
}
