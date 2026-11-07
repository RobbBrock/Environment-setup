# Environment-setup — Agent Rules

Personal developer environment for **RobbBrock** (shell profiles, `update-packages`, host baselines).  
Not part of zSCOUT or product orgs.

## Working directory

Canonical clone (this PC):

```text
S:\GitHub\RobbBrock\Environment-setup
```

- Prefer **PowerShell 7** at the repo root on Windows.
- WSL/Ubuntu/macOS/Pi: use the matching `os/*/setup.sh` after pull; do not invent a second clone under WSL unless required for Linux-only tooling.
- Never clone a fresh copy when this path already exists.

## Git / PR workflow (required)

**Do not commit or push directly to `main`.** All code changes ship through a branch (or worktree) and a pull request.

When making changes (issue-driven or ad-hoc):

1. **Sync** — `git fetch origin` and start from current `origin/main`.
2. **Branch or worktree**
   - Feature branch: `git checkout -b feature/<short-name> origin/main`
   - Parallel agents: create a worktree under `worktrees/` (gitignored contents):
     ```powershell
     git worktree add worktrees/<short-name> -b feature/<short-name> origin/main
     ```
   - Work **only** inside that branch/worktree — do not dirty the main checkout while another agent owns a change.
3. **Implement** and validate (bash `-n` for shell scripts, LF endings for Unix scripts, smoke-run affected tools when safe).
4. **Commit** — conventional message; no `Co-Authored-By` trailers.
5. **Push** the feature branch (not `main`).
6. **Open a PR** to `main` with `gh pr create`.
7. **Self-review** — `gh pr diff` and fix issues on the branch.
8. **Notify** the requester with the PR URL.
9. **Merge** only after approval (billing/human identity when dual-login is configured) — prefer squash + delete branch.
10. **Cleanup** — remove worktrees: `git worktree remove worktrees/<short-name>`; prune stale branches.

### Forbidden

- `git push origin main` for feature work
- Committing generated secrets or real tokens
- Adding `Co-Authored-By: Oz` / similar agent trailers

## Identities

See [`.github/agent-identities.yml`](.github/agent-identities.yml).

| Role | Login (default) | Use |
|------|-----------------|-----|
| Coding | `RobbBrock-Warp` (or `GH_CODING_USER`) | commit, push feature branches, open PRs |
| Billing | `RobbBrock` (or `GH_BILLING_USER`) | approve/merge, Copilot cloud agent, sandboxes |

Load tokens from `~/.config/environment-setup/github-identities.env` (never commit). Prefer noreply emails for bots (`users.noreply.github.com`) to avoid GH007 private-email push rejects.

## Unix shell scripts

- Must stay **LF** (see `.gitattributes`).
- CRLF breaks bash under WSL (`$do\r` errors in `shared/update/load-all.sh`).

## Bootstrap new repositories

Use the **`init-repo`** command (installed to `~/.local/bin` by setup) to scaffold agent rules, optional Spec Kit, and optional Awesome Copilot skills **before** application code:

```powershell
init-repo MyApp --owner RobbBrock --private --speckit --awesome-copilot
```

Skill: [`.agents/skills/init-repo/SKILL.md`](.agents/skills/init-repo/SKILL.md).  
Templates: [`shared/agent-bootstrap/`](shared/agent-bootstrap/).

## Skills in this repo

| Skill | Purpose |
|-------|---------|
| `git-pr-workflow` | Branch/worktree/PR checklist |
| `init-repo` | Scaffold a new repo with the same agent prep |

## Warp `/init`

This `AGENTS.md` is the project rules file Warp `/init` would generate/link. Keep it in sync when workflow policy changes. After clone, ensure the folder is indexed (Warp Settings → Code → Indexing, or `/index`).

## Warp + Cursor Agent MCP (Windows)

To expose Cursor Agent CLI tools to Warp Agent, run `os/windows/bin/Install-WarpCursorAgentMcp.ps1` and see `docs/tooling/warp-cursor-agent-mcp.md`. Do not commit live `~/.warp/.mcp.json` or secrets.
