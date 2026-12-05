#!/bin/bash

SCRIPT_DIR="$( cd -- "$( dirname -- "${BASH_SOURCE[0]}"; )" &> /dev/null && pwd; )"
cd "$SCRIPT_DIR"
./packages/install.sh
./zsh/installation/2_configure_essential_plugins.sh
./zsh/installation/3_configure_zioxide.sh
./tmux/install.sh
./llm-agents/installation/update_claude_code_settings.sh
./llm-agents/installation/update_codex_settings.sh
./llm-agents/installation/update_gemini_settings.sh
./mise/install.sh

echo "All configuration scripts completed successfully."

