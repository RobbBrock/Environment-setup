---
name: git-pr-workflow
description: Enforce branch or worktree creation, commits, push, PR, self-review, merge after approval, and cleanup. Use for any code change in this repo or repos bootstrapped with init-repo.
---

# Git PR workflow

## When to use

Any implementation, fix, docs, or config change that should land on `main`.

## Instructions

1. Confirm you are **not** about to commit on `main` for feature work. If `git branch --show-current` is `main`/`master`, create a branch or worktree first.
2. `git fetch origin`.
3. Create branch from `origin/main`:
   - Simple: `git checkout -b feature/<slug> origin/main`
   - Parallel agents: `git worktree add worktrees/<slug> -b feature/<slug> origin/main` then `cd` into that worktree.
4. Implement and validate.
5. Commit with a conventional message. **Do not** add Co-Authored-By agent trailers.
6. `git push -u origin HEAD` (feature branch only).
7. `gh pr create --base main` with a clear title/body.
8. Self-review with `gh pr diff`.
9. Hand the PR URL to the human/billing identity for approve+merge when dual-login policy applies.
10. After merge: delete local branch/worktree; `git fetch --prune`; checkout `main` and pull.

## Hard rules

- Never `git push origin main` for normal work.
- Never skip the PR for multi-file or behavioral changes.
- Respect `.github/agent-identities.yml` when present.
