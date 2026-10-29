# macOS tools

| Tool | Install |
|------|---------|
| Homebrew | https://brew.sh |
| GitHub CLI | `brew install gh` |
| uv | `brew install uv` or astral installer |
| oh-my-posh | `brew install jandedobbeleer/oh-my-posh/oh-my-posh` |
| Node | `brew install node` |

## Homebrew update commands (after setup)

```bash
update-packages                      # bottles + casks only; list source builds
brew-classify-outdated               # show bottle vs source-quick vs source-large
update-packages-brew-source --quick  # compile small/quick formulae only
update-packages-brew-source --large  # compile large/long formulae only
update-packages-brew-source --all    # compile everything deferred
update-packages-brew-source --dry-run --all
```

Source-build lists are also written to `~/.cache/environment-setup/brew-source-required.txt`.
