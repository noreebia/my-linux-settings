#!/bin/bash
set -e

if ! command -v claude >/dev/null 2>&1; then
    echo "Claude Code CLI not found; skipping settings update."
    exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
llm_agents_dir="$script_dir/.."

command -v jq >/dev/null 2>&1 || sudo apt install jq -y
source "$script_dir/copy_shared_skills.sh"

SOURCE_DIR="$llm_agents_dir/claude-code"
SHARED_SKILLS_SOURCE="$llm_agents_dir/skills"
TARGET_DIR="$HOME/.claude"
SETTINGS_SOURCE="$SOURCE_DIR/settings.json"
SETTINGS_TARGET="$TARGET_DIR/settings.json"

# Copy non-settings files (skills, statuslines, etc.)
find "$SOURCE_DIR" -mindepth 1 -not -name "settings.json" -not -name "AGENTS.md" -print0 | while IFS= read -r -d '' src; do
  rel="${src#"$SOURCE_DIR"/}"
  dest="$TARGET_DIR/$rel"
  if [ -d "$src" ]; then
    mkdir -p "$dest"
  else
    mkdir -p "$(dirname "$dest")"
    cp "$src" "$dest"
    # Statusline scripts are exec'd by path, so they must stay executable even if
    # the source lost its +x bit (e.g. committed as mode 100644).
    case "$rel" in
      statuslines/*.sh) chmod +x "$dest" ;;
    esac
  fi
done

# Deploy shared skills with Claude-specific frontmatter intact.
copy_shared_skills "$SHARED_SKILLS_SOURCE" "$TARGET_DIR/skills"

# Deep-merge settings.json: source keys overwrite existing, but existing-only keys are preserved
if [ -f "$SETTINGS_TARGET" ]; then
  jq -s '.[0] * .[1]' "$SETTINGS_TARGET" "$SETTINGS_SOURCE" > "$SETTINGS_TARGET.tmp"
  mv "$SETTINGS_TARGET.tmp" "$SETTINGS_TARGET"
else
  cp "$SETTINGS_SOURCE" "$SETTINGS_TARGET"
fi

# Deploy global instructions under Claude Code's native AGENTS.md convention.
rm -f -- "$TARGET_DIR/CLAUDE.md"
cp "$llm_agents_dir/AGENTS_GLOBAL.md" "$TARGET_DIR/AGENTS.md"

echo "Claude Code settings updated successfully."
