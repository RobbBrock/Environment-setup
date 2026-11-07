---
name: init-repo
description: Scaffold a new git repository with AGENTS.md, agent identities, git-pr-workflow skill, optional Spec Kit (specify), and optional Awesome Copilot skills before application code. Use when creating a new project or preparing an empty repo for agents.
---

# init-repo

## When to use

- User wants a **new** repository prepped for Warp/Copilot/agents
- Empty or greenfield folder needs AGENTS.md + PR workflow before code

## Instructions

1. Prefer the installed command from Environment-setup:

   ```powershell
   init-repo <NameOrPath> [options]
   ```

   Options (see `init-repo -?`):

   - `--Owner <login-or-org>` — GitHub owner (default `RobbBrock`)
   - `--Private` / `--Public`
   - `--SpecKit` — run `specify init --here` (installs Spec Kit layout)
   - `--AwesomeCopilot` — install skills from `github/awesome-copilot` (default curated set; `--AwesomeCopilotAll` for all)
   - `--NoRemote` — local git only
   - `--Here` — initialize current directory
   - `--Force` — overwrite template files if present

2. If `init-repo` is not on PATH, run:

   ```powershell
   & "$env:ENV_SETUP_ROOT\shared\bin\init-repo.ps1" ...
   # or
   pwsh -File S:\GitHub\RobbBrock\Environment-setup\shared\bin\init-repo.ps1 ...
   ```

3. After scaffolding, tell the user to open the folder in Warp (`/index` or `/init` if they want Warp’s indexer to refresh) and open a **new** agent session so `AGENTS.md` loads.

4. Do **not** start feature implementation on `main` after bootstrap; first app change should still use the PR workflow.
