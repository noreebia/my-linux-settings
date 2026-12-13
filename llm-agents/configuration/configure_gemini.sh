#!/bin/bash
set -e

if ! command -v gemini >/dev/null 2>&1; then
    echo "Gemini CLI not found; skipping settings update."
    exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
llm_agents_dir="$script_dir/.."

command -v rsync >/dev/null 2>&1 || sudo apt install rsync -y
source "$script_dir/copy_shared_skills.sh"

TARGET_DIR="$HOME/.gemini"
copy_shared_skills "$llm_agents_dir/skills" "$TARGET_DIR/skills"
cp "$llm_agents_dir/AGENTS_GLOBAL.md" "$TARGET_DIR/GEMINI.md"

echo "Gemini settings updated successfully."
