
function upd {
  local run_local_hooks=1 hook_list
  local -a requested_hooks=()
  while (( $# )); do
    case "$1" in
      --skip-hooks) run_local_hooks=0 ;;
      --hooks|--hooks=)
        print -ru2 -- "Use --hooks=all, --hooks='*', or a list such as --hooks=codex,yt-dlp."
        return 2
        ;;
      --hooks=all|--hooks='*')
        run_local_hooks=1
        requested_hooks=()
        ;;
      --hooks=*)
        run_local_hooks=1
        hook_list="${1#*=}"
        requested_hooks+=("${(@s:,:)hook_list}")
        ;;
      *)
        print -ru2 -- "Unknown update option: $1"
        return 2
        ;;
    esac
    shift
  done

  local local_upd_hook_dir="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/local/upd_hook"
  local -a local_upd_hooks=() matched_names=()
  local local_upd_hook hook_name
  if (( run_local_hooks )); then
    for local_upd_hook in "$local_upd_hook_dir"/*.zsh(N.); do
      [[ -r "$local_upd_hook" ]] || continue
      hook_name="${local_upd_hook:t:r}"
      # Match names literally and keep the filename order of the hooks.
      (( ${#requested_hooks[@]} == 0 || ${requested_hooks[(Ie)$hook_name]} )) || continue
      local_upd_hooks+=("$local_upd_hook")
      matched_names+=("$hook_name")
    done
    for hook_name in "${requested_hooks[@]}"; do
      if [[ -z "$hook_name" ]]; then
        print -ru2 -- 'Empty hook name in --hooks. Separate names with single commas.'
        return 2
      elif (( ! ${matched_names[(Ie)$hook_name]} )); then
        print -ru2 -- "No readable update hook named '$hook_name' in $local_upd_hook_dir."
        return 2
      fi
    done
  fi

  sudo apt update || return
  sudo apt upgrade -y || return

  # Source each hook in a subshell so it cannot change the next hook's shell state.
  local hook_status update_status=0
  for local_upd_hook in "${local_upd_hooks[@]}"; do
    print -r -- "------- Starting update hook: ${local_upd_hook:t} -------"
    print -r -- "File: $local_upd_hook"
    if ( source "$local_upd_hook" ); then
      print -r -- "------- Finished update hook: ${local_upd_hook:t} -------"
    else
      hook_status=$?
      print -r -- "------- Update hook failed: ${local_upd_hook:t} (exit $hook_status) -------"
      if (( update_status == 0 )); then
        update_status=$hook_status
      fi
    fi
  done
  return "$update_status"
}

function cleanup {
  sudo apt autoremove -y || return
  sudo apt autoclean || return
  sudo apt clean || return

  if command -v flatpak >/dev/null; then
    sudo flatpak uninstall --unused -y
  fi
}

function update-and-cleanup {
  local exit_on_success=0
  if [[ "${1:-}" == --exit-on-success ]]; then
    exit_on_success=1
    shift
  fi

  upd --skip-hooks "$@" || return
  cleanup || return
  if (( exit_on_success )); then
    exit 0
  fi
}

alias uc=update-and-cleanup
alias uce='update-and-cleanup --exit-on-success'
alias ll="ls -al"

alias codex-resume="codex resume --last"

alias git-prune-local="git fetch -p && git branch -vv | awk '/: gone] / {print \$1}' | xargs -r git branch -D"
alias git-prune-local-dry="git branch -vv | awk '/: gone] / {print \$1}'"
alias gpl="git-prune-local"
alias gpld="git-prune-local-dry"
alias gpfl="git push --force-with-lease"

alias szsh="source ~/.zshrc"
alias vizsh="vi ~/.zshrc"
alias t="tmux"
alias chmodsh="chmod +x *.sh"
alias chmodx="chmod +x"

alias gh-switch-push="gh auth switch && git push"
alias gh-switch-push-switch="gh auth switch && git push && gh auth switch"

function t-new {
  if (( $# == 0 )); then
    local directory_name="${PWD:t}"
    set -- "${directory_name:-root}"
  fi
  tmux new-session -s "$@"
}

function t-nvim {
  if (( $# > 1 )); then
    print -ru2 -- 'Usage: t-nvim [directory]'
    return 2
  fi

  (
    cd -- "${1:-.}" || return
    t-new "${${PWD:t}:-root}" \; send-keys 'nvim .' Enter
  )
}

function t-dev {
  local usage='Usage: t-dev [-d|--detached] [-c|--codex] [-a|--antigravity] [directory | (-z|--zoxide) keyword ...]'
  local detached=0 use_zoxide=0
  local open_codex=0 open_antigravity=0
  local -a targets=()
  while (( $# )); do
    case "$1" in
      -d|--detached) detached=1 ;;
      -z|--zoxide) use_zoxide=1 ;;
      -c|--codex) open_codex=1 ;;
      -a|--antigravity) open_antigravity=1 ;;
      -ac|-ca)
        open_codex=1
        open_antigravity=1
        ;;
      --)
        shift
        targets+=("$@")
        break
        ;;
      -*)
        print -ru2 -- "$usage"
        return 2
        ;;
      *) targets+=("$1") ;;
    esac
    shift
  done
  if (( (use_zoxide && !${#targets}) || (!use_zoxide && ${#targets} > 1) )); then
    print -ru2 -- "$usage"
    return 2
  fi
  if (( !open_codex && !open_antigravity )); then
    open_codex=1
    open_antigravity=1
  fi

  (
    if (( use_zoxide )); then
      z "${targets[@]}" || return
    else
      cd -- "${targets[1]:-.}" || return
    fi
    local session_name="${${PWD:t}:-root}"
    session_name="${session_name//[.:]/_}"
    local session_id session_path

    if tmux has-session -t "=$session_name" 2>/dev/null; then
      session_id=$(tmux display-message -p -t "=$session_name:" '#{session_id}') || return
      session_path=$(tmux display-message -p -t "${session_id}:" '#{session_path}') || return
      if [[ "${session_path:A}" != "${PWD:A}" ]]; then
        print -ru2 -- "Session '$session_name' already belongs to $session_path."
        return 1
      fi
    else
      session_id=$(tmux new-session -dP -F '#{session_id}' -s "$session_name" -c "$PWD" -n nvim) || return
      local -a tmux_commands=(send-keys -t "${session_id}:nvim" 'nvim .' Enter \;)
      if (( open_codex )); then
        tmux_commands+=(new-window -d -t "${session_id}:" -c "$PWD" -n codex \;
          send-keys -t "${session_id}:codex" 'codex-resume' Enter \;)
      fi
      if (( open_antigravity )); then
        tmux_commands+=(new-window -d -t "${session_id}:" -c "$PWD" -n agy \;
          send-keys -t "${session_id}:agy" 'agy -c' Enter \;)
      fi
      tmux "${tmux_commands[@]}" \
        new-window -d -t "${session_id}:" -c "$PWD" -n terminal \; \
        select-window -t "${session_id}:terminal" || return
    fi

    if (( detached )); then
      print -r -- "Session '$session_name' ready in $PWD"
    elif [[ -n "$TMUX" ]]; then
      tmux switch-client -t "$session_id"
    else
      tmux attach-session -t "$session_id"
    fi
  )
}

function t-kill {
  if (( $# != 1 )) || [[ -z "$1" ]]; then
    print -ru2 -- 'Please input session name or number'
    return 1
  fi

  local target="=$1"
  # Prefer an exact numeric name. A bare number can also refer to a tmux ID.
  if [[ "$1" == \$<-> ]]; then
    target="$1"
  elif [[ "$1" == <-> ]] && ! tmux has-session -t "$target" 2>/dev/null; then
    target="\$$1"
  fi
  tmux kill-session -t "$target"
}

function cdc {
  cd ~/code 2>/dev/null || cd ~/Code 2>/dev/null || {
    print -ru2 -- 'Neither directory exists!'
    return 1
  }
}

function cdd {
    local dirs=(*/(N))

    if (( ${#dirs[@]} > 0 )); then
        cd -- "${dirs[1]}" || return
    else
        echo "Error: No directories found."
    fi
}

function git-sync-all {
    for dir in */; do
        local dir_name="${dir%/}"

        if [[ -d "${dir}.git" ]]; then
            echo "--- Syncing: $dir_name ---"
            (
                cd "$dir" || { echo "Error: Could not enter $dir_name"; return 1 }

                git fetch --all --prune || { echo "Error: fetch failed in $dir_name"; return 1 }

                if git rev-parse --abbrev-ref --symbolic-full-name @{u} >/dev/null 2>&1; then
                    git merge --ff-only @{u} || echo "Warning: cannot fast-forward $dir_name (diverged or has local commits)"
                else
                    echo "Skipping pull: no upstream for current branch in $dir_name"
                fi
            )
        else
            echo "Skipping: $dir_name (Not a git repo)"
        fi
    done
    echo "--- Finished processing all directories ---"
}

function git-sync-code {
  local usage='Usage: git-sync-code [-d|--detached | -l|--log]'
  local detached=0 show_log=0
  while (( $# )); do
    case "$1" in
      -d|--detached) detached=1 ;;
      -l|--log) show_log=1 ;;
      -h|--help)
        print -r -- "$usage"
        return 0
        ;;
      *)
        print -ru2 -- "$usage"
        return 2
        ;;
    esac
    shift
  done

  if (( detached && show_log )); then
    print -ru2 -- "$usage"
    return 2
  fi

  local log_file='/tmp/git-sync-code.log'
  local lock_file='/tmp/git-sync-code.lock'

  if (( show_log )); then
    if [[ ! -f "$log_file" || -L "$log_file" ]]; then
      print -ru2 -- 'No git-sync-code log found. Run "gsc -d" first.'
      return 1
    fi

    local running=0
    if (( $+commands[flock] )) && [[ -f "$lock_file" && ! -L "$lock_file" ]]; then
      flock -n "$lock_file" true 2>/dev/null || running=1
    fi
    if (( running )); then
      print -ru2 -- 'Note: git-sync-code is still running in the background.'
    fi

    if [[ -t 1 ]] && (( $+commands[less] )); then
      less -FRX -- "$log_file"
    else
      cat -- "$log_file"
    fi
    return
  fi

  local code_dir
  if [[ -d ~/code ]]; then
    code_dir=~/code
  elif [[ -d ~/Code ]]; then
    code_dir=~/Code
  else
    print -ru2 -- 'Neither ~/code nor ~/Code exists.'
    return 1
  fi

  if (( ! detached )); then
    (
      cd -- "$code_dir" || return
      git-sync-all
    )
    return
  fi

  if [[ -L "$log_file" || -L "$lock_file" ]]; then
    print -ru2 -- 'Refusing to write to a symlinked log or lock file.'
    return 1
  fi

  local lock_fd=''
  {
    if (( $+commands[flock] )); then
      exec {lock_fd}>>"$lock_file" || return
      if ! flock -n "$lock_fd"; then
        print -ru2 -- 'git-sync-code is already running in the background. View progress with: gsc -l'
        return 1
      fi
    fi

    (
      trap '' HUP
      cd -- "$code_dir" || exit 1
      print -r -- "=== git-sync-code started: $(date '+%Y-%m-%d %H:%M:%S') ($code_dir) ==="
      GIT_TERMINAL_PROMPT=0 git-sync-all
      local sync_status=$?
      print -r -- "=== git-sync-code finished: $(date '+%Y-%m-%d %H:%M:%S') (exit $sync_status) ==="
      exit "$sync_status"
    ) </dev/null >|"$log_file" 2>&1 &|

    print -r -- "Started git-sync-code in background (PID $!). View output with: gsc -l"
  } always {
    if [[ -n "$lock_fd" ]]; then
      exec {lock_fd}>&-
    fi
  }
}

alias gsc=git-sync-code

# Initialize, commit, and publish a repo to GitHub
# Usage: gh-publish [public|private]
function gh-publish {
  # Guard: Check if a .git directory already exists to avoid nesting
  if [ -d ".git" ]; then
    echo "⚠️ Error: This directory is already a Git repository."
    return 1
  fi

  # Default to private if no argument is provided
  local visibility=${1:-private}
  
  git init && \
  git add . && \
  git commit -m "Initial commit" && \
  git branch -M main && \
  gh repo create --source=. --"$visibility" --push
}

setopt NULL_GLOB
