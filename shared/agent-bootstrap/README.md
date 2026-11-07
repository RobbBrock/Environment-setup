# Agent repo bootstrap

Templates and the **`init-repo`** command prepare a **new** git repository with:

- `AGENTS.md` — project rules (branch / worktree / PR required)
- `.github/agent-identities.yml` — coding vs billing identity policy
- `.agents/skills/git-pr-workflow/` — reusable PR workflow skill
- `worktrees/` — reserved for parallel agent worktrees
- Optional **Spec Kit** (`specify init`)
- Optional **Awesome Copilot** skills (`gh skill install github/awesome-copilot …`)

## Install the command

Run Environment-setup setup so `init-repo` lands on `~/.local/bin`:

```powershell
.\setup.ps1
# Unix: ./setup.sh
```

## Usage

```powershell
init-repo              # prints usage (where repos are created + options)
init-repo --help       # same (also -Help, -h, -?)

# New private repo under S:\GitHub\RobbBrock\MyApp (when that tree exists)
init-repo MyApp -Owner RobbBrock -Private -SpecKit -AwesomeCopilot

# Current directory (equivalent forms)
init-repo -Here
init-repo .            # only when "." is the first argument after init-repo

# Local only (new repo)
init-repo Scratch -NoRemote

# Existing repo: add missing agent files, no commit/push
init-repo -Here
init-repo . -Commit    # also commit; still no push unless -Remote

# All awesome-copilot skills (large)
init-repo Demo -AwesomeCopilotAll
```

```bash
init-repo --help
init-repo MyApp --Owner RobbBrock --Private --SpecKit --AwesomeCopilot
init-repo .
```

PowerShell-style switches work when invoked via `pwsh -File init-repo.ps1`.  
The bash/`cmd` wrappers forward arguments to the same script.

### Where the local folder is created

| Invocation | Local path |
|------------|------------|
| `init-repo MyApp` | `S:\GitHub\<Owner>\MyApp` if that owner root exists; else `.\MyApp` under cwd |
| `init-repo MyApp -Parent D:\Code` | `D:\Code\MyApp` |
| `init-repo D:\Code\MyApp` | that path |
| `init-repo -Here` or `init-repo .` | current directory (`.` only if it is the **first** arg) |

Default `-Owner` is `RobbBrock` (or `GH_DEFAULT_OWNER`). New remotes are private unless `-Public`.

### New vs existing git repo

| | **New** (init-repo runs `git init`) | **Existing** (`.git` present) |
|--|-------------------------------------|-------------------------------|
| Templates | Write; `-Force` overwrites | Write **missing** only; `-Force` overwrites |
| Dirty tree | n/a | **Refused** unless `-Force` |
| Commit | Yes (if changes) | Only with `-Commit` |
| Remote create/push | Yes unless `-NoRemote` | Only with `-Remote` (never auto-`gh repo create` if origin missing) |
| `-SpecKit` | Allowed | Requires `-Force` |

### Prerequisites

| Feature | Tool |
|---------|------|
| Always | `git` |
| GitHub remote | `gh` authenticated |
| `-SpecKit` | `specify` (`uv tool install specify-cli`) |
| `-AwesomeCopilot` | `gh skill` (GitHub CLI **≥ 2.90**) |

### Identity env (optional)

```text
# ~/.config/environment-setup/github-identities.env
GH_CODING_USER=RobbBrock-Warp
GH_CODING_EMAIL=…@users.noreply.github.com
GH_BILLING_USER=RobbBrock
GH_CODING_TOKEN=…
GH_BILLING_TOKEN=…
GH_DEFAULT_OWNER=RobbBrock
```

## After bootstrap

1. `cd` into the project.
2. In Warp: `/index` or `/init` so the codebase is indexed and `AGENTS.md` is active.
3. Implement features on **branches/worktrees + PRs**, not direct `main` commits (except the initial scaffold push `init-repo` may perform once).

## Relation to Warp `/init`

Warp `/init` indexes the repo and generates/links `AGENTS.md`.  
`init-repo` **pre-seeds** the same contract (and more) so agents have rules **before** any app code exists, and so greenfield repos match Environment-setup / zSCOUT-style policy without relying on a manual slash command.
