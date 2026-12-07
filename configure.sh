#!/bin/bash

SCRIPT_DIR="$( cd -- "$( dirname -- "${BASH_SOURCE[0]}"; )" &> /dev/null && pwd; )"
cd "$SCRIPT_DIR"
./linux/install_essential_packages.sh
./zsh/configuration/configure_essential_plugins.sh
./zsh/configuration/configure_zioxide.sh
./tmux/configure.sh
./vim/configure.sh
./llm-agents/configuration/configure_claude_code.sh
./llm-agents/configuration/configure_codex.sh
./llm-agents/configuration/configure_gemini.sh
./mise/configure.sh

NVIM_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/${NVIM_APPNAME:-nvim}"
if [ -f "$NVIM_CONFIG_DIR/init.lua" ]; then
    ./neovim/configuration/configure_snacks.sh || exit $?
else
    printf 'Skipping Snacks configuration. No init.lua found in %s.\n' "$NVIM_CONFIG_DIR"
fi

echo "All configuration scripts completed successfully."

