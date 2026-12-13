#!/bin/bash
set -e

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

if ! command -v tmux &> /dev/null; then
    sudo apt install tmux -y
fi

cp -- "$script_dir/tmux.conf" "$HOME/.tmux.conf"

echo "Tmux installed successfully by configuring ~/.tmux.conf. You can keep it there or modify it as needed."
