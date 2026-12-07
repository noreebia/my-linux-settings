# Update the standalone editor and tools installed by the Neovim setup script.
(
  emulate -L zsh
  setopt pipefail

  local nvim_command
  nvim_command=$(whence -p nvim) || {
    print -r -- 'Neovim not found; skipping update.'
    return 0
  }
  nvim_command="${nvim_command:A}"
  if (( $+commands[pgrep] )) && pgrep -u "$EUID" -x nvim >/dev/null; then
    print -r -- 'Neovim is running. Close it before updating the editor and plugins.'
    return 0
  fi

  local hook_dir="${${(%):-%x}:A:h}"
  local nvim_dir=/opt/nvim-linux-x86_64
  local app_name="${NVIM_APPNAME:-nvim}"
  local config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/$app_name"
  local data_dir="${XDG_DATA_HOME:-$HOME/.local/share}/$app_name"
  local lock_dir="${XDG_STATE_HOME:-$HOME/.local/state}/neovim-update"
  local lock_fd lock_status
  mkdir -p -- "$lock_dir" || return
  exec {lock_fd}>>"$lock_dir/lock" || return
  flock -n -E 75 "$lock_fd" || {
    lock_status=$?
    if (( lock_status == 75 )); then
      print -r -- 'Another Neovim update is running; skipping update.'
      return 0
    fi
    return "$lock_status"
  }

  local work_dir
  work_dir=$(mktemp -d) || return
  trap 'rm -rf -- "$work_dir"' EXIT
  autoload -Uz is-at-least

  release_version() {
    local version_output
    version_output=$("$1" --version) || return
    if [[ "$version_output" =~ '[0-9]+\.[0-9]+\.[0-9]+' ]]; then
      print -r -- "$MATCH"
    else
      print -ru2 -- "Could not read the version of $1."
      return 1
    fi
  }

  publish_neovim() {
    # Keep the prior runtime intact and restore it if publishing the new tree fails.
    sudo flock -n /run/neovim-update.lock sh -c '
      set -eu
      target=$1
      test "$(stat -c "%d:%i" -- "$target/bin/nvim")" = "$3"
      stage=$(mktemp -d -- "${target%/*}/.neovim-update.XXXXXXXX")
      cleanup() {
        status=$?
        if [ "$status" -ne 0 ] && [ -d "$stage/previous" ] && [ ! -e "$target" ]; then
          if ! mv -T -- "$stage/previous" "$target"; then
            printf "Restore the previous Neovim from %s/previous.\n" "$stage" >&2
          fi
        fi
        if [ ! -d "$stage/previous" ]; then
          find "$stage" -depth -delete
        fi
      }
      trap cleanup EXIT
      trap "exit 130" INT
      trap "exit 143" TERM
      cp -R -- "$2" "$stage/new"
      mv -T -- "$target" "$stage/previous"
      mv -T -- "$stage/new" "$target"
      printf "Previous Neovim retained at %s/previous.\n" "$stage"
    ' sh "$nvim_dir" "$1" "$2"
  }

  update_release_tool() {
    local tool="$1" repo="$2" target="$3" asset_pattern="$4"
    local active
    active=$(whence -p "$tool") || return 0
    if [[ "${active:A}" != "$target" ]]; then
      print -r -- "$tool is installed at $active; leaving its binary update to its installer."
      return 0
    fi

    local installed latest release asset_info url digest original_id
    original_id=$(stat -c '%d:%i' -- "$target") || return
    installed=$(release_version "$target") || return
    release=$(curl -fsSL --retry 2 --connect-timeout 10 --max-time 30 \
      "https://api.github.com/repos/$repo/releases/latest") || return
    latest=$(jq -er '.tag_name | select(test("^v?[0-9]+\\.[0-9]+\\.[0-9]+$")) | ltrimstr("v")' <<< "$release") || return
    if is-at-least "$latest" "$installed"; then
      print -r -- "$tool $installed is up to date."
      return 0
    fi

    asset_info=$(jq -er --arg pattern "$asset_pattern" '
      [.assets[] | select(.name | ascii_downcase | test($pattern))]
      | if length == 1 then .[0] else error("Expected one matching release archive") end
      | [.browser_download_url, .digest] | @tsv
    ' <<< "$release") || return
    IFS=$'\t' read -r url digest <<< "$asset_info"
    if [[ "$url" != https://github.com/"$repo"/releases/download/* || ! "$digest" =~ '^sha256:[a-f0-9]{64}$' ]]; then
      print -ru2 -- "Invalid release archive metadata for $tool."
      return 1
    fi

    print -r -- "Updating $tool from $installed to $latest..."
    local archive="$work_dir/$tool.archive" candidate verified
    curl -fsSL --retry 2 --connect-timeout 10 --max-time 180 -o "$archive" "$url" || return
    sha256sum --check --status <<< "${digest#sha256:}  $archive" || {
      print -ru2 -- "Release archive checksum failed for $tool."
      return 1
    }

    case "$tool" in
      nvim)
        tar -xzf "$archive" -C "$work_dir" || return
        candidate="$work_dir/${nvim_dir:t}/bin/nvim"
        [[ -d "$work_dir/${nvim_dir:t}/share/nvim/runtime" ]] || return 1
        ;;
      tree-sitter)
        unzip -q "$archive" tree-sitter -d "$work_dir" || return
        candidate="$work_dir/tree-sitter"
        chmod u+x -- "$candidate" || return
        ;;
      lazygit)
        tar -xzf "$archive" -C "$work_dir" lazygit || return
        candidate="$work_dir/lazygit"
        ;;
    esac
    verified=$(release_version "$candidate") || return
    if [[ "$verified" != "$latest" ]]; then
      print -ru2 -- "Expected $tool $latest, but the archive contained $verified."
      return 1
    fi

    case "$tool" in
      nvim) publish_neovim "$work_dir/${nvim_dir:t}" "$original_id" ;;
      tree-sitter)
        local staged
        staged=$(mktemp -- "$target.new.XXXXXXXX") || return
        {
          install -m 0755 -- "$candidate" "$staged" && mv -fT -- "$staged" "$target"
        } always {
          rm -f -- "$staged"
        }
        ;;
      lazygit)
        sudo sh -c '
          set -eu
          staged=$(mktemp -- "$2.new.XXXXXXXX")
          trap '\''rm -f -- "$staged"'\'' EXIT
          install -m 0755 -- "$1" "$staged"
          mv -fT -- "$staged" "$2"
        ' sh "$candidate" "$target"
        ;;
    esac
  }

  local update_status=0 nvim_status=0
  if [[ "$(uname -sm)" == 'Linux x86_64' ]]; then
    update_release_tool nvim neovim/neovim "$nvim_dir/bin/nvim" '^nvim-linux-x86_64\.tar\.gz$' || nvim_status=$?
    update_release_tool tree-sitter tree-sitter/tree-sitter "${HOME:A}/.local/bin/tree-sitter" '^tree-sitter-cli-linux-x64\.zip$' || update_status=$?
    update_release_tool lazygit jesseduffield/lazygit /usr/local/bin/lazygit '^lazygit_.*_linux_x86_64\.tar\.gz$' || update_status=$?
  fi

  if (( nvim_status )); then
    print -ru2 -- 'Neovim update failed; skipping plugin updates for this run.'
    return "$nvim_status"
  fi
  if [[ ! -f "$config_dir/init.lua" || ! -d "$data_dir/lazy/LazyVim" ]]; then
    print -r -- 'Initialized LazyVim setup not found; skipping plugin updates.'
    return "$update_status"
  fi

  cd -- "$config_dir" || return
  local phase
  for phase in plugins tools; do
    "$nvim_command" --headless -n -i NONE -u "$config_dir/init.lua" -l "$hook_dir/neovim/update.lua" "$phase" || return
  done
  return "$update_status"
)
