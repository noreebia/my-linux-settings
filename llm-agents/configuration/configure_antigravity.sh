#!/bin/bash
set -e

if ! command -v agy >/dev/null 2>&1; then
    printf '%s\n' 'Antigravity CLI not found. Skipping settings update.'
    exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
llm_agents_dir="$script_dir/.."
target_dir="$HOME/.gemini/config"

command -v rsync >/dev/null 2>&1 || sudo apt install rsync -y
source "$script_dir/copy_shared_skills.sh"

copy_shared_skills "$llm_agents_dir/skills" "$target_dir/skills"
cp -- "$llm_agents_dir/AGENTS_GLOBAL.md" "$target_dir/AGENTS.md"

printf '%s\n' 'Updated settings for Antigravity CLI.'
