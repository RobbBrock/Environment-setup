# Warp + Cursor Agent MCP (Windows)

Give Warp Agent access to Cursor’s `agent` CLI through a local MCP server named **`cursor-agent`**.

## What this is

| Piece | Role |
|-------|------|
| Cursor Agent CLI | Cursor’s terminal agent (`cursor-agent` / `agent`) |
| `@devshah7/cursor-cli-mcp` | MCP server that wraps the CLI (`agent_status`, `run_agent`, …) |
| `cursor-agent-bridge.exe` | Small Windows launcher so MCP can spawn the CLI without `.cmd`/`.ps1` issues |
| `~/.warp/.mcp.json` | Warp **file-based** MCP config (global) |

Cursor Agent is an **MCP client**, not an MCP server. Warp does not load “Cursor Agent” directly; it loads this bridge package.

## Prerequisites

- Windows
- PowerShell 7+
- Node.js 20+ and npm (`os/windows/TOOLS.md`)
- .NET Framework 4.x `csc.exe` (to build the bridge)
- [Cursor Agent CLI](https://cursor.com/docs/cli) installed and logged in:

```powershell
irm 'https://cursor.com/install?win32=true' | iex
cursor-agent login
cursor-agent status
```

- Warp with file-based MCP enabled (default for `~/.warp/.mcp.json`)

## Install (recommended)

From this repo:

```powershell
pwsh -File .\os\windows\bin\Install-WarpCursorAgentMcp.ps1
```

Optional allowlist (forward slashes or backslashes; script normalizes to `/`):

```powershell
pwsh -File .\os\windows\bin\Install-WarpCursorAgentMcp.ps1 `
  -WorkspaceAllowlist 'C:/Users/you/source;C:/Users/you/GitHub'
```

After install, **fully quit and restart Warp**.

## What the script writes

### Bridge

`%USERPROFILE%\.warp\bin\cursor-agent-bridge.exe`

### MCP config (merged)

`%USERPROFILE%\.warp\.mcp.json` — adds/updates:

```json
{
  "mcpServers": {
    "cursor-agent": {
      "command": "C:/Program Files/nodejs/node.exe",
      "args": [
        "C:/Users/you/AppData/Roaming/npm/node_modules/@devshah7/cursor-cli-mcp/dist/index.js"
      ],
      "env": {
        "AGENT_BINARY_PATH": "C:/Users/you/.warp/bin/cursor-agent-bridge.exe",
        "WORKSPACE_ALLOWLIST": "C:/Users/you/source;...",
        "AGENT_TIMEOUT_MS": "300000"
      }
    }
  }
}
```

Paths are machine-specific; do not commit your live `~/.warp/.mcp.json`.

## Critical Windows path rule

Warp re-parses resolved MCP JSON. **Backslash paths break it** (`invalid escape` on sequences like `\U` in `C:\Users\...`).

Always use **forward slashes** in MCP JSON on Windows:

- Good: `C:/Users/you/.warp/bin/cursor-agent-bridge.exe`
- Bad: `C:\Users\you\.warp\bin\cursor-agent-bridge.exe`

## Warp UI notes

- File-based servers are **not editable** in Settings (`Editing of file-based MCP unimplemented`). Change `~/.warp/.mcp.json` or re-run the install script.
- Edit Config showing empty `serverUrl` is a UI stub for file-based entries — ignore it.
- Prefer the server name **`cursor-agent`** (not a broken legacy `cursor-cli` entry).

## Test

### Terminal

```powershell
& "$env:USERPROFILE\.warp\bin\cursor-agent-bridge.exe" status
```

Expected: logged-in Cursor account.

### Warp Agent

New agent chat:

```text
Use the cursor-agent MCP tool agent_status and report the full result.
```

Expected tools from the package include: `agent_status`, `run_agent`, `list_models`, `session_create`, `session_resume`.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `invalid escape` in Warp logs | Rewrite MCP paths with `/` and restart Warp |
| Tool not available in agent chat | Restart Warp; ensure `cursor-agent` auto-spawned; start a **new** chat |
| `BINARY_NOT_FOUND` / bridge errors | Install Cursor CLI; rebuild with `-ForceBridgeRebuild` |
| Not authenticated | `cursor-agent login` then re-check `status` |
| Workspace rejected | Expand `WORKSPACE_ALLOWLIST` and re-run the script |

Warp log location:

`%LOCALAPPDATA%\warp\Warp\data\logs\warp.log`

MCP process logs:

`%LOCALAPPDATA%\warp\Warp\data\logs\mcp\`

## Security

- `WORKSPACE_ALLOWLIST` limits which paths the MCP will pass through to Cursor Agent.
- Do not commit API keys, PATs, or live `~/.warp/.mcp.json` contents into this repo.
- The community package `@devshah7/cursor-cli-mcp` can run Cursor Agent with write/shell capability — treat it like any autonomous coding agent.
