#Requires -Version 7.0
<#
.SYNOPSIS
  Install Cursor Agent CLI bridge + Warp file-based MCP server (cursor-agent).

.DESCRIPTION
  Sets up a local MCP server so Warp Agent can call Cursor's agent CLI via
  @devshah7/cursor-cli-mcp.

  This script:
    - Ensures Node.js/npm are available
    - Installs @devshah7/cursor-cli-mcp globally
    - Builds %USERPROFILE%\.warp\bin\cursor-agent-bridge.exe (stdio-safe launcher)
    - Merges a "cursor-agent" entry into %USERPROFILE%\.warp\.mcp.json
    - Uses forward-slash paths (required: Warp fails on Windows backslash escapes)

  Does NOT commit secrets. Does not modify Warp cloud/team MCP objects.

.PARAMETER WorkspaceAllowlist
  Semicolon-separated absolute paths Cursor Agent may use as workspace.
  Defaults to common dev folders under the user profile that exist.

.PARAMETER SkipNpmInstall
  Skip npm install -g if the package is already present.

.PARAMETER ForceBridgeRebuild
  Rebuild cursor-agent-bridge.exe even if it already exists.

.EXAMPLE
  pwsh -File .\os\windows\bin\Install-WarpCursorAgentMcp.ps1

.EXAMPLE
  Install-WarpCursorAgentMcp.ps1 -WorkspaceAllowlist 'C:/Users/you/source;C:/Users/you/GitHub'
#>
[CmdletBinding()]
param(
    [string] $WorkspaceAllowlist = '',
    [switch] $SkipNpmInstall,
    [switch] $ForceBridgeRebuild
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step([string] $Message) {
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Ok([string] $Message) {
    Write-Host "    OK: $Message" -ForegroundColor Green
}

function Write-WarnLine([string] $Message) {
    Write-Host "    WARN: $Message" -ForegroundColor Yellow
}

function Resolve-Node {
    $node = Get-Command node.exe -ErrorAction SilentlyContinue
    if (-not $node) {
        throw "node.exe not found on PATH. Install Node.js 20+ first (see os/windows/TOOLS.md)."
    }
    $npm = Get-Command npm.cmd -ErrorAction SilentlyContinue
    if (-not $npm) {
        $npm = Get-Command npm -ErrorAction SilentlyContinue
    }
    if (-not $npm) {
        throw "npm not found on PATH."
    }
    return [pscustomobject]@{
        Node = $node.Source
        Npm  = $npm.Source
    }
}

function Get-DefaultAllowlist {
    $candidates = @(
        (Join-Path $env:USERPROFILE 'source'),
        (Join-Path $env:USERPROFILE 'Documents'),
        (Join-Path $env:USERPROFILE 'GitHub'),
        (Join-Path $env:USERPROFILE 'EspProjects'),
        (Join-Path $env:USERPROFILE 'Scripts'),
        (Join-Path $env:USERPROFILE 'Test'),
        (Join-Path $env:USERPROFILE 'Downloads'),
        (Join-Path $env:USERPROFILE 'Environment-setup')
    )
    $existing = @($candidates | Where-Object { Test-Path -LiteralPath $_ })
    if ($existing.Count -eq 0) {
        $existing = @($env:USERPROFILE)
    }
    # Warp JSON re-parse breaks on backslash escapes; always emit forward slashes.
    return (($existing | ForEach-Object { ($_ -replace '\\', '/') }) -join ';')
}

function ConvertTo-FwdPath([string] $Path) {
    return ($Path -replace '\\', '/')
}

function Build-CursorAgentBridge {
    param(
        [string] $OutExe,
        [switch] $Force
    )

    if ((Test-Path -LiteralPath $OutExe) -and -not $Force) {
        Write-Ok "Bridge already exists: $OutExe"
        return
    }

    $cscCandidates = @(
        (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
        (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
    )
    $csc = $cscCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $csc) {
        throw "csc.exe not found. Install .NET Framework 4.x developer pack or build tools."
    }

    $src = Join-Path $env:TEMP 'cursor-agent-bridge.cs'
    @'
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

class CursorAgentBridge {
  static string Quote(string value) {
    if (string.IsNullOrEmpty(value)) return "\"\"";
    if (value.IndexOfAny(new char[] {' ', '\t', '"'}) < 0) return value;
    return "\"" + value.Replace("\"", "\\\"") + "\"";
  }

  static int Main(string[] args) {
    try {
      var local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
      var versionsRoot = Path.Combine(local, "cursor-agent", "versions");
      if (!Directory.Exists(versionsRoot)) {
        Console.Error.WriteLine("cursor-agent versions directory not found: " + versionsRoot);
        Console.Error.WriteLine("Install Cursor CLI: irm 'https://cursor.com/install?win32=true' | iex");
        return 127;
      }

      var versionDir = Directory.GetDirectories(versionsRoot)
        .Select(d => new DirectoryInfo(d))
        .Where(d => Regex.IsMatch(d.Name, @"^\d{4}\.\d{1,2}\.\d{1,2}(-\d{2}-\d{2}-\d{2})?-[a-f0-9]+$"))
        .OrderByDescending(d => d.Name)
        .FirstOrDefault();

      if (versionDir == null) {
        Console.Error.WriteLine("No cursor-agent version directories found under " + versionsRoot);
        return 127;
      }

      var nodePath = Path.Combine(versionDir.FullName, "node.exe");
      var indexPath = Path.Combine(versionDir.FullName, "index.js");
      if (!File.Exists(nodePath) || !File.Exists(indexPath)) {
        Console.Error.WriteLine("node.exe or index.js missing in " + versionDir.FullName);
        return 127;
      }

      var sb = new StringBuilder();
      sb.Append(Quote(indexPath));
      foreach (var a in args) {
        sb.Append(' ');
        sb.Append(Quote(a));
      }

      var psi = new ProcessStartInfo {
        FileName = nodePath,
        Arguments = sb.ToString(),
        UseShellExecute = false,
      };

      using (var p = Process.Start(psi)) {
        if (p == null) {
          Console.Error.WriteLine("Failed to start cursor-agent");
          return 1;
        }
        p.WaitForExit();
        return p.ExitCode;
      }
    } catch (Exception ex) {
      Console.Error.WriteLine(ex.Message);
      return 1;
    }
  }
}
'@ | Set-Content -Path $src -Encoding ASCII

    $outDir = Split-Path -Parent $OutExe
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    & $csc /nologo /optimize /out:$OutExe $src
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to compile cursor-agent-bridge.exe (csc exit $LASTEXITCODE)"
    }
    Write-Ok "Built bridge: $OutExe"
}

function Merge-WarpMcpConfig {
    param(
        [string] $McpJsonPath,
        [string] $NodePath,
        [string] $PackageEntry,
        [string] $BridgePath,
        [string] $Allowlist
    )

    $dir = Split-Path -Parent $McpJsonPath
    New-Item -ItemType Directory -Force -Path $dir | Out-Null

    $root = [ordered]@{ mcpServers = [ordered]@{} }
    if (Test-Path -LiteralPath $McpJsonPath) {
        try {
            $existing = Get-Content -LiteralPath $McpJsonPath -Raw | ConvertFrom-Json
            if ($existing.mcpServers) {
                foreach ($p in $existing.mcpServers.PSObject.Properties) {
                    $root.mcpServers[$p.Name] = $p.Value
                }
            }
        } catch {
            Write-WarnLine "Existing $McpJsonPath was invalid JSON; recreating cursor-agent entry only after backup."
            Copy-Item -LiteralPath $McpJsonPath -Destination ($McpJsonPath + ".bak-" + (Get-Date -Format 'yyyyMMddHHmmss')) -Force
        }
    }

    # Remove legacy broken name if present
    if ($root.mcpServers.Contains('cursor-cli')) {
        $root.mcpServers.Remove('cursor-cli')
        Write-WarnLine "Removed legacy 'cursor-cli' MCP entry (use cursor-agent)."
    }

    $root.mcpServers['cursor-agent'] = [ordered]@{
        command = (ConvertTo-FwdPath $NodePath)
        args    = @((ConvertTo-FwdPath $PackageEntry))
        env     = [ordered]@{
            AGENT_BINARY_PATH   = (ConvertTo-FwdPath $BridgePath)
            WORKSPACE_ALLOWLIST = $Allowlist
            AGENT_TIMEOUT_MS    = '300000'
        }
    }

    $json = $root | ConvertTo-Json -Depth 10
    # ConvertTo-Json may emit \\ ; normalize path-like values via node for stable forward slashes
    $tmpIn = Join-Path $env:TEMP 'warp-mcp-merge-in.json'
    $tmpOut = Join-Path $env:TEMP 'warp-mcp-merge-out.json'
    [System.IO.File]::WriteAllText($tmpIn, $json)
    $nodeExe = (Get-Command node.exe).Source
    & $nodeExe -e @"
const fs = require('fs');
const j = JSON.parse(fs.readFileSync(process.argv[1], 'utf8'));
const ca = j.mcpServers['cursor-agent'];
const fwd = (s) => typeof s === 'string' ? s.replace(/\\\\/g, '/').replace(/\\/g, '/') : s;
ca.command = fwd(ca.command);
ca.args = (ca.args || []).map(fwd);
if (ca.env) {
  for (const k of Object.keys(ca.env)) ca.env[k] = fwd(ca.env[k]);
}
fs.writeFileSync(process.argv[2], JSON.stringify(j, null, 2) + '\n');
"@ $tmpIn $tmpOut
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to normalize MCP JSON paths with node."
    }
    Copy-Item -LiteralPath $tmpOut -Destination $McpJsonPath -Force
    Write-Ok "Wrote MCP config: $McpJsonPath"
}

# --- main ---
Write-Step "Resolving Node/npm"
$tools = Resolve-Node
Write-Ok "node: $($tools.Node)"
Write-Ok "npm:  $($tools.Npm)"

Write-Step "Installing @devshah7/cursor-cli-mcp (global)"
if (-not $SkipNpmInstall) {
    & $tools.Npm install -g '@devshah7/cursor-cli-mcp'
    if ($LASTEXITCODE -ne 0) {
        throw "npm install -g @devshah7/cursor-cli-mcp failed (exit $LASTEXITCODE)"
    }
    Write-Ok "npm package installed"
} else {
    Write-Ok "Skipped npm install (-SkipNpmInstall)"
}

$npmRoot = & $tools.Npm root -g
$packageEntry = Join-Path $npmRoot '@devshah7\cursor-cli-mcp\dist\index.js'
if (-not (Test-Path -LiteralPath $packageEntry)) {
    throw "Package entry not found: $packageEntry"
}
Write-Ok "Package entry: $packageEntry"

Write-Step "Building cursor-agent-bridge.exe"
$bridge = Join-Path $env:USERPROFILE '.warp\bin\cursor-agent-bridge.exe'
Build-CursorAgentBridge -OutExe $bridge -Force:$ForceBridgeRebuild

Write-Step "Checking Cursor Agent CLI"
$cursorAgentCmd = Join-Path $env:LOCALAPPDATA 'cursor-agent\cursor-agent.cmd'
if (Test-Path -LiteralPath $cursorAgentCmd) {
    try {
        $status = & $bridge status 2>&1 | Out-String
        Write-Ok ($status.Trim())
    } catch {
        Write-WarnLine "Bridge status check failed. Sign in with: cursor-agent login  (or agent login)"
    }
} else {
    Write-WarnLine "Cursor CLI not found at $cursorAgentCmd"
    Write-WarnLine "Install: irm 'https://cursor.com/install?win32=true' | iex"
    Write-WarnLine "Then: cursor-agent login"
}

if ([string]::IsNullOrWhiteSpace($WorkspaceAllowlist)) {
    $WorkspaceAllowlist = Get-DefaultAllowlist
} else {
    $WorkspaceAllowlist = (($WorkspaceAllowlist -split ';' | ForEach-Object { ConvertTo-FwdPath $_.Trim() } | Where-Object { $_ }) -join ';')
}
Write-Ok "WORKSPACE_ALLOWLIST=$WorkspaceAllowlist"

Write-Step "Updating ~/.warp/.mcp.json"
$mcpPath = Join-Path $env:USERPROFILE '.warp\.mcp.json'
Merge-WarpMcpConfig -McpJsonPath $mcpPath -NodePath $tools.Node -PackageEntry $packageEntry -BridgePath $bridge -Allowlist $WorkspaceAllowlist

Write-Host ""
Write-Host "Done." -ForegroundColor Green
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Fully quit and restart Warp (so file-based MCP is reloaded)."
Write-Host "  2. Settings -> Agents -> MCP servers: confirm 'cursor-agent' is present/running."
Write-Host "  3. New Agent chat:  Use cursor-agent agent_status and report the result"
Write-Host ""
Write-Host "Notes:" -ForegroundColor DarkGray
Write-Host "  - File-based MCP cannot be edited in the Warp UI (expected)."
Write-Host "  - Always use forward slashes in MCP JSON paths on Windows."
Write-Host "  - Docs: docs/tooling/warp-cursor-agent-mcp.md"
