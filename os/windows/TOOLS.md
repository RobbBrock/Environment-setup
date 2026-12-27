# Windows third-party tools

Not stored in git (too large / upstream-managed). Install on a new PC as needed:

| Tool | Suggested install |
|------|-------------------|
| Git for Windows | Winget `Git.Git` — then set `http.sslBackend=schannel` if Smart App Control is On |
| PowerShell 7 | Winget `Microsoft.PowerShell` |
| uv | `irm https://astral.sh/uv/install.ps1 \| iex` |
| oh-my-posh | Winget `JanDeDobbeleer.OhMyPosh` — **also ensured by setup** via `Ensure-OhMyPosh.ps1` (stable `~/.local/bin` binary + clears stale init cache) |
| GitHub CLI (`gh`) | Winget `GitHub.cli` — **also ensured by setup** via `Ensure-GitHubCli.ps1` (install + user PATH) |
| Python 3.x | python.org or Winget |
| Scoop | https://scoop.sh |
| Node.js | Winget / nodesource |
| SimplySerial | `scoop install extras/simplyserial` (used by `zscout-serial`) |
| eza | Winget `eza-community.eza` — aliases `e` / `ea` / `et` in profile |

After install, re-run `windows\setup.ps1` if needed and open a new `pwsh` window.

### Repair Oh My Posh prompt only

If the prompt dies with a missing `~/.local/bin/oh-my-posh.exe` or `Set-PoshContext` not found:

```powershell
pwsh -File .\os\windows\bin\Ensure-OhMyPosh.ps1 -Soft
# or after setup:
Ensure-OhMyPosh.ps1 -Soft
```

Then open a **new** terminal tab (do not re-source `$PROFILE` inside Warp).

### Repair GitHub CLI only

```powershell
# From repo or after setup (script is copied to ~/.local/bin)
pwsh -File .\os\windows\bin\Ensure-GitHubCli.ps1 -Soft
# or
Ensure-GitHubCli.ps1 -Soft
```

See also: [docs/application-control-and-tooling.md](../docs/application-control-and-tooling.md).

## Windows OpenSSH (Mac clients) + Scoop under elevated SSH

WSL often owns port **22**. Use Windows OpenSSH on **2022**, DefaultShell **pwsh**, and admin authorized keys. Full write-up: [docs/windows-openssh-from-mac.md](../docs/windows-openssh-from-mac.md).

```powershell
# Elevated once
pwsh -File .\os\windows\bin\Install-OpenSshServer.ps1 -Port 2022

# After scoop install/update (or when lsdl fails only over SSH)
pwsh -File .\os\windows\bin\Repair-ScoopShimsForElevated.ps1
```

Admin SSH sessions are always elevated (OpenSSH by design). Scoop `current` junctions break under High integrity unless shims point at versioned app paths.

## Warp + Cursor Agent MCP (optional)

Bridge Warp Agent to the Cursor Agent CLI via a local MCP server (`cursor-agent`).

- Doc: [`docs/tooling/warp-cursor-agent-mcp.md`](../../docs/tooling/warp-cursor-agent-mcp.md)
- Install script: `os/windows/bin/Install-WarpCursorAgentMcp.ps1`

```powershell
pwsh -File .\os\windows\bin\Install-WarpCursorAgentMcp.ps1
```

Requires Node.js, Cursor CLI (`cursor-agent login`), and a Warp restart after install. Use forward-slash paths in MCP JSON on Windows.

After setup installs scripts into `~\.local\bin`, you can also run `Install-WarpCursorAgentMcp.ps1` from PATH if that directory is on PATH.

## Update-GitHub-Repos (local clone sync)

Keeps every `S:\GitHub\<account>\<repo>` working tree current with its GitHub remote:

- Resolves the **default branch** (`origin/HEAD`, else `main`/`master`/…)
- `git fetch --all --prune` then `git pull --ff-only` when already on that branch and clean
- `git submodule sync` + `update --init --recursive` after a successful pull

```powershell
# After setup.ps1 (or copy from os/windows/bin)
Update-GitHub-Repos --help
Update-GitHub-Repos
Update-GitHub-Repos -Account RobbBrock -Repo Environment-setup
Update-GitHub-Repos -RegisterScheduledTask -DailyAt 06:30
```

Sources: `os/windows/bin/Update-GitHub-Repos.ps1` + `.cmd` launcher → installed to `~\.local\bin`.

Daily runs: prefer **Task Scheduler** via `-RegisterScheduledTask` (current user, interactive logon). Ensure Git Credential Manager / `gh auth` / SSH agent can fetch without a prompt. Logs default to `%USERPROFILE%\.local\log\Update-GitHub-Repos.log`.

See also [docs/windows-baseline.md](../../docs/windows-baseline.md#update-github-repos).
