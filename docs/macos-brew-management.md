# macOS Homebrew management

Commands installed by `os/macos/setup.sh` into `~/.local/bin`.

## Everyday update (no local compile)

```bash
update-packages
update-packages --help
```

Behavior:

1. `brew update`
2. Classify outdated packages
3. Upgrade **bottles** only (downloadable prebuilds)
4. Upgrade **casks** (app binaries)
5. **List** formulae that need local compile (does not build them)
6. Also refreshes npm / optional CLIs when present

On many Intel Macs, Homebrew is Tier 3 and core formulae often lack bottles — expect a long deferred source list.

## Classify bottles / casks / source builds

```bash
brew-classify-outdated                 # full human report
brew-classify-outdated --print-bottles
brew-classify-outdated --print-casks
brew-classify-outdated --print-source   # all deferred compiles
brew-classify-outdated --print-source-quick
brew-classify-outdated --print-source-large
brew-classify-outdated --json
```

Last `update-packages` snapshot:

```bash
cat ~/.cache/environment-setup/brew-source-required.txt
```

## Compile deferred (source) packages

```bash
update-packages-brew-source --help

# Categories
update-packages-brew-source --quick          # small/quick only (default)
update-packages-brew-source --large          # large/long only (llvm, python, node, ...)
update-packages-brew-source --all            # quick + large
update-packages-brew-source --dry-run --all  # list only

# Specific formulae
update-packages-brew-source nmap gh
update-packages-brew-source --dry-run node python@3.14
```

## Outdated list and uninstall

```bash
brew outdated
brew outdated --formula
brew outdated --cask
brew outdated --verbose

brew uninstall FORMULA
brew uninstall --cask CASK
brew uninstall --force FORMULA    # careful: ignores dependents
brew uses --installed FORMULA     # check dependents first

brew autoremove
brew cleanup -s
```

There is no “uninstall all outdated” command. Review `brew outdated`, uninstall only packages you no longer want, then `brew autoremove && brew cleanup -s`.

## Recommended workflow

```bash
update-packages                      # safe downloads
brew-classify-outdated               # review deferred compiles
update-packages-brew-source --quick  # optional small builds
# later, if needed:
update-packages-brew-source --large  # long builds (can take hours)
```
