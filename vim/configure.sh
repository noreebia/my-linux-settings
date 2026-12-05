#!/bin/bash
set -euo pipefail

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
target="${HOME:?HOME must be set}/.vimrc"
staged_vimrc=$(mktemp -- "$target.XXXXXXXX")
trap 'rm -f -- "$staged_vimrc"' EXIT

cp -- "$script_dir/.vimrc" "$staged_vimrc"
mv -fT -- "$staged_vimrc" "$target"

printf 'Vim configuration applied to %s.\n' "$target"
