#!/bin/bash
set -euo pipefail

if [[ "$(uname -sm)" != 'Linux x86_64' ]]; then
    printf 'This installer requires x86_64 Linux.\n' >&2
    exit 1
fi

neovim_release=nvim-linux-x86_64
neovim_dir="/opt/$neovim_release"
bin_dir="$HOME/.local/bin"
font_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/JetBrainsMono"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/${NVIM_APPNAME:-nvim}"
zshrc="${ZDOTDIR:-$HOME}/.zshrc"

sudo apt update
sudo apt install -y \
    ca-certificates git curl wget unzip tar xz-utils jq \
    build-essential ripgrep fd-find xclip fontconfig util-linux

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
mkdir -p -- "$bin_dir"
export PATH="$neovim_dir/bin:$bin_dir:$PATH"

download() {
    curl -fsSL --retry 3 --output "$2" "$1"
}

install_neovim() (
    if [[ -x "$neovim_dir/bin/nvim" ]]; then
        printf 'Using existing Neovim in %s.\n' "$neovim_dir"
        return
    fi
    if [[ -e "$neovim_dir" || -L "$neovim_dir" ]]; then
        printf 'Cannot install Neovim into existing path %s.\n' "$neovim_dir" >&2
        return 1
    fi

    download "https://github.com/neovim/neovim/releases/latest/download/$neovim_release.tar.gz" \
        "$work_dir/neovim.tar.gz"
    tar -xzf "$work_dir/neovim.tar.gz" -C "$work_dir"
    "$work_dir/$neovim_release/bin/nvim" --version >/dev/null

    # Stage on the destination filesystem so the runtime appears in one rename.
    install_stage=$(sudo mktemp -d -- "${neovim_dir%/*}/.neovim-install.XXXXXXXX")
    trap 'sudo rm -rf -- "$install_stage"' EXIT
    sudo cp -R -- "$work_dir/$neovim_release" "$install_stage/"
    sudo mv -nT -- "$install_stage/$neovim_release" "$neovim_dir"
)

install_neovim

if ! command -v fd >/dev/null && [[ ! -e "$bin_dir/fd" && ! -L "$bin_dir/fd" ]]; then
    ln -s -- /usr/bin/fdfind "$bin_dir/fd"
fi

if ! command -v tree-sitter >/dev/null; then
    download 'https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-cli-linux-x64.zip' \
        "$work_dir/tree-sitter.zip"
    unzip -q "$work_dir/tree-sitter.zip" tree-sitter -d "$work_dir"
    install -m 0755 -- "$work_dir/tree-sitter" "$bin_dir/tree-sitter"
fi

if ! command -v lazygit >/dev/null; then
    lazygit_url=$(curl -fsSL --retry 3 'https://api.github.com/repos/jesseduffield/lazygit/releases/latest' |
        jq -er '.assets[] | select(.name | ascii_downcase | endswith("_linux_x86_64.tar.gz")) | .browser_download_url')
    download "$lazygit_url" "$work_dir/lazygit.tar.gz"
    tar -xzf "$work_dir/lazygit.tar.gz" -C "$work_dir" lazygit
    sudo install -m 0755 -- "$work_dir/lazygit" /usr/local/bin/lazygit
fi

if [[ ! -e "$font_dir" && ! -L "$font_dir" ]]; then
    download 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz' \
        "$work_dir/JetBrainsMono.tar.xz"
    mkdir -p -- "$work_dir/fonts" "$(dirname -- "$font_dir")"
    tar -xJf "$work_dir/JetBrainsMono.tar.xz" -C "$work_dir/fonts"
    mv -nT -- "$work_dir/fonts" "$font_dir"
    fc-cache -f -- "$font_dir"
fi

install_lazyvim() (
    if [[ -e "$config_dir" || -L "$config_dir" ]]; then
        printf 'Keeping the existing Neovim config at %s.\n' "$config_dir"
        return
    fi

    config_parent=$(dirname -- "$config_dir")
    mkdir -p -- "$config_parent"
    config_stage=$(mktemp -d -- "$config_parent/.nvim-install.XXXXXXXX")
    trap 'rm -rf -- "$config_stage"' EXIT
    git clone --depth 1 https://github.com/LazyVim/starter "$config_stage"
    rm -rf -- "$config_stage/.git"
    mv -nT -- "$config_stage" "$config_dir"
)

install_lazyvim

guide_path_line='export PATH="/opt/nvim-linux-x86_64/bin:$HOME/.local/bin:$PATH"'
local_path_line='[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || export PATH="$HOME/.local/bin:$PATH"'
neovim_path_line='[[ ":$PATH:" == *":/opt/nvim-linux-x86_64/bin:"* ]] || export PATH="/opt/nvim-linux-x86_64/bin:$PATH"'
mkdir -p -- "$(dirname -- "$zshrc")"
if ! grep -qxF -- "$guide_path_line" "$zshrc" 2>/dev/null; then
    for path_line in "$local_path_line" "$neovim_path_line"; do
        if ! grep -qxF -- "$path_line" "$zshrc" 2>/dev/null; then
            printf '\n%s\n' "$path_line" >> "$zshrc"
        fi
    done
fi

printf 'Neovim setup complete. Open a new Zsh terminal and run nvim.\n'
printf 'For LazyVim, run :LazyHealth after plugins load and choose JetBrainsMono Nerd Font Mono in your terminal.\n'
