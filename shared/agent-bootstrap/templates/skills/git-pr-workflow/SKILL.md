---
name: git-pr-workflow
description: Enforce branch or worktree creation, commits, push, PR, self-review, merge after approval, and cleanup. Use for any code change.
---

# Git PR workflow

1. Do not commit feature work on `main`.
2. `git fetch origin`.
3. Branch: `git checkout -b feature/<slug> origin/main`  
   Or worktree: `git worktree add worktrees/<slug> -b feature/<slug> origin/main`
4. Implement + validate.
5. Commit (no Co-Authored-By agent trailers).
6. Push feature branch; `gh pr create --base main`.
7. Self-review with `gh pr diff`.
8. Billing/human approves and merges when dual-login policy applies.
9. Remove worktree; prune branches; sync `main`.
