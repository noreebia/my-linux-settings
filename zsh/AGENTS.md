# zsh Guide

`zsh/configuration/configure_essential_plugins.sh` copies this directory's shell customization into `~/.oh-my-zsh/`.

`zsh/installation/install.sh` installs Zsh and Oh My Zsh. `zsh/configuration/configure_zioxide.sh` installs zoxide and fzf when missing and adds zoxide initialization to the user's `.zshrc`.

`zsh/configuration/configure_zshrc.sh` owns the repository's startup file edits. Installers use `--enable FEATURE` to apply their shell integration and pass each requested Oh My Zsh plugin with `--plugin NAME`. The installers called by `configure.sh` default to `APPLY_TO_ZSHRC=1` when run individually. During full setup, `configure.sh` passes `APPLY_TO_ZSHRC=0` to those installers and applies their startup settings together. Run the configurator with `--dedupe-only` to clean supported duplicate settings without adding startup entries.

## Contents

- `.oh-my-zsh/custom/main.zsh`: general aliases and helper functions.
- `.oh-my-zsh/custom/work_epapyrus.zsh`: work-specific helpers and aliases.
- `.oh-my-zsh/custom/wsl.zsh`: WSL-only helpers. The installer removes it from `~/.oh-my-zsh/custom/` on non-WSL systems.

## Editing Rules

- Write shell code for zsh, not Bash, unless the function deliberately shells out.
- Keep helpers idempotent and guarded. Avoid aliases or functions that delete files without an explicit path and safety check.
- If adding a dependency, update the installation or configuration script that sets up the corresponding tool.
- Keep machine-specific settings and secrets from live `~/.zshrc` out of the repository.

