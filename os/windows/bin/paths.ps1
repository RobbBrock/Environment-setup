<#
.SYNOPSIS
  List PATH entries for the current session, user, and/or machine scope.
.DESCRIPTION
  Replaces the accidental PATH dump that used to live in this filename (PowerShell
  tried to execute the first directory as a command). Default matches ShowPath /
  `path` in the PowerShell profile: numbered session $env:Path entries.
.PARAMETER Scope
  Which PATH store to print. Session is the live process path; User/Machine read
  the persistent environment values; All prints each in turn.
.PARAMETER Check
  Mark each entry OK or MISS based on whether the directory exists.
.PARAMETER MissingOnly
  Only print entries whose directory is missing (implies -Check).
.PARAMETER Unique
  Skip case-insensitive duplicate directories within a scope.
.PARAMETER Help
  Print usage and exit (also accepts --help and -h).
.EXAMPLE
  paths
.EXAMPLE
  paths -Scope All -Check
.EXAMPLE
  paths -Scope User -MissingOnly
.EXAMPLE
  paths --help
#>
[CmdletBinding()]
param(
    # Not ValidateSet here: bare `--help` binds positionally to $Scope first.
    [Parameter(Position = 0)]
    [string] $Scope = 'Session',

    [switch] $Check,

    [switch] $MissingOnly,

    [switch] $Unique,

    [Alias('h')]
    [switch] $Help
)

function Show-PathsHelp {
    @'
paths - List PATH entries for session, user, and/or machine scope.

Usage:
  paths [-Scope Session|User|Machine|All] [-Check] [-MissingOnly] [-Unique]
  paths --help
  paths -h

Options:
  -Scope <name>   PATH store to print (default: Session).
                  Session = live $env:Path; User/Machine = persistent env;
                  All = each scope in turn.
  -Check          Mark each entry OK or MISS (directory exists?).
  -MissingOnly    Only print missing directories (implies -Check).
  -Unique         Skip case-insensitive duplicate directories within a scope.
  -Help, -h, --help
                  Show this help and exit.

Examples:
  paths
  paths -Scope All -Check
  paths -Scope User -MissingOnly
  paths --help
'@ | Write-Host
}

# PowerShell treats bare `--help` as a positional string, not -Help.
if ($Help -or $Scope -in @('--help', '-help', '-h', '/?', '/help')) {
    Show-PathsHelp
    return
}

$validScopes = @('Session', 'User', 'Machine', 'All')
if ($Scope -notin $validScopes) {
    Write-Error "Invalid -Scope '$Scope'. Expected one of: $($validScopes -join ', '). Use paths --help."
    return
}

if ($MissingOnly) {
    $Check = $true
}

function Get-PathEntries {
    param(
        [AllowNull()]
        [string] $Raw
    )

    if ([string]::IsNullOrWhiteSpace($Raw)) {
        return @()
    }

    $sep = [System.IO.Path]::PathSeparator
    $Raw -split [regex]::Escape($sep) |
        ForEach-Object { $_.Trim().Trim('"') } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
}

function Write-PathList {
    param(
        [string] $Title,
        [string[]] $Entries
    )

    if (-not [string]::IsNullOrWhiteSpace($Title)) {
        Write-Host $Title -ForegroundColor Cyan
    }

    $i = 0
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    foreach ($p in $Entries) {
        if ($Unique -and -not $seen.Add($p)) {
            continue
        }

        $exists = $false
        try {
            $exists = Test-Path -LiteralPath $p
        }
        catch {
            $exists = $false
        }

        if ($MissingOnly -and $exists) {
            continue
        }

        $i++
        if ($Check) {
            $mark = if ($exists) { 'OK  ' } else { 'MISS' }
            '{0:D2}: [{1}] {2}' -f $i, $mark, $p
        }
        else {
            '{0:D2}: {1}' -f $i, $p
        }
    }

    if ($i -eq 0) {
        Write-Host '(none)' -ForegroundColor DarkGray
    }
}

switch ($Scope) {
    'Session' {
        Write-PathList -Title '' -Entries @(Get-PathEntries -Raw $env:Path)
    }
    'User' {
        $raw = [Environment]::GetEnvironmentVariable('Path', 'User')
        Write-PathList -Title 'User PATH' -Entries @(Get-PathEntries -Raw $raw)
    }
    'Machine' {
        $raw = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        Write-PathList -Title 'Machine PATH' -Entries @(Get-PathEntries -Raw $raw)
    }
    'All' {
        Write-PathList -Title 'Session PATH' -Entries @(Get-PathEntries -Raw $env:Path)
        Write-Host ''
        $userRaw = [Environment]::GetEnvironmentVariable('Path', 'User')
        Write-PathList -Title 'User PATH' -Entries @(Get-PathEntries -Raw $userRaw)
        Write-Host ''
        $machineRaw = [Environment]::GetEnvironmentVariable('Path', 'Machine')
        Write-PathList -Title 'Machine PATH' -Entries @(Get-PathEntries -Raw $machineRaw)
    }
}
