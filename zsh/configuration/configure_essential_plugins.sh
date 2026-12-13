#!/bin/bash
set -e

# Each entry pairs the Oh My Zsh plugin name with its GitHub repository.
plugin_repositories=(
    zsh-autosuggestions=zsh-users/zsh-autosuggestions
    zsh-syntax-highlighting=zsh-users/zsh-syntax-highlighting
    you-should-use=MichaelAquilina/zsh-you-should-use
)
zshrc_args=(--enable oh-my-zsh)
for plugin in "${plugin_repositories[@]}"; do
    zshrc_args+=(--plugin "${plugin%%=*}")
done

if [[ "${1:-}" == --zshrc-args ]]; then
    printf '%s\n' "${zshrc_args[@]}"
    exit 0
fi

if ! command -v zsh >/dev/null 2>&1; then
    echo "Zsh not found; skipping configuration."
    exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ZSH_CUSTOM_DIR="${ZSH_CUSTOM:-${ZSH:-$HOME/.oh-my-zsh}/custom}"
ZSH_PLUGIN_DIR="$ZSH_CUSTOM_DIR/plugins"
mkdir -p -- "$ZSH_PLUGIN_DIR"

for plugin in "${plugin_repositories[@]}"; do
    plugin_dir="$ZSH_PLUGIN_DIR/${plugin%%=*}"
    if [[ ! -d "$plugin_dir" ]]; then
        git clone "https://github.com/${plugin#*=}" "$plugin_dir"
    fi
done

cp -r -- "$script_dir/../.oh-my-zsh/custom/." "$ZSH_CUSTOM_DIR/"

# wsl.zsh holds WSL-only helpers (explorer.exe, wslpath); drop it on non-WSL systems.
if ! grep -qiE "microsoft|wsl" /proc/version 2>/dev/null; then
    rm -f -- "$ZSH_CUSTOM_DIR/wsl.zsh"
fi

if [[ "${APPLY_TO_ZSHRC:-1}" == 1 ]]; then
    "$script_dir/configure_zshrc.sh" "${zshrc_args[@]}"
fi

echo "Oh My Zsh customization installed successfully."
