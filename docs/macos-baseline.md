# macOS baseline
- Shell: zsh primary (`os/macos/profile/zshrc`), bashrc available
- Package hub: Homebrew via `os/macos/bin/update-packages`
- Clone: `git clone https://github.com/RobbBrock/Environment-setup.git && ./setup.sh`
- Per-OS setup: `os/macos/setup.sh`

## update-packages notes (verified 2026-10-29)

| Item | Behavior |
|------|----------|
| Homebrew (`update-packages`) | Bottles + casks only (download). Lists formulae that need local compile; does **not** build them. |
| Homebrew source (`update-packages-brew-source`) | Compiles deferred formulae: `--quick` (default), `--large`, or `--all`. `--dry-run` lists only. |
| Classify | `brew-classify-outdated` — bottles / casks / source-quick / source-large |
| npm | User prefix `~/.npm-global` |
| pip (system) | **Skipped** under PEP 668 / no `VIRTUAL_ENV` → summary `. pip (SKIPPED_SYSTEM)`, **not** FAIL |
| pipx / uv | Shared modules when installed |
| gem | Checks gem-home writability; permission errors during updates become `. gem (SKIPPED_NOT_WRITABLE)`; other update errors remain failures |
| cargo | Prepends `~/.cargo/bin`; installs `cargo-update` when missing; `cargo install-update --all` |
| Rust toolchain | `rustup update` if present; else `brew upgrade rust` when the formula is installed |
| Summary | `OK` / `. SKIP*` / `FAIL` — only real failures set exit status ≠ 0 |

### Prior false failures (resolved)

1. **pip FAIL** — system Python skip was recorded as `SKIPPED_SYSTEM` but the summary treated any non-`OK` as FAIL. Fixed in Unix updaters (`SKIP*` / `MISSING` / `SKIPPED*` are neutral).
2. **gem FAIL** — `Gem::FilePermissionError` on `/usr/local/lib/ruby/gems/4.0.0/plugins/rdoc_plugin.rb`, despite the parent directory being writable. Handled by the writability check and update-command permission-error handling in `shared/update/devtools.sh`. The affected gems were not upgraded; ownership/permissions were not changed.

### Final verification

Bounded live run on 2026-10-29 returned **exit 0**, with pip, cargo, and gem reported as neutral skips. npm and the VS Code, Copilot, and Grok CLIs succeeded. `brew update` ran; `brew upgrade` and cleanup were excluded from this check because previous source builds were lengthy. The normal full updater was restored afterward. This does not establish that all Homebrew packages are up to date.

### SSH note (this lab)

`Robbs-MacBook-Pro-5.local` mDNS is flaky from Windows; use `macbook` host config or `192.168.7.11` with `~/.ssh/id_ed25519`.

Full command reference: [macos-brew-management.md](macos-brew-management.md). On the Mac run `update-packages --help` for the in-CLI guide.
