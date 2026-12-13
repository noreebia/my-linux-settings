#!/bin/bash
set -e

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

sudo apt update && sudo apt upgrade -y

if ! command -v zsh &> /dev/null; then
    sudo apt install zsh -y
fi

if ! dpkg -s fonts-powerline &> /dev/null; then
    sudo apt-get install fonts-powerline -y
fi

oh_my_zsh_dir="${ZSH:-$HOME/.oh-my-zsh}"
if [ ! -d "$oh_my_zsh_dir" ]; then
    "$script_dir/../configuration/configure_zshrc.sh"
    installer=$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)
    ZSH="$oh_my_zsh_dir" RUNZSH=no sh -c "$installer" sh --keep-zshrc
fi
"$script_dir/../configuration/configure_zshrc.sh" --enable oh-my-zsh

echo "Zsh and Oh My Zsh setup completed successfully."
