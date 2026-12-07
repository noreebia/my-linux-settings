#!/bin/bash
set -euo pipefail

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source_file="$script_dir/snacks.lua"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/${NVIM_APPNAME:-nvim}"
plugin_dir="$config_dir/lua/plugins"
target="$plugin_dir/snacks.lua"

if [[ ! -f "$config_dir/init.lua" ]]; then
    printf 'No Neovim init.lua found in %s. Set up LazyVim before configuring Snacks.\n' "$config_dir" >&2
    exit 1
fi

if [[ ! -e "$target" && ! -L "$target" ]]; then
    mkdir -p -- "$plugin_dir"
    staged_file=$(mktemp -- "$target.XXXXXXXX")
    trap 'rm -f -- "$staged_file"' EXIT
    install -m 0644 -- "$source_file" "$staged_file"
    mv -nT -- "$staged_file" "$target"
fi

if [[ ! -f "$target" ]] || ! cmp -s -- "$source_file" "$target"; then
    printf 'Preserved existing %s. Merge the options from %s.\n' "$target" "$source_file" >&2
    exit 1
fi

printf 'Snacks configuration applied to %s.\n' "$target"
