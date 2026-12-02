# PowerShell profile — Oh My Posh + quality-of-life
# Works in Warp (TERM_PROGRAM=WarpTerminal), Windows Terminal, VS Code, etc.

#region Host / pwsh paths
# Always prefer the stable PowerShell 7 install over PATH / WindowsApps shims.
$script:PwshExe = 'C:\Program Files\PowerShell\7\pwsh.exe'
if (-not (Test-Path -LiteralPath $script:PwshExe)) {
    $cmd = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source)) {
        $script:PwshExe = $cmd.Source
    }
}
# Session-visible copy for scripts / agents
$global:PwshExe = $script:PwshExe
#endregion

#region Console UTF-8
# PowerShell decodes external-tool stdout with [Console]::OutputEncoding when piping.
# Default OEM (e.g. CP437) mojibakes Nerd Font icons from lsd/eza (lsda | bat -> ∩äò).
# Keep $OutputEncoding aligned so native commands also emit UTF-8 on the pipe.
try {
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    if ([Console]::OutputEncoding.CodePage -ne 65001) {
        [Console]::OutputEncoding = $utf8
    }
    if ([Console]::InputEncoding.CodePage -ne 65001) {
        [Console]::InputEncoding = $utf8
    }
    $OutputEncoding = $utf8
    # Match the Win32 console CP when interactive so child processes agree.
    if ($Host.Name -eq 'ConsoleHost' -and -not [Console]::IsOutputRedirected) {
        try { chcp 65001 | Out-Null } catch { }
    }
}
catch {
    # Non-console hosts / redirected agents: skip quietly.
}
#endregion

#region less / bat Nerd Font PUA
# less >= 633 treats Unicode Private Use Area as binary and prints <U+F115> instead of
# Nerd Font glyphs. bat pages through less by default, so lsda | bat shows escapes.
# LESSUTFCHARDEF marks PUA ranges as printable (:p). See nerd-fonts wiki / less #275.
if ([string]::IsNullOrWhiteSpace($env:LESSUTFCHARDEF)) {
    # BMP PUA + supplementary PUA planes used by Nerd Fonts
    $env:LESSUTFCHARDEF = 'e000-f8ff:p,f0000-ffffd:p,100000-10fffd:p'
}
if ([string]::IsNullOrWhiteSpace($env:LESSCHARSET)) {
    $env:LESSCHARSET = 'utf-8'
}

# Scoop's less shim often fails under Smart App Control ("Could not create process" /
# Application Control blocked less.exe). Prefer a Process.Start-safe less binary:
# Git for Windows usr\bin, then winget jftuga.less, then a real scoop app binary that
# still launches. Never hand bat a dead scoop shim path.
function Test-LessExecutable {
    param([Parameter(Mandatory)][string] $Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ($item.Length -le 0) { return $false }
        # Scoop shims are small PE stubs; prefer real binaries but still probe launch.
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = $Path
        $psi.Arguments = '--version'
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if (-not $p) { return $false }
        $out = $p.StandardOutput.ReadToEnd()
        $err = $p.StandardError.ReadToEnd()
        $p.WaitForExit(3000) | Out-Null
        if (-not $p.HasExited) {
            try { $p.Kill() } catch { }
            return $false
        }
        # Scoop shim prints this on stdout when the target PE is SAC-blocked
        $combined = "$out`n$err"
        if ($combined -match 'Could not create process|Application Control policy has blocked|Shim:') {
            return $false
        }
        # Real less --version exits 0 and mentions "less"
        if ($combined -match '(?i)\bless\b' -and ($p.ExitCode -eq 0 -or $null -eq $p.ExitCode)) {
            return $true
        }
        return $false
    } catch {
        return $false
    }
}

function Get-ScoopAppExecutable {
    <#
    .SYNOPSIS
      Resolve a Scoop app binary, preferring versioned paths over apps\<name>\current\.
    .NOTES
      Elevated OpenSSH (admin users) cannot traverse Medium-integrity Scoop "current"
      junctions (untrusted mount point). Versioned dirs work. See
      Repair-ScoopShimsForElevated.ps1 and docs/windows-openssh-from-mac.md.
    #>
    param(
        [Parameter(Mandatory)][string] $AppName,
        [string] $RelativeExe
    )
    if ([string]::IsNullOrWhiteSpace($HOME)) { return $null }
    if ([string]::IsNullOrWhiteSpace($RelativeExe)) {
        $RelativeExe = "$AppName.exe"
    }
    $appRoot = Join-Path $HOME "scoop\apps\$AppName"
    if (-not (Test-Path -LiteralPath $appRoot)) { return $null }
    $verDirs = Get-ChildItem -LiteralPath $appRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d' -and $_.Name -ne 'current' } |
        Sort-Object {
            try { [version]($_.Name -replace '[^\d.].*', '') } catch { [version]'0.0' }
        } -Descending
    foreach ($d in $verDirs) {
        $p = Join-Path $d.FullName $RelativeExe
        if (Test-Path -LiteralPath $p) { return $p }
    }
    # Fall back to current only if traversable (non-elevated / reset junctions)
    $cur = Join-Path $appRoot "current\$RelativeExe"
    try {
        if (Test-Path -LiteralPath $cur) { return $cur }
    } catch { }
    return $null
}

function Get-WorkingLessPath {
    $candidates = [System.Collections.Generic.List[string]]::new()
    # NetBird SSH / minimal sessions may lack ProgramFiles(x86) (or even ProgramFiles).
    # Join-Path throws if Path is null — only build candidates when the base exists.
    $lessBases = [System.Collections.Generic.List[string]]::new()
    foreach ($base in @(
            ${env:ProgramFiles}
            ${env:ProgramFiles(x86)}
            $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Programs\Git' } else { $null })
            $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links' } else { $null })
            $(if ($HOME) { Join-Path $HOME '.local\bin' } else { $null })
        )) {
        if (-not [string]::IsNullOrWhiteSpace($base)) { [void]$lessBases.Add($base) }
    }
    foreach ($base in $lessBases) {
        # Git installs use usr\bin; winget Links and ~/.local/bin are flat.
        if ($base -match '(?i)[\\/](Links|bin)$') {
            $p = Join-Path $base 'less.exe'
        } elseif ($base -match '(?i)Git$') {
            $p = Join-Path $base 'usr\bin\less.exe'
        } else {
            # Program Files / Program Files (x86) roots
            $p = Join-Path $base 'Git\usr\bin\less.exe'
        }
        if ($p) { [void]$candidates.Add($p) }
    }
    # Real scoop install (not the shim) — prefer versioned path under elevated SSH
    $scoopLess = Get-ScoopAppExecutable -AppName 'less' -RelativeExe 'less.exe'
    if ($scoopLess) { [void]$candidates.Add($scoopLess) }
    foreach ($c in @(Get-Command less -All -ErrorAction SilentlyContinue)) {
        if ($c.Source) { [void]$candidates.Add($c.Source) }
    }
    foreach ($path in $candidates) {
        if (Test-LessExecutable -Path $path) { return $path }
    }
    return $null
}

function Get-BatPipePager {
    <#
    .SYNOPSIS
      bat --pager string for eza/lsd/rgb helpers. Uses a verified less.exe path.
    .NOTES
      -R  raw ANSI colors from bat
      -F  quit if one screen (no pager chrome when content fits)
      -X  no termcap init/deinit (avoids alt-screen clear; leaves output after q)
      -S  chop long lines (no horizontal wrap fighting the grid)
      --mouse optional; omitted so wheel stays with Warp/terminal when not in less
    #>
    $less = Get-WorkingLessPath
    if ($less) {
        # Quote path for spaces (Git under Program Files); flags unquoted after.
        return ('"{0}" -RFXS' -f $less)
    }
    # Last resort: bare name (may still fail if only a broken scoop shim is on PATH)
    return 'less -RFXS'
}

$script:WorkingLessPath = Get-WorkingLessPath
if ($script:WorkingLessPath) {
    $env:BAT_PAGER = ('"{0}" -RFXS' -f $script:WorkingLessPath)
    # Prefer working less ahead of broken Scoop shim for anything that calls bare `less`.
    if (-not [string]::IsNullOrWhiteSpace($HOME)) {
        $localLessCmd = Join-Path $HOME '.local\bin\less.cmd'
        try {
            $localBin = Join-Path $HOME '.local\bin'
            if (-not (Test-Path -LiteralPath $localBin)) {
                New-Item -ItemType Directory -Force -Path $localBin | Out-Null
            }
            $cmdBody = "@echo off`r`n`"{0}`" %*`r`n" -f $script:WorkingLessPath
            $existing = if (Test-Path -LiteralPath $localLessCmd) {
                Get-Content -LiteralPath $localLessCmd -Raw -ErrorAction SilentlyContinue
            } else { '' }
            if ($existing -ne $cmdBody) {
                Set-Content -LiteralPath $localLessCmd -Value $cmdBody -Encoding ascii -NoNewline
            }
        } catch { }
    }
}

function Test-WarpTerminalHost {
    return ($env:TERM_PROGRAM -eq 'WarpTerminal' -or $env:WARP_SESSION_ID -or $env:WARP_HCS_SESSION_ID)
}

# Rows reserved above/below paged content (status line, sticky prompt chrome).
# Outside Warp this mainly reserves the less status line. In Warp, less is NOT
# used (fullscreen less always paints under Warp's sticky OMP prompt and clips).
# Override anytime:
#   $script:BatPipeReservedRows = 2
#   $env:BATPIPE_RESERVED_ROWS = '2'
if ($null -eq $script:BatPipeReservedRows) {
    if (-not [string]::IsNullOrWhiteSpace($env:BATPIPE_RESERVED_ROWS) -and $env:BATPIPE_RESERVED_ROWS -match '^\d+$') {
        $script:BatPipeReservedRows = [int]$env:BATPIPE_RESERVED_ROWS
    }
    elseif (Test-WarpTerminalHost) {
        # Sticky multi-line OMP (~2) + More footer (1). reserved=5 left empty rows on WSL/warpify.
        $script:BatPipeReservedRows = 3
    }
    else {
        # less status line
        $script:BatPipeReservedRows = 1
    }
}

function Get-HostTerminalSize {
    <#
    .SYNOPSIS
      Current console width/height for tools that lose TTY size when piped (eza/lsd/less).
    .NOTES
      PagerHeight = Height - reserved rows (more-prompt / less status).
    #>
    $width = 0
    $height = 0
    try {
        if ($null -ne $Host.UI.RawUI) {
            $width = [int]$Host.UI.RawUI.WindowSize.Width
            $height = [int]$Host.UI.RawUI.WindowSize.Height
        }
    } catch { }
    try {
        if ($width -le 0) { $width = [int][Console]::WindowWidth }
        if ($height -le 0) { $height = [int][Console]::WindowHeight }
    } catch { }
    # Fallbacks match classic less defaults when size cannot be read (non-console hosts).
    if ($width -le 0) { $width = 80 }
    if ($height -le 0) { $height = 24 }

    $reserved = 0
    try {
        if ($null -ne $script:BatPipeReservedRows) { $reserved = [int]$script:BatPipeReservedRows }
    } catch { $reserved = 0 }
    if ($reserved -lt 0) { $reserved = 0 }
    # Leave at least a few lines so a page still shows something.
    $pagerHeight = [Math]::Max(3, $height - $reserved)

    [pscustomobject]@{
        Width        = $width
        Height       = $height
        PagerHeight  = $pagerHeight
        ReservedRows = $reserved
    }
}

function Test-CliArgsHaveWidth {
    param(
        [Parameter(ValueFromRemainingArguments = $false)]
        [object[]] $CliArgs
    )
    if (-not $CliArgs) { return $false }
    foreach ($raw in $CliArgs) {
        if ($null -eq $raw) { continue }
        $a = [string]$raw
        if ($a -eq '-w' -or $a -eq '--width') { return $true }
        if ($a.StartsWith('--width=')) { return $true }
        # bundled short form: -w120
        if ($a -match '^-w\d+$') { return $true }
    }
    return $false
}

function Write-PagedAnsiLines {
    <#
    .SYNOPSIS
      Page ANSI text lines inside the Warp/console block (no fullscreen less).
    .NOTES
      less fullscreen always clips under Warp's sticky multi-line prompt. This
      pager Write-Hosts page-sized chunks into the command output block instead.
      Keys: Space/Enter/f = next page, b = previous, q/Esc = quit.
    #>
    param(
        [Parameter(Mandatory)]
        [System.Collections.Generic.List[string]] $Lines,

        [Parameter(Mandatory)]
        [int] $PageHeight
    )

    $total = $Lines.Count
    if ($total -le 0) { return }

    # PageHeight is content rows only; the More/END footer is an extra row beyond that.
    $page = [Math]::Max(1, $PageHeight)

    # Fits one screen (content only): print everything, no prompt.
    if ($total -le $page) {
        foreach ($line in $Lines) { Write-Host $line }
        return
    }

    $offset = 0
    while ($true) {
        $end = [Math]::Min($offset + $page, $total)
        for ($i = $offset; $i -lt $end; $i++) {
            Write-Host $Lines[$i]
        }
        if ($end -ge $total) {
            Write-Host '(END)' -ForegroundColor DarkGray
            return
        }

        $shown = $end
        # Footer is outside PageHeight (reserved in Get-HostTerminalSize).
        Write-Host -NoNewline "-- More -- $shown/$total  Space=next  b=back  q=quit -- " -ForegroundColor DarkCyan
        try {
            $key = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
        } catch {
            # Non-interactive fallback: dump the rest
            Write-Host ''
            for ($i = $end; $i -lt $total; $i++) { Write-Host $Lines[$i] }
            return
        }
        Write-Host ''

        $ch = $key.Character
        $vk = [int]$key.VirtualKeyCode
        # q / Q / Esc
        if ($ch -eq 'q' -or $ch -eq 'Q' -or $vk -eq 27) { return }
        # b / B / Up / PageUp — previous page
        if ($ch -eq 'b' -or $ch -eq 'B' -or $vk -eq 38 -or $vk -eq 33) {
            $offset = [Math]::Max(0, $offset - $page)
            continue
        }
        # Space / Enter / f / Down / PageDown — next page (default)
        $offset = $end
    }
}

function Invoke-BatPipe {
    <#
    .SYNOPSIS
      Page piped eza/lsd/rg ANSI output when taller than the visible screen.
    .NOTES
      Buffers the full pipeline first (so q never hangs upstream producers).
      Warp: line-based block pager (less fullscreen clips under sticky OMP prompt).
      Other hosts: file-backed less -RFXS with a short prompt (no temp path status).
      No bat required — eza/lsd/rg already emit colors/icons.
    #>
    $size = Get-HostTerminalSize

    # No interactive console (agent/CI/redirect): just emit lines.
    $canPage = $true
    try {
        if ([Console]::IsOutputRedirected) { $canPage = $false }
    } catch { }
    if ($Host.Name -ne 'ConsoleHost') { $canPage = $false }

    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $input) {
        [void]$lines.Add([string]$line)
    }

    if (-not $canPage) {
        foreach ($line in $lines) { Write-Host $line }
        return
    }

    # Warp: never use fullscreen less — it paints under the sticky prompt and clips the top.
    if (Test-WarpTerminalHost) {
        Write-PagedAnsiLines -Lines $lines -PageHeight $size.PagerHeight
        return
    }

    $less = $script:WorkingLessPath
    if (-not $less) { $less = Get-WorkingLessPath }
    if (-not $less) {
        Write-PagedAnsiLines -Lines $lines -PageHeight $size.PagerHeight
        return
    }

    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('page-{0}.txt' -f [guid]::NewGuid().ToString('n'))
    try {
        $writer = [System.IO.StreamWriter]::new($tmp, $false, $utf8)
        try {
            foreach ($line in $lines) { $writer.WriteLine($line) }
        }
        finally { $writer.Dispose() }

        $prevColumns = $env:COLUMNS
        $prevLines = $env:LINES
        $env:COLUMNS = "$($size.Width)"
        $env:LINES = "$($size.PagerHeight)"
        try {
            # -P short prompt avoids dumping the full temp path on the status line.
            & $less -RFXS "-z$($size.PagerHeight)" '-P?e(END):%lt/%L' -- $tmp
        }
        finally {
            if ($null -eq $prevColumns) { Remove-Item Env:COLUMNS -ErrorAction SilentlyContinue }
            else { $env:COLUMNS = $prevColumns }
            if ($null -eq $prevLines) { Remove-Item Env:LINES -ErrorAction SilentlyContinue }
            else { $env:LINES = $prevLines }
        }
    }
    finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}
#endregion

#region PATH hygiene
# Ensure ~/.local/bin is on PATH; drop blanks and case-insensitive duplicates for this session.
function Repair-SessionPath {
    $sep = [System.IO.Path]::PathSeparator
    $localBin = Join-Path $HOME '.local\bin'
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $out = [System.Collections.Generic.List[string]]::new()

    if (Test-Path -LiteralPath $localBin) {
        [void]$seen.Add($localBin)
        [void]$out.Add($localBin)
    }

    foreach ($raw in ($env:Path -split [regex]::Escape($sep))) {
        if ([string]::IsNullOrWhiteSpace($raw)) { continue }
        $p = $raw.Trim().Trim('"')
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        if (-not $seen.Add($p)) { continue }
        [void]$out.Add($p)
    }

    $env:Path = ($out -join $sep)
}
Repair-SessionPath
#endregion

#region Oh My Posh
# Prefer shared quick-term theme (my-theme.omp.json); fall back to config path / stock.
# Cache init to a .ps1 and dot-source it — avoids Invoke-Expression + line-stream parse errors
# (Missing closing '}' on oh-my-posh-core) that break profile load / shell startup.
# Note: `oh-my-posh init pwsh` — trailing "pwsh" is the shell *name* for OMP, not an exe path.
#
# IMPORTANT (Warp): only load Oh My Posh once per process. Re-running `. $PROFILE` re-hooks the
# prompt and can make Warp treat the session as a nested shell (commands appear as sub-blocks).
# After theme/profile changes, open a new tab instead of re-sourcing the profile in Warp.
# Build candidates carefully: Join-Path throws when Path is $null (common when
# POSH_THEMES_PATH is unset). That used to abort the whole profile before OMP init.
$script:OmpThemeCandidates = [System.Collections.Generic.List[string]]::new()
foreach ($candidate in @(
        (Join-Path $HOME 'OneDrive\Documents\PowerShell\my-theme.omp.json')
        (Join-Path $HOME 'Documents\PowerShell\my-theme.omp.json')
        (Join-Path $HOME '.config\oh-my-posh\quick-term.omp.json')
        (Join-Path $HOME '.config\oh-my-posh\config.omp.json')
    )) {
    if (-not [string]::IsNullOrWhiteSpace($candidate)) {
        [void]$script:OmpThemeCandidates.Add($candidate)
    }
}
if (-not [string]::IsNullOrWhiteSpace($env:POSH_THEMES_PATH)) {
    foreach ($name in @('quick-term.omp.json', 'jandedobbeleer.omp.json')) {
        [void]$script:OmpThemeCandidates.Add((Join-Path $env:POSH_THEMES_PATH $name))
    }
}
$ompTheme = $script:OmpThemeCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
$ompDocDir = Join-Path $HOME 'OneDrive\Documents\PowerShell'
if (-not (Test-Path -LiteralPath $ompDocDir)) { $ompDocDir = Join-Path $HOME 'Documents\PowerShell' }
$ompInitScript = Join-Path $ompDocDir 'oh-my-posh.init.ps1'

function Get-OhMyPoshExecutable {
    <#
    .SYNOPSIS
      Resolve a real oh-my-posh.exe (non-zero length). WindowsApps aliases are 0 bytes
      and cannot be used as Process.Start FileName by the generated init module.
    #>
    $candidates = [System.Collections.Generic.List[string]]::new()
    foreach ($c in @(Get-Command oh-my-posh -All -ErrorAction SilentlyContinue)) {
        if ($c.Source) { [void]$candidates.Add($c.Source) }
    }
    foreach ($p in @(
            (Join-Path $HOME '.local\bin\oh-my-posh.exe')
            (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin\oh-my-posh.exe')
            (Join-Path ${env:ProgramFiles} 'oh-my-posh\bin\oh-my-posh.exe')
        )) {
        if ($p) { [void]$candidates.Add($p) }
    }
    try {
        $pkg = Get-AppxPackage -Name 'ohmyposh.cli' -ErrorAction SilentlyContinue |
            Sort-Object { [version]$_.Version } -Descending |
            Select-Object -First 1
        if ($pkg -and $pkg.InstallLocation) {
            [void]$candidates.Add((Join-Path $pkg.InstallLocation 'oh-my-posh.exe'))
        }
    } catch { }

    foreach ($path in $candidates) {
        if (-not $path -or -not (Test-Path -LiteralPath $path)) { continue }
        try {
            $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if ($item.Length -gt 0) { return $item.FullName }
        } catch { }
    }
    return $null
}

function Test-OhMyPoshInitCacheHealthy {
    param([Parameter(Mandatory)][string] $CachePath)
    if (-not (Test-Path -LiteralPath $CachePath)) { return $false }
    try {
        $line = Select-String -LiteralPath $CachePath -Pattern "_ompExecutable\s*=\s*'([^']+)'" |
            Select-Object -First 1
        if (-not $line) { return $true }
        $baked = $line.Matches[0].Groups[1].Value
        if ([string]::IsNullOrWhiteSpace($baked)) { return $false }
        if (-not (Test-Path -LiteralPath $baked)) { return $false }
        $item = Get-Item -LiteralPath $baked -Force -ErrorAction Stop
        return ($item.Length -gt 0)
    } catch {
        return $false
    }
}

function Initialize-OhMyPoshPrompt {
    [CmdletBinding()]
    param(
        [switch] $ForceRegen
    )
    $ompExe = Get-OhMyPoshExecutable
    if (-not $ompExe) { return }
    if ($global:__EnvironmentSetupOmpLoaded -and -not $ForceRegen) { return }
    try {
        if (-not $ompTheme) { throw 'No oh-my-posh theme file found' }
        $needsRegen = $ForceRegen -or -not (Test-Path -LiteralPath $ompInitScript)
        if (-not $needsRegen -and -not (Test-OhMyPoshInitCacheHealthy -CachePath $ompInitScript)) {
            $needsRegen = $true
        }
        if (-not $needsRegen -and (Test-Path -LiteralPath $ompTheme)) {
            $needsRegen = (Get-Item -LiteralPath $ompTheme).LastWriteTimeUtc -gt (Get-Item -LiteralPath $ompInitScript).LastWriteTimeUtc
        }
        if ($needsRegen) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ompInitScript) | Out-Null
            # Invoke via resolved real binary so the baked _ompExecutable path is Process.Start-safe.
            $initText = & $ompExe init pwsh --config $ompTheme --print 2>$null | Out-String
            if ([string]::IsNullOrWhiteSpace($initText)) {
                throw 'oh-my-posh init returned empty script'
            }
            Set-Content -LiteralPath $ompInitScript -Value $initText -Encoding utf8
        }
        . $ompInitScript
        # Self-heal if a previously healthy cache still points at a vanished path mid-session regen skip.
        if ($global:_ompExecutable -and -not (Test-Path -LiteralPath $global:_ompExecutable)) {
            $global:_ompExecutable = $ompExe
        }
        $global:__EnvironmentSetupOmpLoaded = $true
        $env:POSH_CONFIG = $ompTheme
    }
    catch {
        Write-Warning "oh-my-posh init failed: $($_.Exception.Message)"
    }
}

function Update-OhMyPoshTheme {
    <#
    .SYNOPSIS
      Regenerate the cached Oh My Posh init script from the current theme file.
    .DESCRIPTION
      Does not re-bind the prompt in the current Warp session (that causes nested blocks).
      Open a new tab/pane after running this.
    #>
    [CmdletBinding()]
    param()
    $global:__EnvironmentSetupOmpLoaded = $false
    if (Test-Path -LiteralPath $ompInitScript) {
        Remove-Item -LiteralPath $ompInitScript -Force -ErrorAction SilentlyContinue
    }
    Write-Host "Oh My Posh init cache cleared (theme: $ompTheme)." -ForegroundColor Cyan
    Write-Host 'Open a new Warp tab/session to apply. Do not run ". $PROFILE" inside Warp.' -ForegroundColor Yellow
}

Initialize-OhMyPoshPrompt
#endregion

#region Modules
if (Get-Module -ListAvailable -Name Terminal-Icons) {
    Import-Module Terminal-Icons -ErrorAction SilentlyContinue
}
# Optional: uncomment if you install posh-git
# if (Get-Module -ListAvailable -Name posh-git) { Import-Module posh-git -ErrorAction SilentlyContinue }
#endregion

#region UpdateOmniRoute module
Import-Module UpdateOmniRoute -Force -ErrorAction SilentlyContinue
#endregion UpdateOmniRoute module

#region PSReadLine
if (Get-Module -ListAvailable -Name PSReadLine) {
    Import-Module PSReadLine -ErrorAction SilentlyContinue
    # Prediction needs interactive VT; never let this abort profile load (agents / redirected stdout).
    try {
        $interactiveVt = $Host.Name -eq 'ConsoleHost' -and
            -not [Console]::IsOutputRedirected -and
            -not [Console]::IsErrorRedirected -and
            ($Host.UI.SupportsVirtualTerminal -eq $true)
        if ($interactiveVt) {
            Set-PSReadLineOption -PredictionSource History -ErrorAction Stop
            Set-PSReadLineOption -PredictionViewStyle ListView -ErrorAction SilentlyContinue
        }
        else {
            Set-PSReadLineOption -PredictionSource None -ErrorAction SilentlyContinue
        }
    }
    catch {
        try { Set-PSReadLineOption -PredictionSource None -ErrorAction SilentlyContinue } catch { }
    }
    # Set-PSReadLineOption -EditMode Windows
}
#endregion

#region Helpers & aliases
function DirA {
    Get-ChildItem @args -Attributes D, H, R, S, Archive
}
function ShowPath {
    $i = 0
    foreach ($p in ($env:Path -split [System.IO.Path]::PathSeparator)) {
        $i++
        '{0:D2}: {1}' -f $i, $p
    }
}
function show-path { ShowPath }
function reclone-zscout {
    <#
    .SYNOPSIS
      Replace the local zSCOUT backup checkout with a fresh recursive clone from GitHub.
    .DESCRIPTION
      Deletes S:\Bulzi\GitHub\Bulzi-Org\zSCOUT, then runs git clone --recurse-submodules
      from https://github.com/Bulzi-Org/zSCOUT.git. Use -Force to skip confirmation.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [switch] $Force
    )

    $parent = 'S:\Bulzi\GitHub\Bulzi-Org'
    $repo = Join-Path $parent 'zSCOUT'
    $remote = 'https://github.com/Bulzi-Org/zSCOUT.git'

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'git was not found on PATH.'
    }

    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }

    $target = "$repo from $remote with recursive submodules"
    if ($Force -or $PSCmdlet.ShouldProcess($target, 'Delete existing checkout and reclone')) {
        if (Test-Path -LiteralPath $repo) {
            Remove-Item -LiteralPath $repo -Recurse -Force
        }

        git -C $parent clone --recurse-submodules $remote
        if ($LASTEXITCODE -ne 0) {
            throw "git clone failed with exit code $LASTEXITCODE."
        }

        git -C $repo --no-pager status --short --branch
        git -C $repo --no-pager submodule status --recursive
    }
}

function Clear-Temp {
    <#
    .SYNOPSIS
      Empty common temp folders without removing the folders themselves.
    .DESCRIPTION
      Deletes contents of user TEMP/TMP, C:\Temp (if present), and C:\Windows\Temp.
      Root folders are left in place (empty when possible). In-use files are skipped.
      C:\Windows\Temp cleanup elevates via UAC when the current session is not admin.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [switch] $Force
    )

    $ErrorActionPreference = 'Continue'

    $roots = [System.Collections.Generic.List[string]]::new()
    foreach ($candidate in @(
            $env:TEMP,
            $env:TMP,
            (Join-Path $env:LOCALAPPDATA 'Temp'),
            'C:\Temp',
            'C:\Windows\Temp'
        )) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        try {
            $full = [System.IO.Path]::GetFullPath($candidate)
        }
        catch {
            continue
        }
        if (-not ($roots | Where-Object { $_.Equals($full, [StringComparison]::OrdinalIgnoreCase) })) {
            [void]$roots.Add($full)
        }
    }

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)

function Clear-TempRootLocal {
        param(
            [Parameter(Mandatory)][string] $Root
        )

        $result = [pscustomobject]@{
            Path      = $Root
            Exists    = $false
            Removed   = 0
            Failed    = 0
            Remaining = $null
            Notes     = @()
        }

        if (-not (Test-Path -LiteralPath $Root)) {
            $result.Notes += 'path does not exist (skipped)'
            return $result
        }

        $result.Exists = $true
        if (-not $PSCmdlet.ShouldProcess($Root, 'Empty folder contents')) {
            $result.Notes += 'WhatIf/skipped'
            return $result
        }

        try {
            $children = @(Get-ChildItem -LiteralPath $Root -Force -ErrorAction Stop)
        }
        catch {
            $result.Failed++
            $result.Notes += "list failed: $($_.Exception.Message)"
            return $result
        }

        foreach ($item in $children) {
            try {
                Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
                $result.Removed++
            }
            catch {
                $result.Failed++
                $result.Notes += "skip $($item.Name): $($_.Exception.Message)"
            }
        }

        try {
            $result.Remaining = @(Get-ChildItem -LiteralPath $Root -Force -ErrorAction Stop).Count
        }
        catch {
            $result.Remaining = $null
            $result.Notes += "recount failed: $($_.Exception.Message)"
        }

        return $result
    }

    $windowsTemp = 'C:\Windows\Temp'
    $needsElevation = -not $isAdmin -and (
        $roots | Where-Object { $_.Equals($windowsTemp, [StringComparison]::OrdinalIgnoreCase) }
    )

    $results = [System.Collections.Generic.List[object]]::new()

    foreach ($root in $roots) {
        if ($needsElevation -and $root.Equals($windowsTemp, [StringComparison]::OrdinalIgnoreCase)) {
            # Clean Windows\Temp in an elevated child so locked/system items can be removed when possible.
            $pwsh = if ($global:PwshExe -and (Test-Path -LiteralPath $global:PwshExe)) {
                $global:PwshExe
            }
            else {
                'C:\Program Files\PowerShell\7\pwsh.exe'
            }
            $log = Join-Path $env:TEMP ("clear-temp-windows-{0}.log" -f [guid]::NewGuid().ToString('N'))
            $elevScript = @"
`$ErrorActionPreference = 'Continue'
`$root = 'C:\Windows\Temp'
`$removed = 0; `$failed = 0; `$notes = [System.Collections.Generic.List[string]]::new()
if (-not (Test-Path -LiteralPath `$root)) {
    "EXISTS=0`nREMOVED=0`nFAILED=0`nREMAINING=`nNOTES=path does not exist" | Set-Content -LiteralPath '$log' -Encoding utf8
    exit 0
}
try { `$children = @(Get-ChildItem -LiteralPath `$root -Force -ErrorAction Stop) }
catch {
    "EXISTS=1`nREMOVED=0`nFAILED=1`nREMAINING=`nNOTES=list failed: `$(`$_.Exception.Message)" | Set-Content -LiteralPath '$log' -Encoding utf8
    exit 1
}
foreach (`$item in `$children) {
    try {
        Remove-Item -LiteralPath `$item.FullName -Recurse -Force -ErrorAction Stop
        `$removed++
    } catch {
        `$failed++
        [void]`$notes.Add(("skip {0}: {1}" -f `$item.Name, `$_.Exception.Message))
    }
}
try { `$remaining = @(Get-ChildItem -LiteralPath `$root -Force -ErrorAction Stop).Count } catch { `$remaining = '' }
@(
    "EXISTS=1"
    "REMOVED=`$removed"
    "FAILED=`$failed"
    "REMAINING=`$remaining"
    "NOTES=`$((`$notes -join ' | '))"
) -join "`n" | Set-Content -LiteralPath '$log' -Encoding utf8
"@
            Write-Host "Elevating to empty $windowsTemp (approve UAC if prompted)..." -ForegroundColor Cyan
            try {
                $p = Start-Process -FilePath $pwsh -Verb RunAs -ArgumentList @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $elevScript
                ) -Wait -PassThru
                if (Test-Path -LiteralPath $log) {
                    $map = @{}
                    Get-Content -LiteralPath $log | ForEach-Object {
                        if ($_ -match '^(.*?)=(.*)$') { $map[$matches[1]] = $matches[2] }
                    }
                    $noteText = if ($map['NOTES']) { @($map['NOTES']) } else { @() }
                    if ($p.ExitCode -ne 0 -and -not $noteText) {
                        $noteText = @("elevated process exit $($p.ExitCode)")
                    }
                    [void]$results.Add([pscustomobject]@{
                            Path      = $windowsTemp
                            Exists    = ($map['EXISTS'] -eq '1')
                            Removed   = [int]($map['REMOVED'])
                            Failed    = [int]($map['FAILED'])
                            Remaining = if ($map.ContainsKey('REMAINING') -and $map['REMAINING'] -ne '') { [int]$map['REMAINING'] } else { $null }
                            Notes     = $noteText + @('cleaned via elevation')
                        })
                    Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
                }
                else {
                    [void]$results.Add([pscustomobject]@{
                            Path      = $windowsTemp
                            Exists    = $true
                            Removed   = 0
                            Failed    = 1
                            Remaining = $null
                            Notes     = @('elevation cancelled or failed (no log)')
                        })
                }
            }
            catch {
                [void]$results.Add([pscustomobject]@{
                        Path      = $windowsTemp
                        Exists    = $true
                        Removed   = 0
                        Failed    = 1
                        Remaining = $null
                        Notes     = @("elevation failed: $($_.Exception.Message)")
                    })
            }
            continue
        }

[void]$results.Add((Clear-TempRootLocal -Root $root))
    }

    $results | ForEach-Object {
        $status = if (-not $_.Exists) { 'missing' }
        elseif ($null -ne $_.Remaining -and $_.Remaining -eq 0) { 'empty' }
        elseif ($_.Failed -gt 0) { 'partial' }
        else { 'ok' }
        [pscustomobject]@{
            Path      = $_.Path
            Status    = $status
            Removed   = $_.Removed
            Failed    = $_.Failed
            Remaining = $_.Remaining
            Notes     = ($_.Notes -join '; ')
        }
    } | Format-Table -AutoSize

    $left = @($results | Where-Object { $_.Exists -and $null -ne $_.Remaining -and $_.Remaining -gt 0 })
    if ($left.Count -gt 0) {
        Write-Warning "Some items remain (usually locked by running apps). Close apps and re-run clear-temp if needed."
    }
    else {
        Write-Host 'Temp folders emptied (roots preserved).' -ForegroundColor Green
    }
}

Set-Alias la DirA
Set-Alias ll DirA
Set-Alias l  Get-ChildItem
# eza helpers — pipe through Invoke-BatPipe (temp file + less -RFXS; -F if one screen).
# Piped eza is not a TTY, so we inject --width from the live console (unless the
# caller already passed -w/--width) so grid layouts match the real screen size.
#   e         eza (default view)
#   ea        eza -l -h -a --git --icons
#   et        eza -l -h -T --git --icons (tree)
#   ezal / el eza -l ... (like lsdl)
#   ezaa      eza -la ... (like lsda)
function Show-EzaAliasHelp {
    @'
eza aliases (PowerShell profile)

Usage:
  e [FILE]... [eza options]          eza default view | less
  ea [FILE]... [eza options]         long + all + git + icons | less
  et [FILE]... [eza options]         long + tree + git + icons | less
  ezal / el [FILE]... [eza options]  long listing | less (like lsdl)
  ezaa [FILE]... [eza options]       long + all | less (like lsda)
  ezal --help

Notes:
  All force --color=always --icons=always (pipe is not a TTY).
  Piped eza gets --width from the live console so multi-column layout matches the screen.
  Paging: less -RFXS on a temp file (q always returns; no bat required).
  Related lsd helpers: lsdl, lsda
'@ | Write-Host
}
function Invoke-EzaBat {
    param(
        [Parameter(Mandatory = $true)]
        [string[]] $EzaArgs,

        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    if (-not (Get-Command eza -ErrorAction SilentlyContinue)) {
        Write-Error 'eza not found on PATH. Install with: scoop install eza'
        return
    }
    # Pipe is not a TTY: without --width, eza falls back to one-entry-per-line (ignores screen).
    $widthArgs = @()
    $allArgs = @($EzaArgs) + @($RemainingArguments)
    if (-not (Test-CliArgsHaveWidth -CliArgs $allArgs)) {
        $widthArgs = @('--width', "$((Get-HostTerminalSize).Width)")
    }
    & eza @EzaArgs @widthArgs @RemainingArguments | Invoke-BatPipe
}
function e {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    Invoke-EzaBat -EzaArgs @('--color=always', '--icons=always') -RemainingArguments $RemainingArguments
}
function ea {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    Invoke-EzaBat -EzaArgs @('-l', '-h', '-a', '--git', '--group-directories-first', '--color=always', '--icons=always') -RemainingArguments $RemainingArguments
}
function et {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    Invoke-EzaBat -EzaArgs @('-l', '-h', '-T', '--git', '--group-directories-first', '--color=always', '--icons=always') -RemainingArguments $RemainingArguments
}
function ezal {
    <#
    .SYNOPSIS
      eza long listing paged through less (eza -l | less). Parity with lsdl.
    #>
    [CmdletBinding()]
    param(
        [Alias('h')]
        [switch] $Help,

        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    $helpTokens = @('--help', '-help', '-h', '/?', '/help')
    if ($Help -or ($RemainingArguments | Where-Object { $_ -in $helpTokens })) {
        Show-EzaAliasHelp
        return
    }
    if (-not (Get-Command eza -ErrorAction SilentlyContinue)) {
        Write-Error 'eza not found on PATH. Install with: scoop install eza'
        return
    }
    Invoke-EzaBat -EzaArgs @('-l', '-h', '--git', '--group-directories-first', '--color=always', '--icons=always') -RemainingArguments $RemainingArguments
}
# Short name for paged eza -l (same as ezal)
Set-Alias el ezal
function ezaa {
    <#
    .SYNOPSIS
      eza long listing including hidden files, paged through less (eza -la | less). Parity with lsda.
    #>
    [CmdletBinding()]
    param(
        [Alias('h')]
        [switch] $Help,

        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    $helpTokens = @('--help', '-help', '-h', '/?', '/help')
    if ($Help -or ($RemainingArguments | Where-Object { $_ -in $helpTokens })) {
        Show-EzaAliasHelp
        return
    }
    if (-not (Get-Command eza -ErrorAction SilentlyContinue)) {
        Write-Error 'eza not found on PATH. Install with: scoop install eza'
        return
    }
    Invoke-EzaBat -EzaArgs @('-l', '-h', '-a', '--git', '--group-directories-first', '--color=always', '--icons=always') -RemainingArguments $RemainingArguments
}
# Set-Alias cannot pass fixed args; use functions for lsd presets.
# Paging: temp file + less -RFXS (see Invoke-BatPipe); no bat required.
# Prefer a verified less.exe (Git/winget) over a broken Scoop shim.
$script:BatPipePager = Get-BatPipePager
function Show-LsdAliasHelp {
    @'
lsd aliases (PowerShell profile)

Usage:
  lsda [FILE]... [lsd options]
  lsdl [FILE]... [lsd options]
  lsda --help
  lsda -h

Aliases:
  lsda    lsd -la --group-directories-first --color=always --icon=always | less
          long listing including hidden entries (dirs first)
  lsdl    lsd -l --group-directories-first --color=always --icon=always | less
          long listing; pages only when taller than the viewport (output stays after q)

Options:
  -Help, -h, --help
          Show this aliases help and exit (does not run lsd --help).

Notes:
  Extra arguments are forwarded to lsd after the fixed flags.
  Directories are always listed before files (--group-directories-first).
  Pipe is not a TTY, so lsd uses --color=always --icon=always.
  This lsd build has no --width flag (that is eza-only); do not pass --width here.
  Paging: less -RFXS on a temp file (q always returns to the prompt).
  For native lsd help, run:  lsd --help
  Related eza helpers: e, ea, et, el/ezal (paged -l), ezaa (paged -la)

Examples:
  lsda
  lsda .\src
  lsdl
  lsdl .\src
  lsda --tree --depth 2
  lsda --help
'@ | Write-Host
}
function lsda {
    <#
    .SYNOPSIS
      lsd long listing including hidden files, paged through less (lsd -la | less).
    .PARAMETER Help
      Print lsda / lsd alias setup help and exit (also accepts --help and -h).
    .EXAMPLE
      lsda
    .EXAMPLE
      lsda --help
    #>
    [CmdletBinding()]
    param(
        [Alias('h')]
        [switch] $Help,

        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    # PowerShell treats bare `--help` as a remaining arg, not -Help.
    $helpTokens = @('--help', '-help', '-h', '/?', '/help')
    if ($Help -or ($RemainingArguments | Where-Object { $_ -in $helpTokens })) {
        Show-LsdAliasHelp
        return
    }
    $lsdExe = Get-ScoopAppExecutable -AppName 'lsd' -RelativeExe 'lsd.exe'
    if (-not $lsdExe) {
        $cmd = Get-Command lsd -ErrorAction SilentlyContinue
        if ($cmd) { $lsdExe = $cmd.Source }
    }
    if (-not $lsdExe) {
        Write-Error 'lsd not found on PATH. Install with: scoop install lsd'
        return
    }
    # Pipe is not a TTY: force color + icons. Do NOT pass --width — this lsd rejects it.
    & $lsdExe -l -a --group-directories-first --color=always --icon=always @RemainingArguments | Invoke-BatPipe
}
function lsdl {
    <#
    .SYNOPSIS
      lsd long listing paged through less (lsd -l | less).
    .PARAMETER Help
      Print lsda / lsd alias setup help and exit (also accepts --help and -h).
    .EXAMPLE
      lsdl
    .EXAMPLE
      lsdl .\src
    #>
    [CmdletBinding()]
    param(
        [Alias('h')]
        [switch] $Help,

        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    $helpTokens = @('--help', '-help', '-h', '/?', '/help')
    if ($Help -or ($RemainingArguments | Where-Object { $_ -in $helpTokens })) {
        Show-LsdAliasHelp
        return
    }
    $lsdExe = Get-ScoopAppExecutable -AppName 'lsd' -RelativeExe 'lsd.exe'
    if (-not $lsdExe) {
        $cmd = Get-Command lsd -ErrorAction SilentlyContinue
        if ($cmd) { $lsdExe = $cmd.Source }
    }
    if (-not $lsdExe) {
        Write-Error 'lsd not found on PATH. Install with: scoop install lsd'
        return
    }
    # Do NOT pass --width — this lsd build errors: unexpected argument '--width'.
    & $lsdExe -l --group-directories-first --color=always --icon=always @RemainingArguments | Invoke-BatPipe
}
# Set-Alias cannot pass fixed args or pipes; use a function for rg | less.
function rgb {
    <#
    .SYNOPSIS
      ripgrep with color, paged through less.
    .EXAMPLE
      rgb test
    .EXAMPLE
      rgb -n -i pattern path\
    #>
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    if (-not (Get-Command rg -ErrorAction SilentlyContinue)) {
        Write-Error 'rg (ripgrep) not found on PATH. Install with: scoop install ripgrep'
        return
    }
    & rg --color always @RemainingArguments | Invoke-BatPipe
}
Set-Alias ci code-insiders
Set-Alias which Where.exe
Set-Alias path ShowPath
Set-Alias show-path ShowPath
Set-Alias clear-temp Clear-Temp
Set-Alias claude-code C:\Users\robb_\.local\bin\claude.exe
# GitHub Copilot desktop app (not CLI). Bare `copilot` is GitHub.Copilot CLI on PATH.
function copilot-app {
    <#
    .SYNOPSIS
      Launch the GitHub Copilot desktop app (GitHub.CopilotApp).
    .DESCRIPTION
      Starts github.exe from the per-user Copilot App install. Does not invoke the
      Copilot CLI (`copilot` / WinGet Links), npm shim, or VS Code copilot-shim.
    .EXAMPLE
      copilot-app
    #>
    [CmdletBinding()]
    param()
    $exe = Join-Path $env:LOCALAPPDATA 'Programs\GitHub Copilot\github.exe'
    if (-not (Test-Path -LiteralPath $exe)) {
        Write-Error "GitHub Copilot App not found at $exe. Install with: winget install GitHub.CopilotApp"
        return
    }
    Start-Process -FilePath $exe
}
# Prefer stable install path over PATH shims when invoking pwsh from scripts
function Invoke-Pwsh {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [object[]] $RemainingArguments
    )
    $exe = if ($global:PwshExe -and (Test-Path -LiteralPath $global:PwshExe)) {
        $global:PwshExe
    } else {
        'C:\Program Files\PowerShell\7\pwsh.exe'
    }
    & $exe @RemainingArguments
}
Set-Alias -Name pwsh7 -Value Invoke-Pwsh -Force -Option AllScope -ErrorAction SilentlyContinue

# Oz CLI: `oz <prompt...>` -> warp agent run --prompt "..."
# Uses the desktop/Oz binary so bare `warp` (Agent CLI TUI) is not shadowed.
function oz {
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true, Position = 0)]
        [string[]] $PromptWords
    )
    $ozExe = 'C:\Program Files\Warp\warp.exe'
    if (-not (Test-Path -LiteralPath $ozExe)) {
        Write-Error "Oz CLI not found at $ozExe"
        return
    }
    if (-not $PromptWords -or $PromptWords.Count -eq 0) {
        Write-Host 'Usage: oz <prompt...>' -ForegroundColor Yellow
        Write-Host 'Example: oz summarize this directory' -ForegroundColor DarkGray
        Write-Host 'For Oz subcommands: & "C:\Program Files\Warp\warp.exe" <command>' -ForegroundColor DarkGray
        return
    }
    $prompt = ($PromptWords -join ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($prompt)) {
        Write-Error 'Empty prompt.'
        return
    }
    & $ozExe agent run --prompt $prompt
}
#endregion

#region Optional extras (disabled)
# . (Join-Path $HOME 'OneDrive\Documents\PowerShell\Aliases.ps1')
# Import-Module Microsoft.WinGet.CommandNotFound -ErrorAction SilentlyContinue
#endregion



function zs {
    <#
    .SYNOPSIS
      Change directory to the zSCOUT repo root.
    #>
    Set-Location 'S:\GitHub\Bulzi-Org\zSCOUT'
}
function zs01-wifi {
    <#
    .SYNOPSIS
      Open/attach a WSL tmux session and SSH to zSCOUT01 over WiFi (192.168.11.1).
    .PARAMETER Session
      tmux session name. Defaults to zscout01. Re-run with the same name to resume.
    .EXAMPLE
      zs01-wifi
    .EXAMPLE
      zs01-wifi field
    .EXAMPLE
      zs01-wifi -Session work
    #>
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [ValidatePattern('^[A-Za-z0-9_.:-]+$')]
        [string] $Session = 'zscout01'
    )
    wsl -e bash -lc "tmux new-session -A -s $($Session) -- ssh zscout01-wifi"
}


function zs-deploy {
    <#
    .SYNOPSIS
      Stop, pull, and restart the zSCOUT stack on a unit via deploy-cm5.sh.
    .PARAMETER HostName
      SSH host alias or number (e.g. zscout02, 02, 2). Defaults to zscout02.
    .PARAMETER DeployDir
      Remote deploy directory. Defaults to /opt/zscout/hw-test.
    .EXAMPLE
      zs-deploy
    .EXAMPLE
      zs-deploy 01
    .EXAMPLE
      zs-deploy zscout02
    #>
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string] $HostName = 'zscout02',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string] $DeployDir = '/opt/zscout/hw-test'
    )

    if ($HostName -match '^(?:zscout)?0*([0-9]+)$') {
        $HostName = 'zscout{0:D2}' -f [int]$Matches[1]
    }

    $remote = "cd $DeployDir && sudo ./deploy-cm5.sh"
    Write-Host "Deploying on $HostName ($remote) ..." -ForegroundColor Cyan
    ssh $HostName $remote
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Deploy failed on $HostName (exit $LASTEXITCODE)"
        return
    }
    Write-Host "Deploy finished on $HostName" -ForegroundColor Green
}

function zs01-deploy {
    <#
    .SYNOPSIS
      Run deploy-cm5.sh on zscout01.
    #>
    zs-deploy zscout01
}

function zs02-deploy {
    <#
    .SYNOPSIS
      Run deploy-cm5.sh on zscout02.
    #>
    zs-deploy zscout02
}

function zs02-wifi {
    <#
    .SYNOPSIS
      Open/attach a WSL tmux session and SSH to zSCOUT02 over WiFi (192.168.12.1).
    .PARAMETER Session
      tmux session name. Defaults to zscout02. Re-run with the same name to resume.
    .EXAMPLE
      zs02-wifi
    #>
    param(
        [Parameter(Position = 0)]
        [ValidateNotNullOrEmpty()]
        [ValidatePattern('^[A-Za-z0-9_.:-]+$')]
        [string] $Session = 'zscout02'
    )
    wsl -e bash -lc "tmux new-session -A -s $($Session) -- ssh zscout02-wifi"
}

function zscout-serial {
    <#
    .SYNOPSIS
      Open SimplySerial on the zSCOUT USB-UART (COM5 @ 115200 8N1).
    .DESCRIPTION
      Starts Scoop SimplySerial (ss) on COM5 at 115200 baud, 8 data bits,
      no parity, 1 stop bit. Exit with Ctrl+Q.
    .PARAMETER Port
      COM port number. Defaults to 5 (COM5).
    .PARAMETER Baud
      Baud rate. Defaults to 115200.
    .EXAMPLE
      zscout-serial
    .EXAMPLE
      zscout-serial -Port 4
    #>
    param(
        [Parameter()]
        [ValidateRange(1, 256)]
        [int] $Port = 5,

        [Parameter()]
        [ValidateRange(1200, 3000000)]
        [int] $Baud = 115200
    )

    $ss = Get-Command ss -ErrorAction SilentlyContinue
    if (-not $ss) {
        $candidates = @(
            (Join-Path $HOME 'scoop\shims\ss.exe'),
            (Join-Path $HOME 'scoop\apps\simplyserial\current\ss.exe')
        )
        foreach ($c in $candidates) {
            if (Test-Path -LiteralPath $c) {
                $ss = $c
                break
            }
        }
    }
    if (-not $ss) {
        Write-Error 'SimplySerial (ss) not found. Install with: scoop install extras/simplyserial'
        return
    }

    $ssPath = if ($ss -is [string]) { $ss } else { $ss.Source }
    Write-Host "SimplySerial COM$Port @ $Baud 8N1 (Ctrl+Q to exit)" -ForegroundColor Cyan
    & $ssPath "-com:$Port" "-baud:$Baud" '-parity:none' '-databits:8' '-stopbits:1' '-exitkey:Q'
}

function download-zscout {
    <#
    .SYNOPSIS
      Download the latest (or a given) zSCOUT-image-CM5 release into C:\RaspberryPi and reassemble the multi-part zip.
    .PARAMETER Tag
      Release tag (e.g. v20260916-b589e59). Default: latest.
    .PARAMETER OutDir
      Destination directory. Default: C:\RaspberryPi
    .PARAMETER SkipAssemble
      Only download assets; do not join .part.* into a single zip.
    .EXAMPLE
      download-zscout
    .EXAMPLE
      download-zscout v20260916-b589e59
    .EXAMPLE
      download-zscout -OutDir D:\Images
    #>
    param(
        [Parameter(Position = 0)]
        [string] $Tag = '',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string] $OutDir = 'C:\RaspberryPi',

        [Parameter()]
        [switch] $SkipAssemble
    )

    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        Write-Error 'gh CLI not found on PATH. Install GitHub CLI and auth with: gh auth login'
        return
    }

    New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

    if ([string]::IsNullOrWhiteSpace($Tag)) {
        $Tag = gh release view --repo Bulzi-Org/zSCOUT-image-CM5 --json tagName -q .tagName
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($Tag)) {
            Write-Error 'Could not resolve latest release tag for Bulzi-Org/zSCOUT-image-CM5'
            return
        }
    }

    Write-Host "Downloading Bulzi-Org/zSCOUT-image-CM5 $Tag -> $OutDir ..." -ForegroundColor Cyan
    gh release download $Tag --repo Bulzi-Org/zSCOUT-image-CM5 --dir $OutDir --clobber
    if ($LASTEXITCODE -ne 0) {
        Write-Error "gh release download failed (exit $LASTEXITCODE)"
        return
    }

    if ($SkipAssemble) {
        Write-Host "Download finished (SkipAssemble). Files in $OutDir" -ForegroundColor Green
        Get-ChildItem $OutDir -Filter '*zSCOUT-CM5*' | Sort-Object Name | Format-Table Name, Length -AutoSize
        return
    }

    # Only assemble parts for THIS release. Never glob all image_*.part.* in the
    # folder — leftover parts from older tags would be concatenated into a corrupt zip.
    # Prefer stem from downloaded part files that match the release tag hash/date,
    # else from SHA256SUMS zip line, else newest single stem with a complete part set.
    $tagStem = $null
    if ($Tag -match 'v?(\d{8})-([0-9a-fA-F]+)') {
        $tagStem = "$($Matches[1])-$($Matches[2])"
    }

    $allParts = @(Get-ChildItem -Path $OutDir -Filter 'image_*-zSCOUT-CM5-lite.zip.part.*' -File -ErrorAction SilentlyContinue)
    $stem = $null
    if ($tagStem) {
        $tagged = @($allParts | Where-Object { $_.Name -like "image_$tagStem-zSCOUT-CM5-lite.zip.part.*" })
        if ($tagged.Count -gt 0) {
            $stem = "image_$tagStem-zSCOUT-CM5-lite.zip"
        }
    }
    if (-not $stem) {
        $sumsProbe = Join-Path $OutDir 'SHA256SUMS'
        if (Test-Path $sumsProbe) {
            $zipLine = Get-Content $sumsProbe | Where-Object { $_ -match 'image_\S+-zSCOUT-CM5-lite\.zip(\s|$)' -and $_ -notmatch '\.part\.' } | Select-Object -First 1
            if ($zipLine -match '(image_\S+-zSCOUT-CM5-lite\.zip)') {
                $stem = $Matches[1]
            }
        }
    }
    if (-not $stem -and $allParts.Count -gt 0) {
        # Group by stem; pick the stem with the highest part count / newest mtime
        $groups = $allParts | ForEach-Object {
            [pscustomobject]@{
                Part = $_
                Stem = ($_.Name -replace '\.part\.\d+$', '')
            }
        } | Group-Object Stem
        $stem = ($groups | Sort-Object @{e = { $_.Count }; desc = $true }, @{e = { ($_.Group | Measure-Object LastWriteTime -Maximum).Maximum }; desc = $true } | Select-Object -First 1).Name
        Write-Host "Warning: could not bind parts to tag '$Tag'; using stem '$stem'" -ForegroundColor Yellow
    }

    $parts = @()
    if ($stem) {
        $parts = @($allParts |
            Where-Object { $_.Name -like "$stem.part.*" } |
            Sort-Object { if ($_.Name -match '\.part\.(\d+)$') { [int]$Matches[1] } else { 0 } })
    }

    if ($parts.Count -eq 0) {
        $zip = Get-ChildItem -Path $OutDir -Filter 'image_*-zSCOUT-CM5-lite.zip' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notmatch '\.part\.' } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($zip) {
            Write-Host "Download finished: $($zip.FullName)" -ForegroundColor Green
        } else {
            Write-Host "Download finished. No zip parts found to assemble in $OutDir" -ForegroundColor Yellow
            Get-ChildItem $OutDir | Sort-Object Name | Format-Table Name, Length -AutoSize
        }
        return
    }

    $outZipName = $stem
    $outZip = Join-Path $OutDir $outZipName

    Write-Host "Assembling $($parts.Count) part(s) for $outZipName only (ignoring other release leftovers)..." -ForegroundColor Cyan
    $dest = [System.IO.File]::Create($outZip)
    try {
        foreach ($p in $parts) {
            Write-Host "  + $($p.Name) ($([math]::Round($p.Length / 1MB, 1)) MiB)" -ForegroundColor DarkGray
            $src = [System.IO.File]::OpenRead($p.FullName)
            try {
                $src.CopyTo($dest)
            } finally {
                $src.Dispose()
            }
        }
    } finally {
        $dest.Dispose()
    }

    $sums = Join-Path $OutDir 'SHA256SUMS'
    if (Test-Path $sums) {
        Write-Host 'Verifying SHA256 (zip line in SHA256SUMS)...' -ForegroundColor Cyan
        $line = Get-Content $sums | Where-Object { $_ -match [regex]::Escape($outZipName) -and $_ -notmatch '\.part\.' } | Select-Object -First 1
        if ($line -match '^([A-Fa-f0-9]{64})\s+(\S+)') {
            $expect = $Matches[1].ToLowerInvariant()
            $hash = (Get-FileHash -Algorithm SHA256 -Path $outZip).Hash.ToLowerInvariant()
            if ($hash -eq $expect) {
                Write-Host "SHA256 OK: $outZipName" -ForegroundColor Green
            } else {
                Write-Error "SHA256 MISMATCH for $outZipName`n  expected $expect`n  got      $hash`n  (delete mixed leftover .part.* files in $OutDir and re-run)"
                return
            }
        } else {
            Write-Host 'No matching SHA256SUMS line for assembled zip; skipped verify.' -ForegroundColor Yellow
        }
    }

    Write-Host "Done: $outZip" -ForegroundColor Green
    Write-Host "Next: expand the zip, then flash the .img (Raspberry Pi Imager / Win32DiskImager)." -ForegroundColor DarkGray
}


#region Environment-setup secrets
$__envSecrets = Join-Path $HOME '.config\environment-setup\secrets.env'
if (Test-Path -LiteralPath $__envSecrets) {
    Get-Content -LiteralPath $__envSecrets | ForEach-Object {
        $line = $_.Trim()
        if (-not $line -or $line.StartsWith('#')) { return }
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') {
            $name = $Matches[1]
            $val = $Matches[2].Trim().Trim('"').Trim("'")
            Set-Item -Path "Env:$name" -Value $val
        }
    }
}
Remove-Variable __envSecrets -ErrorAction SilentlyContinue
#endregion
