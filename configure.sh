#!/bin/bash

SCRIPT_DIR="$( cd -- "$( dirname -- "${BASH_SOURCE[0]}"; )" &> /dev/null && pwd; )"
cd "$SCRIPT_DIR"
./linux/install_essential_packages.sh
APPLY_TO_ZSHRC=0 ./zsh/configuration/configure_essential_plugins.sh || exit $?
APPLY_TO_ZSHRC=0 ./zsh/configuration/configure_zioxide.sh || exit $?
./tmux/configure.sh
./vim/configure.sh
./llm-agents/configuration/configure_claude_code.sh
./llm-agents/configuration/configure_codex.sh
./llm-agents/configuration/configure_gemini.sh
APPLY_TO_ZSHRC=0 ./mise/configure.sh || exit $?
plugin_options=$(./zsh/configuration/configure_essential_plugins.sh --zshrc-args) || exit $?
mapfile -t plugin_args <<< "$plugin_options"
./zsh/configuration/configure_zshrc.sh "${plugin_args[@]}" --enable zoxide --enable mise || exit $?

NVIM_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/${NVIM_APPNAME:-nvim}"
if [ -f "$NVIM_CONFIG_DIR/init.lua" ]; then
    ./neovim/configuration/configure_snacks.sh || exit $?
else
    printf 'Skipping Snacks configuration. No init.lua found in %s.\n' "$NVIM_CONFIG_DIR"
fi

echo "All configuration scripts completed successfully."

