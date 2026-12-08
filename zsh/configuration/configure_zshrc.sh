#!/bin/bash
# This script matches and emits literal Zsh startup expressions.
# shellcheck disable=SC2016
set -euo pipefail

usage() {
    printf '%s\n' 'Usage: configure_zshrc.sh [--enable FEATURE ...] [--plugin NAME ...]' \
        '       configure_zshrc.sh --dedupe-only' \
        'Features: oh-my-zsh, zoxide, mise, neovim'
}

declare -A enabled=()
requested_plugins=()
dedupe_only=false
while (( $# )); do
    case "$1" in
        --enable)
            case "${2:-}" in
                oh-my-zsh|zoxide|mise|neovim)
                    enabled[$2]=1
                    shift
                    ;;
                *) usage >&2; exit 2 ;;
            esac
            ;;
        --plugin)
            if [[ ! "${2:-}" =~ ^[[:alnum:]_][[:alnum:]_.-]*$ ]]; then
                usage >&2
                exit 2
            fi
            enabled[oh-my-zsh]=1
            requested_plugins+=("$2")
            shift
            ;;
        --dedupe-only) dedupe_only=true ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if "$dedupe_only" && (( ${#enabled[@]} )); then
    usage >&2
    exit 2
fi

if ! command -v zsh >/dev/null 2>&1; then
    printf 'Zsh not found; skipping startup configuration.\n'
    exit 0
fi

zshrc=$(realpath -m -- "${ZDOTDIR:-$HOME}/.zshrc")
if "$dedupe_only" && [[ ! -e "$zshrc" ]]; then
    exit 0
fi
original=
existed=false
if [[ -e "$zshrc" ]]; then
    if [[ ! -f "$zshrc" || ! -r "$zshrc" ]]; then
        printf 'Expected a readable file at %s.\n' "$zshrc" >&2
        exit 1
    fi
    if IFS= read -r -d '' original < "$zshrc"; then
        printf 'Expected a text file at %s.\n' "$zshrc" >&2
        exit 1
    fi
    existed=true
    printf '%s' "$original" | zsh -fn
fi

is_top_level() {
    local prefix="$1"
    # A complete prefix rejects an extra closing brace. An open here-doc
    # can absorb that brace, even when Zsh accepts end-of-file in its body.
    [[ "$prefix" != *$'\\\n' ]] &&
        is_complete_prefix "$prefix" &&
        ! printf '%s}\n' "$prefix" | zsh -fn >/dev/null 2>&1
}

is_complete_prefix() {
    printf '%s' "$1" | zsh -fn >/dev/null 2>&1
}

unique_path='typeset -gU path PATH'
# The paths expand when Zsh reads the configured line.
local_bin='path=("$HOME/.local/bin" "${path[@]}")'
terminal_flow='if [[ -t 0 ]]; then stty -ixon; fi'
omz_source='if [[ -r "$ZSH/oh-my-zsh.sh" ]]; then source "$ZSH/oh-my-zsh.sh"; fi'
omz_source_pattern='^(\[\[.*\]\] && )?(source|\.) .*/oh-my-zsh\.sh"?$'
mise_init='eval "$(mise activate zsh)"'
zoxide_init='eval "$(zoxide init zsh)"'
activation_dir='((~|\$HOME|\$\{HOME\})/\.local/bin/|/[-[:alnum:]_.+/]+/)?'
mise_pattern='^eval "\$\("?'"$activation_dir"'mise"? activate zsh\)"$'
zoxide_pattern='^eval "\$\("?'"$activation_dir"'zoxide"? init zsh\)"$'
neovim_bin=/opt/nvim-linux-x86_64/bin
neovim_path='if [[ -x /opt/nvim-linux-x86_64/bin/nvim ]]; then path=(/opt/nvim-linux-x86_64/bin "${path[@]}"); fi'
legacy_combined_path='export PATH="/opt/nvim-linux-x86_64/bin:$HOME/.local/bin:$PATH"'
unique_pattern='^typeset (-(U|gU|Ug)|-g -U|-U -g) (path PATH|PATH path)$'

# Accept simple literal paths and common HOME expansions. Other expansions
# can execute code or depend on mutable variables, so retain those statements.
directory_pattern='(/[-[:alnum:]_.+/]+|\$(HOME|\{HOME\})/[-[:alnum:]_.+/]+)'
path_reference='(\$PATH|\$\{PATH\})'
guard_pattern='^\[\[ ":\$PATH:" == \*":'"$directory_pattern"':"\* \]\] \|\| (.*)$'
array_prepend_pattern='^path=\("?'"$directory_pattern"'"? "\$\{path\[@\]\}"\)$'
array_append_pattern='^path\+=\("?'"$directory_pattern"'"?\)$'
scalar_prepend_pattern='^'"$directory_pattern"':'"$path_reference"'$'
scalar_append_pattern='^'"$path_reference"':'"$directory_pattern"'$'

expand_home_path() {
    case "$1" in
        '$HOME/'*) printf '%s/%s' "$HOME" "${1#'$HOME/'}" ;;
        '${HOME}/'*) printf '%s/%s' "$HOME" "${1#'${HOME}/'}" ;;
        *) printf '%s' "$1" ;;
    esac
}

read_path_change() {
    local statement="$1" guard_directory='' value
    path_operation=prepend
    exports_path=false
    if [[ "$statement" =~ $guard_pattern ]]; then
        guard_directory=$(expand_home_path "${BASH_REMATCH[1]}")
        statement="${BASH_REMATCH[3]}"
    fi
    if [[ "$statement" =~ $array_prepend_pattern ]]; then
        path_directory="${BASH_REMATCH[1]}"
    elif [[ "$statement" =~ $array_append_pattern ]]; then
        path_directory="${BASH_REMATCH[1]}"
        path_operation=append
    elif [[ "$statement" =~ ^(export\ )?PATH=(.*)$ ]]; then
        if [[ -n "${BASH_REMATCH[1]}" ]]; then exports_path=true; fi
        value="${BASH_REMATCH[2]}"
        if [[ "$value" == \"*\" ]]; then value="${value:1:-1}"; fi
        if [[ "$value" =~ $scalar_prepend_pattern ]]; then
            path_directory="${BASH_REMATCH[1]}"
        elif [[ "$value" =~ $scalar_append_pattern ]]; then
            path_directory="${BASH_REMATCH[2]}"
            path_operation=append
        else
            return 1
        fi
    else
        return 1
    fi
    path_directory=$(expand_home_path "$path_directory")
    if [[ -n "$guard_directory" ]]; then
        [[ "$path_operation" == prepend && "$guard_directory" == "$path_directory" ]] || return 1
        path_operation=guard
    fi
}

have_unique=false
unique_seen=false
have_local_bin=false
have_stty=false
have_omz=false
have_mise=false
have_zoxide=false
have_neovim=false
have_plugins=false
omz_offset=-1
mise_offset=-1
declare -A known_paths=() known_plugins=()
first_path=
path_is_exported=false
prefix=
body=

while IFS= read -r line || [[ -n "$line" ]]; do
    setting=${line%%[[:blank:]]#*}
    comment=${line#"$setting"}
    read -r -a words <<< "$setting"
    setting="${words[*]}"
    kind=
    if [[ "$setting" =~ $unique_pattern ]]; then
        kind=unique
    elif [[ "$setting" == 'stty -ixon' || "$setting" == '[[ -t 0 ]] && stty -ixon' || "$setting" == "$terminal_flow" ]]; then
        kind=terminal
    elif [[ "$setting" == "$neovim_path" || "$setting" == "$legacy_combined_path" ]]; then
        kind=neovim
    elif [[ "$setting" == "$omz_source" || "$setting" =~ $omz_source_pattern ]]; then
        kind=omz
    elif [[ "$setting" == plugins=\(* || "$setting" == plugins+=\(* ]]; then
        kind=plugins
    elif [[ "$setting" =~ $mise_pattern ]]; then
        kind=mise
    elif [[ "$setting" =~ $zoxide_pattern ]]; then
        kind=zoxide
    elif read_path_change "$setting"; then
        kind=path
    fi

    raw_line="$line"
    duplicate=false
    # A command we do not understand can replace or reorder PATH.
    if [[ -n "$setting" && "$setting" != \#* && "$kind" != path ]]; then
        known_paths=()
        first_path=
        path_is_exported=false
    fi
    # An explicit change to these settings can make a later repetition needed.
    if [[ "$kind" != unique && ( "$setting" == typeset\ * || "$setting" == unset\ * ) ]]; then
        unique_seen=false
    fi
    if [[ "$kind" != terminal && "$setting" == stty\ * ]]; then have_stty=false; fi
    if [[ -n "$kind" ]] && is_top_level "$prefix"; then
        case "$kind" in
            path)
                if [[ "$path_directory" == "$HOME/.local/bin" ]]; then have_local_bin=true; fi
                if [[ "$path_directory" == "$neovim_bin" ]]; then have_neovim=true; fi
                if [[ "$path_operation" == guard ]]; then
                    if [[ -n "${known_paths[$path_directory]:-}" ]]; then
                        duplicate=true
                    else
                        first_path=
                    fi
                else
                    if ! "$exports_path" || "$path_is_exported"; then
                        if [[ "$path_operation" == prepend && "$first_path" == "$path_directory" ]] ||
                            [[ "$path_operation" == append && -n "${known_paths[$path_directory]:-}" ]]; then
                            duplicate=true
                        fi
                    fi
                    if [[ "$path_operation" == prepend ]]; then first_path="$path_directory"; fi
                    if "$exports_path"; then path_is_exported=true; fi
                fi
                known_paths[$path_directory]=1
                ;;
            unique)
                duplicate="$unique_seen"
                unique_seen=true
                have_unique=true
                ;;
            terminal)
                duplicate="$have_stty"
                line="$terminal_flow$comment"
                have_stty=true
                ;;
            omz)
                if (( omz_offset < 0 )); then omz_offset=${#body}; fi
                have_omz=true
                ;;
            plugins)
                if ! "$have_omz"; then
                    have_plugins=true
                    if [[ "$setting" == plugins=\(* ]]; then known_plugins=(); fi
                    if [[ "$setting" =~ ^plugins(\+)?=\(([[:alnum:]_.\ -]*)\)$ ]]; then
                        read -r -a plugins <<< "${BASH_REMATCH[2]}"
                        for plugin in "${plugins[@]}"; do known_plugins[$plugin]=1; done
                    fi
                fi
                ;;
            mise) have_mise=true ;;
            zoxide) have_zoxide=true ;;
            neovim)
                have_neovim=true
                if [[ "$setting" == "$legacy_combined_path" ]]; then have_local_bin=true; fi
                ;;
        esac
        if (( mise_offset < 0 )) &&
            { [[ "$kind" == zoxide || "$kind" == neovim ]] ||
              [[ "$kind" == path && "$path_directory" == "$neovim_bin" ]]; }; then
            mise_offset=${#body}
        fi
    elif [[ "$kind" == path ]]; then
        known_paths=()
        first_path=
        path_is_exported=false
    elif [[ "$kind" == omz || "$kind" == mise || "$kind" == zoxide ]] && ! is_complete_prefix "$prefix"; then
        # An initializer in a compound command may already manage this tool.
        case "$kind" in
            omz) have_omz=true ;;
            mise) have_mise=true ;;
            zoxide) have_zoxide=true ;;
        esac
    fi
    prefix+="$raw_line"$'\n'
    if "$duplicate"; then
        if [[ -n "$comment" ]]; then body+="$comment"$'\n'; fi
    else
        body+="$line"$'\n'
    fi
done < <(printf '%s' "$original")

added_omz=false
if [[ -n "${enabled[oh-my-zsh]:-}" ]]; then
    missing_plugins=()
    for plugin in "${requested_plugins[@]}"; do
        if [[ -z "${known_plugins[$plugin]:-}" ]]; then
            missing_plugins+=("$plugin")
            known_plugins[$plugin]=1
        fi
    done
    plugin_settings=
    if (( ${#missing_plugins[@]} )); then
        printf -v plugin_settings 'typeset -gaU plugins\nplugins+=(%s)\n' "${missing_plugins[*]}"
    fi
    if ! "$have_omz"; then
        added_omz=true
        if [[ -n "${ZSH:-}" && "$ZSH" != "$HOME/.oh-my-zsh" ]]; then
            printf -v omz_home 'export ZSH=%q' "$ZSH"
        else
            omz_home='export ZSH="${ZSH:-$HOME/.oh-my-zsh}"'
        fi
        body+="$omz_home"$'\n''ZSH_THEME="${ZSH_THEME-robbyrussell}"'$'\n'
        if ! "$have_plugins"; then body+='plugins=(git)'$'\n'; fi
        body+="$plugin_settings$omz_source"$'\n'
    elif [[ -n "$plugin_settings" ]]; then
        if (( omz_offset < 0 )); then
            printf 'Cannot place plugin settings before a conditional Oh My Zsh loader in %s.\n' "$zshrc" >&2
            exit 1
        fi
        body="${body:0:omz_offset}$plugin_settings${body:omz_offset}"
        if (( mise_offset >= omz_offset )); then
            mise_offset=$((mise_offset + ${#plugin_settings}))
        fi
    fi
fi
if [[ -n "${enabled[mise]:-}" ]] && ! "$have_mise"; then
    if (( mise_offset >= 0 )) && ! "$added_omz"; then
        body="${body:0:mise_offset}$mise_init"$'\n'"${body:mise_offset}"
    else
        body+="$mise_init"$'\n'
    fi
fi
if [[ -n "${enabled[zoxide]:-}" ]] && ! "$have_zoxide"; then body+="$zoxide_init"$'\n'; fi
if [[ -n "${enabled[neovim]:-}" ]] && ! "$have_neovim"; then body+="$neovim_path"$'\n'; fi

mkdir -p -- "$(dirname -- "$zshrc")"
stage=$(mktemp -- "$zshrc.XXXXXXXX")
trap 'rm -f -- "$stage"' EXIT

{
    if [[ "$body" == '#!'*$'\n'* ]]; then
        printf '%s\n' "${body%%$'\n'*}"
        body="${body#*$'\n'}"
    fi
    if ! "$dedupe_only"; then
        if ! "$have_unique"; then printf '%s\n' "$unique_path"; fi
        if ! "$have_local_bin"; then printf '%s\n' "$local_bin"; fi
    fi
    if [[ -n "$original" && "$original" != *$'\n' ]]; then body="${body%$'\n'}"; fi
    printf '%s' "$body"
} > "$stage"

if cmp -s -- "$stage" "$zshrc"; then
    printf 'Zsh startup settings already configured in %s.\n' "$zshrc"
    exit 0
fi
zsh -fn "$stage"
if "$existed"; then
    if ! cmp -s -- "$zshrc" <(printf '%s' "$original"); then
        printf '%s changed during configuration; rerun to apply the settings.\n' "$zshrc" >&2
        exit 1
    fi
    chmod --reference="$zshrc" "$stage"
elif [[ -e "$zshrc" || -L "$zshrc" ]]; then
    printf '%s was created during configuration; rerun to apply the settings.\n' "$zshrc" >&2
    exit 1
fi
mv -fT -- "$stage" "$zshrc"
printf 'Zsh startup settings applied to %s.\n' "$zshrc"
