#!/bin/bash
set -e

if ! command -v agy >/dev/null 2>&1; then
    printf '%s\n' 'Antigravity CLI not found. Skipping settings update.'
    exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
llm_agents_dir="$script_dir/.."
source_dir="$llm_agents_dir/antigravity"
target_dir="$HOME/.gemini/config"
app_data_dir="$HOME/.gemini/antigravity-cli"

command -v rsync >/dev/null 2>&1 || sudo apt install rsync -y
command -v jq >/dev/null 2>&1 || sudo apt install jq -y
source "$script_dir/copy_shared_skills.sh"

copy_shared_skills "$llm_agents_dir/skills" "$target_dir/skills"
# Overlay Antigravity-only skills after shared skills so deliberate variants take precedence.
if [[ -d "$source_dir/skills" ]]; then
    for agy_skill_dir in "$source_dir/skills"/*/; do
        [[ -d "$agy_skill_dir" ]] || continue
        agy_skill_name=$(basename -- "$agy_skill_dir")
        rsync -a --delete -- "$agy_skill_dir" "$target_dir/skills/$agy_skill_name/"
    done
fi
cp -- "$llm_agents_dir/AGENTS_GLOBAL.md" "$target_dir/AGENTS.md"

if [[ -d "$source_dir/statuslines" ]]; then
    mkdir -p -- "$app_data_dir/statuslines"
    for src in "$source_dir/statuslines"/*.sh; do
        [[ -f "$src" ]] || continue
        install -m 0755 -- "$src" "$app_data_dir/statuslines/$(basename -- "$src")"
    done
fi

settings_source="$source_dir/settings.json"
settings_target=$(realpath -m -- "$app_data_dir/settings.json")
mkdir -p -- "$(dirname -- "$settings_target")"

read_settings() {
    if [[ -e "$settings_target" ]]; then
        cat -- "$settings_target"
    else
        printf '{}\n'
    fi
}

original_settings=$(read_settings)
staged_settings=$(mktemp -- "$settings_target.XXXXXXXX")
trap 'rm -f -- "$staged_settings"' EXIT
jq -es '
    if length == 2 and all(.[]; type == "object") then
        .[0] * .[1]
    else
        error("Expected one JSON object in each Antigravity settings file")
    end
' - "$settings_source" <<< "$original_settings" > "$staged_settings"

current_settings=$(read_settings)
if [[ "$current_settings" != "$original_settings" ]]; then
    printf '%s changed during setup. Rerun to merge the settings.\n' "$settings_target" >&2
    exit 1
fi
if ! cmp -s -- "$settings_target" "$staged_settings"; then
    mv -fT -- "$staged_settings" "$settings_target"
fi

printf '%s\n' 'Updated settings for Antigravity CLI.'
