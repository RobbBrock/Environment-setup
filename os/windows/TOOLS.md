# Windows third-party tools

Not stored in git (too large / upstream-managed). Install on a new PC as needed:

| Tool | Suggested install |
|------|-------------------|
| Git for Windows | Winget `Git.Git` — then set `http.sslBackend=schannel` if Smart App Control is On |
| PowerShell 7 | Winget `Microsoft.PowerShell` |
| uv | `irm https://astral.sh/uv/install.ps1 \| iex` |
| oh-my-posh | Winget `JanDeDobbeleer.OhMyPosh` |
| GitHub CLI | Winget `GitHub.cli` |
| Python 3.x | python.org or Winget |
| Scoop | https://scoop.sh |
| Node.js | Winget / nodesource |
| SimplySerial | `scoop install extras/simplyserial` (used by `zscout-serial`) |
| eza | Winget `eza-community.eza` — aliases `e` / `ea` / `et` in profile |

After install, re-run `windows\setup.ps1` if needed and open a new `pwsh` window.

See also: [docs/application-control-and-tooling.md](../docs/application-control-and-tooling.md).
