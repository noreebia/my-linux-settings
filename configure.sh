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

echo "All configuration scripts completed successfully."

