#Requires -Version 7.0
<#
.SYNOPSIS
  Fetch and fast-forward default branches for all local GitHub clones under a root tree.

.DESCRIPTION
  Walks S:\GitHub\<account>\<repo> (default root configurable), updates each git
  working tree with:

    git fetch --all --prune
    git pull --ff-only   (only when on the remote default branch and clean enough)

  Default branch is resolved in order:
    1. refs/remotes/origin/HEAD (after git remote set-head origin -a when needed)
    2. "HEAD branch" from git remote show origin
    3. local/remote candidates: main, master, trunk, develop

  After a successful parent update, runs:
    git submodule sync --recursive
    git submodule update --init --recursive

  Does not force-checkout feature branches, does not discard local changes, and
  does not rewrite submodule SHAs beyond what the parent commit pins (no
  --remote on submodules by default).

  Daily automation: use -RegisterScheduledTask (Task Scheduler) or see -Help.

.PARAMETER Root
  Root containing account folders. Default: S:\GitHub

.PARAMETER Account
  Limit to one or more account directory names under Root (e.g. RobbBrock).

.PARAMETER Repo
  Limit to repo directory name(s) matched under each selected account.

.PARAMETER IncludeDirty
  Attempt ff-only pull even if the worktree has uncommitted changes (git may still refuse).

.PARAMETER SwitchToDefault
  If the repo is on another branch and the worktree is clean, check out the
  default branch before pull --ff-only.

.PARAMETER SkipSubmodules
  Do not run submodule sync/update.

.PARAMETER SubmoduleRemote
  After submodule update --init, also run submodule update --remote --recursive
  (moves submodule checkouts to remote-tracking tips; leaves parent dirty if pins change).

.PARAMETER FetchOnly
  Only fetch/prune; never pull or checkout.

.PARAMETER RegisterScheduledTask
  Create or update a current-user Task Scheduler job that runs this script daily.
  Does not update repos in the same invocation unless -AlsoRun is passed.

.PARAMETER AlsoRun
  With -RegisterScheduledTask, also perform a repo update pass now.

.PARAMETER TaskName
  Scheduled task name. Default: Update-GitHub-Repos

.PARAMETER DailyAt
  Local time of day for the daily task (TimeSpan or 'HH:mm'). Default: 06:30

.PARAMETER LogDirectory
  Directory for scheduled-run transcripts. Default: ~/.local/log

.PARAMETER Quiet
  Less per-repo chatter; still prints the summary.

.PARAMETER Help
  Show help (also accepts --help / -h / /?).

.EXAMPLE
  Update-GitHub-Repos

.EXAMPLE
  Update-GitHub-Repos -Account RobbBrock,BrockSystems -WhatIf

.EXAMPLE
  Update-GitHub-Repos -RegisterScheduledTask -DailyAt 07:00 -AlsoRun

.NOTES
  Installed by os/windows/setup.ps1 to %USERPROFILE%\.local\bin
  Launcher: Update-GitHub-Repos.cmd
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Alias('h')]
    [switch] $Help,

    [string] $Root = 'S:\GitHub',

    [string[]] $Account = @(),

    [string[]] $Repo = @(),

    [switch] $IncludeDirty,

    [switch] $SwitchToDefault,

    [switch] $SkipSubmodules,

    [switch] $SubmoduleRemote,

    [switch] $FetchOnly,

    [switch] $RegisterScheduledTask,

    [switch] $AlsoRun,

    [string] $TaskName = 'Update-GitHub-Repos',

    [string] $DailyAt = '06:30',

    [string] $LogDirectory = '',

    [switch] $Quiet
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Show-UpdateGitHubReposHelp {
    @'
Update-GitHub-Repos
  Fetch + fast-forward default branches for local clones under a GitHub root tree.

USAGE
  Update-GitHub-Repos [options]
  Update-GitHub-Repos.cmd [options]
  pwsh -NoProfile -File Update-GitHub-Repos.ps1 [options]

LAYOUT
  <Root>\<account>\<repo>\   (default Root = S:\GitHub)
  Nested worktrees\, .git files, and non-git folders are skipped as roots.

OPTIONS
  -Root <path>              Root of account folders (default: S:\GitHub)
  -Account <name>[,...]     Only these account directories
  -Repo <name>[,...]        Only these repo directory names
  -IncludeDirty             Try pull even with local modifications
  -SwitchToDefault          Checkout default branch when clean and not already on it
  -SkipSubmodules           Skip submodule sync/update
  -SubmoduleRemote          Also submodule update --remote (may dirty parent)
  -FetchOnly                fetch --all --prune only
  -Quiet                    Reduce per-repo output
  -WhatIf / -Confirm        SupportsShouldProcess (preview destructive git steps)
  -Help, -h, --help, /?     This help

DAILY SCHEDULE (Windows Task Scheduler, current user)
  -RegisterScheduledTask    Register/update daily task (does not update repos alone)
  -AlsoRun                  With register: also run an update pass now
  -TaskName <name>          Default: Update-GitHub-Repos
  -DailyAt <HH:mm>          Local time (default: 06:30)
  -LogDirectory <path>      Transcript dir (default: %USERPROFILE%\.local\log)

  Manual Task Scheduler alternative:
    Program:  pwsh.exe
    Arguments:
      -NoProfile -File "%USERPROFILE%\.local\bin\Update-GitHub-Repos.ps1"
    Start in: %USERPROFILE%
    Trigger:  Daily at a quiet hour; "Run whether user is logged on or not"
              only if git credentials are available non-interactively (GH_TOKEN,
              Git Credential Manager, or SSH agent).

BEHAVIOR
  - Resolves default branch via origin/HEAD, remote show, then main/master/...
  - pull --ff-only only (no merge commits, no rebase)
  - Skips pull when not on default branch (unless -SwitchToDefault and clean)
  - Skips pull when worktree is dirty (unless -IncludeDirty)
  - After pull: submodule sync + update --init --recursive
  - Exit code 0 if no hard failures; 1 if any repo failed

EXAMPLES
  Update-GitHub-Repos
  Update-GitHub-Repos -Account RobbBrock -Repo Environment-setup
  Update-GitHub-Repos -WhatIf -Quiet
  Update-GitHub-Repos -RegisterScheduledTask -DailyAt 06:30 -AlsoRun
'@ | Write-Host
}

# Accept GNU-style help flags that do not bind to -Help
$unbound = @($MyInvocation.UnboundArguments)
if ($Help -or ($unbound -contains '--help') -or ($unbound -contains '-h') -or ($unbound -contains '/?')) {
    Show-UpdateGitHubReposHelp
    exit 0
}

function Write-Info([string] $Message) {
    if (-not $Quiet) {
        Write-Host $Message
    }
}

function Write-RepoLine {
    param(
        [string] $Status,
        [string] $Path,
        [string] $Detail = '',
        [ConsoleColor] $Color = [ConsoleColor]::Gray
    )
    $suffix = if ($Detail) { " — $Detail" } else { '' }
    Write-Host ("[{0,-10}] {1}{2}" -f $Status, $Path, $suffix) -ForegroundColor $Color
}

function Test-IsGitWorkTree {
    param([Parameter(Mandatory)][string] $Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    $gitDir = Join-Path $Path '.git'
    if (Test-Path -LiteralPath $gitDir) { return $true }
    # Rare: gitdir discovery without .git entry visible
    $null = & git -C $Path rev-parse --is-inside-work-tree 2>$null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-Git {
    param(
        [Parameter(Mandatory)][string] $RepoPath,
        [Parameter(Mandatory)][string[]] $GitArgs,
        [switch] $AllowFail
    )
    $out = & git -C $RepoPath -c advice.detachedHead=false @GitArgs 2>&1
    $code = $LASTEXITCODE
    $text = ($out | ForEach-Object { "$_" }) -join "`n"
    if (-not $AllowFail -and $code -ne 0) {
        throw "git $($GitArgs -join ' ') failed ($code): $text"
    }
    [pscustomobject]@{
        ExitCode = $code
        Output   = $text
        Lines    = @($out | ForEach-Object { "$_" })
    }
}

function Get-RepoDirtiness {
    param([Parameter(Mandatory)][string] $RepoPath)
    $r = Invoke-Git -RepoPath $RepoPath -GitArgs @('status', '--porcelain', '--ignore-submodules=dirty') -AllowFail
    if ($r.ExitCode -ne 0) {
        return [pscustomobject]@{ Dirty = $true; Detail = 'status failed'; Porcelain = $r.Output }
    }
    $dirty = -not [string]::IsNullOrWhiteSpace($r.Output)
    [pscustomobject]@{ Dirty = $dirty; Detail = if ($dirty) { 'local changes' } else { 'clean' }; Porcelain = $r.Output }
}

function Get-CurrentBranch {
    param([Parameter(Mandatory)][string] $RepoPath)
    $r = Invoke-Git -RepoPath $RepoPath -GitArgs @('branch', '--show-current') -AllowFail
    if ($r.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($r.Output.Trim())) {
        return $r.Output.Trim()
    }
    return $null  # detached HEAD
}

function Get-DefaultBranchName {
    param([Parameter(Mandatory)][string] $RepoPath)

    # Ensure origin/HEAD points at the remote's default when possible
    $null = Invoke-Git -RepoPath $RepoPath -GitArgs @('remote', 'set-head', 'origin', '-a') -AllowFail

    $sym = Invoke-Git -RepoPath $RepoPath -GitArgs @('symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD') -AllowFail
    if ($sym.ExitCode -eq 0 -and $sym.Output) {
        $ref = $sym.Output.Trim()
        if ($ref -match '^refs/remotes/origin/(.+)$') {
            return $Matches[1]
        }
    }

    $show = Invoke-Git -RepoPath $RepoPath -GitArgs @('remote', 'show', 'origin') -AllowFail
    if ($show.ExitCode -eq 0 -and $show.Output -match '(?m)^\s*HEAD branch:\s*(\S+)\s*$') {
        return $Matches[1]
    }

    foreach ($candidate in @('main', 'master', 'trunk', 'develop')) {
        $local = Invoke-Git -RepoPath $RepoPath -GitArgs @('show-ref', '--verify', '--quiet', "refs/heads/$candidate") -AllowFail
        if ($local.ExitCode -eq 0) { return $candidate }
        $remote = Invoke-Git -RepoPath $RepoPath -GitArgs @('show-ref', '--verify', '--quiet', "refs/remotes/origin/$candidate") -AllowFail
        if ($remote.ExitCode -eq 0) { return $candidate }
    }

    return $null
}

function Update-Submodules {
    param([Parameter(Mandatory)][string] $RepoPath)

    $has = Invoke-Git -RepoPath $RepoPath -GitArgs @('submodule', 'status') -AllowFail
    if ($has.ExitCode -ne 0) { return 'submodule-status-failed' }
    if ([string]::IsNullOrWhiteSpace($has.Output)) { return 'none' }

    if ($PSCmdlet.ShouldProcess($RepoPath, 'git submodule sync --recursive')) {
        $null = Invoke-Git -RepoPath $RepoPath -GitArgs @('submodule', 'sync', '--recursive')
    }
    if ($PSCmdlet.ShouldProcess($RepoPath, 'git submodule update --init --recursive')) {
        $null = Invoke-Git -RepoPath $RepoPath -GitArgs @('submodule', 'update', '--init', '--recursive')
    }
    if ($SubmoduleRemote) {
        if ($PSCmdlet.ShouldProcess($RepoPath, 'git submodule update --remote --recursive')) {
            $null = Invoke-Git -RepoPath $RepoPath -GitArgs @('submodule', 'update', '--remote', '--recursive')
        }
        return 'updated+remote'
    }
    return 'updated'
}

function Update-OneRepo {
    param(
        [Parameter(Mandatory)][string] $RepoPath,
        [Parameter(Mandatory)][string] $DisplayPath
    )

    $result = [ordered]@{
        Path    = $DisplayPath
        Status  = 'unknown'
        Detail  = ''
        Failed  = $false
    }

    try {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            throw 'git not found on PATH'
        }

        # Skip linked worktrees that are not the primary checkout name under account/repo
        # (still allow any path that is a real work tree under the expected layout).
        $gitDir = Join-Path $RepoPath '.git'
        if ((Test-Path -LiteralPath $gitDir -PathType Leaf)) {
            # File .git → this is a linked worktree; still update it if user pointed here,
            # but under the standard scan we only visit account/repo tops.
        }

        if ($PSCmdlet.ShouldProcess($RepoPath, 'git fetch --all --prune')) {
            $fetch = Invoke-Git -RepoPath $RepoPath -GitArgs @('fetch', '--all', '--prune')
            Write-Info ("    fetch: " + ($fetch.Lines | Select-Object -Last 3 | Where-Object { $_ } | Out-String).Trim())
        }

        if ($FetchOnly) {
            $result.Status = 'fetched'
            $result.Detail = 'fetch-only'
            Write-RepoLine -Status 'FETCHED' -Path $DisplayPath -Detail 'fetch-only' -Color Green
            return [pscustomobject]$result
        }

        $defaultBranch = Get-DefaultBranchName -RepoPath $RepoPath
        if (-not $defaultBranch) {
            $result.Status = 'skipped'
            $result.Detail = 'could not resolve default branch'
            Write-RepoLine -Status 'SKIP' -Path $DisplayPath -Detail $result.Detail -Color Yellow
            return [pscustomobject]$result
        }

        $current = Get-CurrentBranch -RepoPath $RepoPath
        $dirt = Get-RepoDirtiness -RepoPath $RepoPath

        if ($current -ne $defaultBranch) {
            if ($SwitchToDefault) {
                if ($dirt.Dirty -and -not $IncludeDirty) {
                    $result.Status = 'skipped'
                    $result.Detail = "on '$current' (default '$defaultBranch'); dirty — not switching"
                    Write-RepoLine -Status 'SKIP' -Path $DisplayPath -Detail $result.Detail -Color Yellow
                    return [pscustomobject]$result
                }
                if ($PSCmdlet.ShouldProcess($RepoPath, "git switch $defaultBranch")) {
                    $null = Invoke-Git -RepoPath $RepoPath -GitArgs @('switch', $defaultBranch)
                    $current = $defaultBranch
                }
            }
            else {
                $result.Status = 'skipped'
                $result.Detail = "on '$current' (default '$defaultBranch'); fetch only — pass -SwitchToDefault to move"
                if (-not $current) {
                    $result.Detail = "detached HEAD (default '$defaultBranch'); fetch only"
                }
                Write-RepoLine -Status 'SKIP' -Path $DisplayPath -Detail $result.Detail -Color Yellow
                return [pscustomobject]$result
            }
        }

        if ($dirt.Dirty -and -not $IncludeDirty) {
            # Re-check after possible switch
            $dirt = Get-RepoDirtiness -RepoPath $RepoPath
        }
        if ($dirt.Dirty -and -not $IncludeDirty) {
            $result.Status = 'skipped'
            $result.Detail = "default '$defaultBranch' but dirty worktree"
            Write-RepoLine -Status 'SKIP' -Path $DisplayPath -Detail $result.Detail -Color Yellow
            return [pscustomobject]$result
        }

        if ($PSCmdlet.ShouldProcess($RepoPath, "git pull --ff-only origin $defaultBranch")) {
            $pull = Invoke-Git -RepoPath $RepoPath -GitArgs @('pull', '--ff-only', 'origin', $defaultBranch) -AllowFail
            if ($pull.ExitCode -ne 0) {
                $result.Status = 'failed'
                $result.Failed = $true
                $result.Detail = "ff-only pull failed: $($pull.Output.Trim())"
                Write-RepoLine -Status 'FAIL' -Path $DisplayPath -Detail $result.Detail -Color Red
                return [pscustomobject]$result
            }
            $detail = if ($pull.Output -match '(?i)already up.to.date') {
                "up to date ($defaultBranch)"
            }
            elseif ($pull.Output -match '(?i)fast-forward') {
                "fast-forwarded ($defaultBranch)"
            }
            else {
                "pulled ($defaultBranch)"
            }

            $subDetail = 'submodules skipped'
            if (-not $SkipSubmodules) {
                $subDetail = "submodules: $(Update-Submodules -RepoPath $RepoPath)"
            }

            $result.Status = 'updated'
            $result.Detail = "$detail; $subDetail"
            Write-RepoLine -Status 'OK' -Path $DisplayPath -Detail $result.Detail -Color Green
            return [pscustomobject]$result
        }
        else {
            $result.Status = 'whatif'
            $result.Detail = "would pull --ff-only origin/$defaultBranch"
            Write-RepoLine -Status 'WHATIF' -Path $DisplayPath -Detail $result.Detail -Color Cyan
            return [pscustomobject]$result
        }
    }
    catch {
        $result.Status = 'failed'
        $result.Failed = $true
        $result.Detail = $_.Exception.Message
        Write-RepoLine -Status 'FAIL' -Path $DisplayPath -Detail $result.Detail -Color Red
        return [pscustomobject]$result
    }
}

function Get-RepoRoots {
    param([Parameter(Mandatory)][string] $RootPath)

    if (-not (Test-Path -LiteralPath $RootPath -PathType Container)) {
        throw "Root not found: $RootPath"
    }

    $accountDirs = Get-ChildItem -LiteralPath $RootPath -Directory -Force |
        Where-Object {
            $_.Name -notmatch '^\.' -and
            $_.Name -notin @('worktrees', 'node_modules')
        }

    if ($Account -and $Account.Count -gt 0) {
        $wanted = [System.Collections.Generic.HashSet[string]]::new([string[]]$Account, [StringComparer]::OrdinalIgnoreCase)
        $accountDirs = $accountDirs | Where-Object { $wanted.Contains($_.Name) }
    }

    $repos = [System.Collections.Generic.List[object]]::new()
    foreach ($acct in $accountDirs) {
        $children = Get-ChildItem -LiteralPath $acct.FullName -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -notmatch '^\.' -and
                $_.Name -notin @('worktrees', 'node_modules')
            }

        if ($Repo -and $Repo.Count -gt 0) {
            $wantedRepos = [System.Collections.Generic.HashSet[string]]::new([string[]]$Repo, [StringComparer]::OrdinalIgnoreCase)
            $children = $children | Where-Object { $wantedRepos.Contains($_.Name) }
        }

        foreach ($child in $children) {
            if (Test-IsGitWorkTree -Path $child.FullName) {
                $repos.Add([pscustomobject]@{
                        Path        = $child.FullName
                        DisplayPath = Join-Path $acct.Name $child.Name
                        Account     = $acct.Name
                        Repo        = $child.Name
                    })
            }
        }
    }
    return $repos
}

function Register-UpdateGitHubReposTask {
    param(
        [Parameter(Mandatory)][string] $ScriptPath,
        [Parameter(Mandatory)][string] $Name,
        [Parameter(Mandatory)][string] $AtTime,
        [Parameter(Mandatory)][string] $LogDir
    )

    if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) {
        throw 'pwsh not found on PATH; install PowerShell 7 first'
    }

    $pwshPath = (Get-Command pwsh).Source
    New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
    $logFile = Join-Path $LogDir 'Update-GitHub-Repos.log'

    # Parse HH:mm
    $span = [TimeSpan]::ParseExact($AtTime, @('h\:mm', 'hh\:mm', 'h\:mm\:ss', 'hh\:mm\:ss'), [System.Globalization.CultureInfo]::InvariantCulture)
    $start = [DateTime]::Today.Add($span)
    if ($start -lt [DateTime]::Now) { $start = $start.AddDays(1) }

    # cmd wraps pwsh so stdout/stderr append to a stable log file
    $cmdArgs = "/c `"`"$pwshPath`" -NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`" -Quiet >> `"$logFile`" 2>&1`""

    $action = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument $cmdArgs -WorkingDirectory $HOME
    $trigger = New-ScheduledTaskTrigger -Daily -At $start
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
    $principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited

    if (Get-ScheduledTask -TaskName $Name -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $Name -Confirm:$false
    }

    Register-ScheduledTask -TaskName $Name -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null

    Write-Host "Scheduled task '$Name' registered for daily at $AtTime (local)." -ForegroundColor Green
    Write-Host "  Script : $ScriptPath"
    Write-Host "  Log    : $logFile"
    Write-Host "  User   : $env:USERNAME (interactive logon type — needs user session or stored creds for git)." -ForegroundColor DarkGray
    Write-Host "  Tip    : ensure git HTTPS/SSH credentials work non-interactively (GCM / gh auth / SSH agent)." -ForegroundColor DarkGray
}

# ── main ───────────────────────────────────────────────────────────────────────
$scriptSelf = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
if ([string]::IsNullOrWhiteSpace($LogDirectory)) {
    $LogDirectory = Join-Path $HOME '.local\log'
}

if ($RegisterScheduledTask) {
    if ($PSCmdlet.ShouldProcess($TaskName, 'Register daily scheduled task')) {
        Register-UpdateGitHubReposTask -ScriptPath $scriptSelf -Name $TaskName -AtTime $DailyAt -LogDir $LogDirectory
    }
    if (-not $AlsoRun) {
        exit 0
    }
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Error 'git was not found on PATH. Install Git for Windows first.'
    exit 1
}

$rootFull = [System.IO.Path]::GetFullPath($Root)
Write-Host "Update-GitHub-Repos" -ForegroundColor Cyan
Write-Host "  root: $rootFull"
if ($Account.Count) { Write-Host "  accounts: $($Account -join ', ')" }
if ($Repo.Count) { Write-Host "  repos: $($Repo -join ', ')" }
if ($FetchOnly) { Write-Host '  mode: fetch-only' -ForegroundColor DarkGray }
if ($WhatIfPreference) { Write-Host '  mode: WhatIf' -ForegroundColor DarkGray }
Write-Host ''

$targets = @(Get-RepoRoots -RootPath $rootFull)
if ($targets.Count -eq 0) {
    Write-Host 'No git repositories found under the given root/filters.' -ForegroundColor Yellow
    exit 0
}

Write-Host "Found $($targets.Count) repositor$(if ($targets.Count -eq 1) { 'y' } else { 'ies' })." -ForegroundColor Cyan
Write-Host ''

$summary = [System.Collections.Generic.List[object]]::new()
foreach ($t in $targets) {
    Write-Info ("── {0} ──" -f $t.DisplayPath)
    $summary.Add((Update-OneRepo -RepoPath $t.Path -DisplayPath $t.DisplayPath))
}

$ok = @($summary | Where-Object { $_.Status -in @('updated', 'fetched', 'whatif') }).Count
$skip = @($summary | Where-Object { $_.Status -eq 'skipped' }).Count
$fail = @($summary | Where-Object { $_.Failed }).Count

Write-Host ''
Write-Host ('─' * 50) -ForegroundColor DarkGray
Write-Host ("Summary: OK/fetch={0}  SKIP={1}  FAIL={2}  total={3}" -f $ok, $skip, $fail, $summary.Count) -ForegroundColor $(if ($fail -gt 0) { 'Yellow' } else { 'Green' })
Write-Host ('─' * 50) -ForegroundColor DarkGray

if ($fail -gt 0) { exit 1 }
exit 0
