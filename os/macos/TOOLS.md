# macOS tools

| Tool | Install |
|------|---------|
| Homebrew | https://brew.sh |
| GitHub CLI | `brew install gh` — also **ensured by setup** via `shared/bin/ensure-gh` |
| uv | `brew install uv` or astral installer |
| oh-my-posh | `brew install jandedobbeleer/oh-my-posh/oh-my-posh` |
| Node | `brew install node` |
| eza | `brew install eza` — aliases `e` / `ea` / `et` in zsh/bash profiles |

## Homebrew update commands (after setup)

```bash
update-packages --help                 # document all options + related commands
update-packages                      # bottles + casks only; list source builds
brew-classify-outdated               # full bottle / cask / source-quick / source-large report
update-packages-brew-source --quick  # compile small/quick formulae only
update-packages-brew-source --large  # compile large/long formulae only
update-packages-brew-source --all    # compile everything deferred
update-packages-brew-source --dry-run --all
update-packages-brew-source nmap gh  # compile only named formulae
```

### See the complete deferred source list

```bash
brew-classify-outdated                 # human-readable full report
brew-classify-outdated --print-source  # names only (quick + large)
brew-classify-outdated --json          # machine-readable
cat ~/.cache/environment-setup/brew-source-required.txt   # from last update-packages
```

### Outdated packages and uninstall

```bash
# List outdated
brew outdated                 # formulae + casks
brew outdated --formula
brew outdated --cask
brew outdated --verbose

# Uninstall specific installed packages
brew uninstall FORMULA
brew uninstall --cask CASK
brew uninstall --force FORMULA          # even if dependents exist (careful)

# Remove packages that are no longer needed after uninstalls/upgrades
brew autoremove
brew cleanup -s

# See what depends on a formula before removing it
brew uses --installed FORMULA
```

There is no single “uninstall all outdated” command. Typical pattern:

```bash
brew outdated --formula
# then either upgrade (preferred) or uninstall packages you no longer want:
brew uninstall pkg1 pkg2
brew autoremove && brew cleanup -s
```

See also: [docs/macos-brew-management.md](../../docs/macos-brew-management.md).
