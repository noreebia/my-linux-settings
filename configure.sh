#!/bin/bash

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) || exit 1
cd -- "$SCRIPT_DIR" || exit 1
./linux/install_essential_packages.sh
APPLY_TO_ZSHRC=0 ./zsh/configuration/configure_essential_plugins.sh
APPLY_TO_ZSHRC=0 ./zsh/configuration/configure_zioxide.sh
./tmux/configure.sh
./vim/configure.sh
./llm-agents/configuration/configure_claude_code.sh
./llm-agents/configuration/configure_codex.sh
./llm-agents/configuration/configure_antigravity.sh
APPLY_TO_ZSHRC=0 ./mise/configure.sh
plugin_options=$(./zsh/configuration/configure_essential_plugins.sh --zshrc-args)
mapfile -t plugin_args <<<"$plugin_options"
./zsh/configuration/configure_zshrc.sh "${plugin_args[@]}" --enable zoxide --enable mise
./neovim/configuration/configure_snacks.sh
