#!/bin/bash
# Antigravity CLI (agy) Status Line
# Reads the agy session JSON payload from stdin in a single jq pass and renders
# a width-adaptive, color-coded status bar with workspace, git, model, mode,
# context usage, model-matched 5h/7d quotas, and active work counters.
#
# Environment variables:
#   AGY_STATUS_DISPLAY_MODE   - colors (default) or minimal
#   AGY_STATUS_SEGMENTS       - custom comma-separated segment list; use "|" for
#                               multiple lines. Available segments:
#                                 state dir git model mode context
#                                 quota_5h quota_7d activity cost version
#                               Leave unset for automatic width-adaptive layout.
#   AGY_STATUS_GIT_CACHE_TTL  - seconds to cache git state per session (default 2)
#   AGY_STATUS_ASCII          - set to 1 for pure ASCII glyphs

# Always exit 0 so transient glitches never trip agy's 30-failure shutoff.
trap 'exit 0' EXIT

command -v jq >/dev/null 2>&1 || {
  printf 'agy statusline: install jq to render status\n'
  exit 0
}

input=$(cat)
[[ -z "$input" ]] && exit 0

DISPLAY_MODE="${AGY_STATUS_DISPLAY_MODE:-colors}"
CUSTOM_SEGMENTS="${AGY_STATUS_SEGMENTS:-}"
GIT_CACHE_TTL="${AGY_STATUS_GIT_CACHE_TTL:-2}"
ASCII_MODE="${AGY_STATUS_ASCII:-0}"

# --- Parse JSON payload in one jq pass ---
# Join with ASCII Unit Separator (\u001f) so consecutive empty fields never collapse.
IFS=$'\037' read -r \
  CURRENT_DIR SESSION_ID AGENT_STATE TOOL_CONFIRM MODEL_NAME MODEL_EFFORT \
  AGENT_NAME CYCLE_MODE CTX_PCT CTX_SIZE CTX_CUR_TOKENS CTX_TOTAL_IN CTX_TOTAL_OUT \
  EXCEEDS_200K VCS_BRANCH VCS_DIRTY SANDBOX_ON ARTIFACT_COUNT SUBAGENT_RUNNING \
  SUBAGENT_TOTAL TASK_COUNT PENDING_INPUT COST_USD AGY_VERSION COLS \
  Q5_PCT Q5_RESET Q7_PCT Q7_RESET QFALL_LABEL QFALL_PCT QFALL_RESET < <(
  printf '%s' "$input" | jq -r '
    def num_or(d): if type == "number" then . else d end;
    def model_family:
      (((.model.id // "") + " " + (.model.display_name // "")) | ascii_downcase) as $m
      | if ($m | test("\\b(claude|anthropic|opus|sonnet|haiku)\\b")) then "3p"
        elif ($m | test("\\b(gemini|hydrogen|neon|carbon|argon|orchestrator)\\b")) then "gemini"
        else "any"
        end;
    def valid_bucket(b):
      (b | type == "object")
      and ((b.disabled // false) != true)
      and (b.remaining_fraction | type == "number");
    def quota_pick($q; $keys):
      first(
        $keys[] as $k
        | select(valid_bucket($q[$k]))
        | $q[$k]
      ) // null;
    def fallback_bucket($q):
      if ($q | type) != "object" then null
      else
        ($q | to_entries
          | map(select(valid_bucket(.value)))
          | sort_by(.value.remaining_fraction, .key)
          | first // null)
      end;

    (.quota // {}) as $q
    | model_family as $fam
    | (if $fam == "3p" then quota_pick($q; ["3p-5h"])
       elif $fam == "gemini" then quota_pick($q; ["gemini-5h"])
       else quota_pick($q; ["gemini-5h", "3p-5h"])
       end) as $b5
    | (if $fam == "3p" then quota_pick($q; ["3p-weekly"])
       elif $fam == "gemini" then quota_pick($q; ["gemini-weekly", "gemini-argon-wtu-weekly"])
       else quota_pick($q; ["gemini-weekly", "3p-weekly", "gemini-argon-wtu-weekly"])
       end) as $b7
    | (if ($b5 == null and $b7 == null) then fallback_bucket($q) else null end) as $bf
    | (.context_window // {}) as $cw
    | ($cw.current_usage // null) as $cu
    | (if ($cu | type) == "object" then
         (($cu.input_tokens | num_or(0))
          + ($cu.cache_creation_input_tokens | num_or(0))
          + ($cu.cache_read_input_tokens | num_or(0)))
       else 0 end) as $cur_tok
    | (.subagents // []) as $subs
    | [
        (.workspace.current_dir // .workspace.project_dir // .cwd // ""),
        (.session_id // .conversation_id // ""),
        (.agent_state // "idle"),
        (.tool_confirmation_pending // false),
        (.model.display_name // .model.id // ""),
        (.model.effort // ""),
        (.agent.name // ""),
        (.cycle_mode // ""),
        ($cw.used_percentage | num_or(-1)),
        ($cw.context_window_size | num_or(0) | floor),
        ($cur_tok | floor),
        ($cw.total_input_tokens | num_or(0) | floor),
        ($cw.total_output_tokens | num_or(0) | floor),
        (.exceeds_200k_tokens // false),
        (.vcs.branch // ""),
        (.vcs.dirty // ""),
        (.sandbox.enabled // false),
        (.artifact_count | num_or(0) | floor),
        (if ($subs | type) == "array" then ([$subs[] | select(.status == "running")] | length) else 0 end),
        (if ($subs | type) == "array" then ($subs | length) else 0 end),
        (.task_count | num_or(0) | floor),
        (.pending_input_count | num_or(0) | floor),
        (.cost.total_usd | num_or(-1)),
        (.version // ""),
        (.terminal_width | num_or(100) | floor),
        (if $b5 != null then (($b5.remaining_fraction * 100) | round) else -1 end),
        (if $b5 != null then ($b5.reset_in_seconds | num_or(-1) | floor) else -1 end),
        (if $b7 != null then (($b7.remaining_fraction * 100) | round) else -1 end),
        (if $b7 != null then ($b7.reset_in_seconds | num_or(-1) | floor) else -1 end),
        (if $bf != null then $bf.key else "" end),
        (if $bf != null then (($bf.value.remaining_fraction * 100) | round) else -1 end),
        (if $bf != null then ($bf.value.reset_in_seconds | num_or(-1) | floor) else -1 end)
      ] | map(tostring) | join("\u001f")
  ' 2>/dev/null
)

[[ -z "${AGENT_STATE:-}" ]] && exit 0
[[ "${COLS:-}" =~ ^[0-9]+$ ]] || COLS=100

DIR_NAME=""
[[ -n "$CURRENT_DIR" ]] && DIR_NAME=$(basename -- "$CURRENT_DIR")

# --- Colors (Tokyo Night-inspired 256-color palette, matching default-v3.sh) ---
if [[ "$DISPLAY_MODE" == "minimal" ]]; then
  C_DIR='\033[38;5;250m';   C_MODEL='\033[38;5;248m';  C_MODE='\033[38;5;245m'
  C_GIT_OK='\033[38;5;248m'; C_GIT_DIRTY='\033[38;5;248m'
  C_OK='\033[38;5;248m';    C_CAUTION='\033[38;5;248m'; C_WARN='\033[38;5;248m'
  C_WORK='\033[38;5;250m';  C_TOOL='\033[38;5;250m';    C_META='\033[38;5;245m'
  C_COST='\033[38;5;248m';  C_GRAY='\033[90m';          C_BOLD='\033[1m'
  C_RESET='\033[0m'
else
  C_DIR='\033[38;5;51m';    C_MODEL='\033[38;5;105m';  C_MODE='\033[38;5;111m'
  C_GIT_OK='\033[38;5;154m'; C_GIT_DIRTY='\033[38;5;222m'
  C_OK='\033[38;5;114m';    C_CAUTION='\033[38;5;220m'; C_WARN='\033[38;5;203m'
  C_WORK='\033[38;5;75m';   C_TOOL='\033[38;5;177m';    C_META='\033[38;5;147m'
  C_COST='\033[38;5;114m';  C_GRAY='\033[90m';          C_BOLD='\033[1m'
  C_RESET='\033[0m'
fi

if [[ "$ASCII_MODE" == "1" ]]; then
  GLYPH_DOT='*'
  GLYPH_WORK='~'
  GLYPH_TOOL='>'
  GLYPH_REV='?'
  GLYPH_ERR='!'
  GLYPH_SEP='|'
  GLYPH_BAR_FULL='#'
  GLYPH_BAR_EMPTY='-'
  GLYPH_UP='+'
  GLYPH_DOWN='-'
  GLYPH_TOP='+-'
  GLYPH_BOT='+-'
else
  GLYPH_DOT='●'
  GLYPH_WORK='⚙'
  GLYPH_TOOL='◆'
  GLYPH_REV='◈'
  GLYPH_ERR='✕'
  GLYPH_SEP='·'
  GLYPH_BAR_FULL='▓'
  GLYPH_BAR_EMPTY='░'
  GLYPH_UP='↑'
  GLYPH_DOWN='↓'
  GLYPH_TOP='╭─'
  GLYPH_BOT='╰─'
fi

# --- Helpers ---
colorize() { printf '%b%s%b' "$1" "$2" "$C_RESET"; }

# Used-percentage color (higher = hotter): <50 ok, 50-79 caution, >=80 warn
used_color() {
  local pct=$1
  if   (( pct >= 80 )); then printf '%s' "$C_WARN"
  elif (( pct >= 50 )); then printf '%s' "$C_CAUTION"
  else                       printf '%s' "$C_OK"
  fi
}

# Remaining-percentage color (lower = hotter): <=15 warn, <=40 caution, >40 ok
rem_color() {
  local pct=$1
  if   (( pct <= 15 )); then printf '%s' "$C_WARN"
  elif (( pct <= 40 )); then printf '%s' "$C_CAUTION"
  else                       printf '%s' "$C_OK"
  fi
}

make_bar() {
  local pct=$1 width=${2:-10}
  (( pct < 0 )) && pct=0
  (( pct > 100 )) && pct=100
  local filled=$(( (pct * width + 50) / 100 ))
  local empty=$(( width - filled ))
  local bar="" i
  for ((i = 0; i < filled; i++)); do bar+="$GLYPH_BAR_FULL"; done
  for ((i = 0; i < empty; i++)); do bar+="$GLYPH_BAR_EMPTY"; done
  printf '%s' "$bar"
}

format_k() {
  local n=$1
  if (( n >= 1000000 )); then
    LC_NUMERIC=C awk "BEGIN { printf \"%.1fM\", $n / 1000000.0 }"
  elif (( n >= 100000 )); then
    LC_NUMERIC=C awk "BEGIN { printf \"%dk\", $n / 1000.0 }"
  elif (( n >= 1000 )); then
    LC_NUMERIC=C awk "BEGIN { printf \"%.1fk\", $n / 1000.0 }"
  else
    printf '%s' "$n"
  fi
}

format_duration() {
  local secs=$1
  (( secs < 0 )) && return
  if (( secs >= 86400 )); then
    local d=$(( secs / 86400 )) h=$(( (secs % 86400) / 3600 ))
    if (( h > 0 )); then printf '%dd%dh' "$d" "$h"; else printf '%dd' "$d"; fi
  elif (( secs >= 3600 )); then
    local h=$(( secs / 3600 )) m=$(( (secs % 3600) / 60 ))
    if (( m > 0 )); then printf '%dh%dm' "$h" "$m"; else printf '%dh' "$h"; fi
  elif (( secs >= 60 )); then
    printf '%dm' $(( secs / 60 ))
  else
    printf '<1m'
  fi
}

# --- Git info (uses payload vcs.branch if supplied, else cached git call) ---
compute_git_info() {
  if [[ -n "$VCS_BRANCH" ]]; then
    local ind=""
    [[ "$VCS_DIRTY" == "true" ]] && ind="!"
    printf '%s%s' "$VCS_BRANCH" "$ind"
    return 0
  fi

  [[ -z "$CURRENT_DIR" ]] && return 1
  command -v git >/dev/null 2>&1 || return 1

  local branch indicators=""
  branch=$(git -C "$CURRENT_DIR" rev-parse --abbrev-ref HEAD 2>/dev/null) || return 1
  [[ -z "$branch" ]] && return 1
  [[ "$branch" == "HEAD" ]] && branch="@$(git -C "$CURRENT_DIR" rev-parse --short HEAD 2>/dev/null)"

  local status
  status=$(git -C "$CURRENT_DIR" status --porcelain 2>/dev/null) || true
  if [[ -n "$status" ]]; then
    printf '%s\n' "$status" | grep -q '^??' 2>/dev/null && indicators+="?"
    printf '%s\n' "$status" | grep -qE '^[AMDR]' 2>/dev/null && indicators+="+"
    printf '%s\n' "$status" | grep -qE '^.[MD]' 2>/dev/null && indicators+="!"
  fi

  local ab
  ab=$(git -C "$CURRENT_DIR" rev-list --left-right --count "@{u}...HEAD" 2>/dev/null) || true
  if [[ "$ab" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
    (( BASH_REMATCH[2] > 0 )) && indicators+="${GLYPH_UP}${BASH_REMATCH[2]}"
    (( BASH_REMATCH[1] > 0 )) && indicators+="${GLYPH_DOWN}${BASH_REMATCH[1]}"
  fi

  printf '%s%s' "$branch" "$indicators"
}

get_git_info() {
  if [[ -n "$VCS_BRANCH" || -z "$SESSION_ID" || "$GIT_CACHE_TTL" -le 0 ]] 2>/dev/null; then
    compute_git_info
    return
  fi

  local safe_id="${SESSION_ID//[^a-zA-Z0-9_-]/}"
  local cache="${TMPDIR:-/tmp}/agy-statusline-git-${safe_id}.cache"
  if [[ -f "$cache" ]]; then
    local now mtime age
    now=$(date +%s)
    mtime=$(stat -c %Y "$cache" 2>/dev/null || stat -f %m "$cache" 2>/dev/null || echo 0)
    age=$(( now - mtime ))
    if (( age < GIT_CACHE_TTL )); then
      cat -- "$cache"
      return
    fi
  fi

  local fresh
  fresh=$(compute_git_info) || { : > "$cache" 2>/dev/null; return 1; }
  printf '%s' "$fresh" > "$cache" 2>/dev/null
  printf '%s' "$fresh"
}

# --- Segment renderers ---
render_quota_bucket() {
  local label="$1" pct="$2" reset="$3" compact="$4"
  [[ "$pct" =~ ^[0-9]+$ ]] || return
  local color
  color=$(rem_color "$pct")
  local text="${label} ${pct}%"
  if [[ "$compact" != "1" && "$reset" =~ ^[0-9]+$ ]]; then
    local dur
    dur=$(format_duration "$reset")
    [[ -n "$dur" ]] && text+=" (${dur})"
  fi
  colorize "$color" "$text"
}

render_segment() {
  local seg="$1" compact="${2:-0}"
  case "$seg" in
    state)
      if [[ "$TOOL_CONFIRM" == "true" ]]; then
        colorize "${C_CAUTION}${C_BOLD}" "${GLYPH_REV} CONFIRM"
        return
      fi
      case "$AGENT_STATE" in
        idle)           colorize "${C_OK}${C_BOLD}"      "${GLYPH_DOT} READY" ;;
        working)        colorize "${C_WORK}${C_BOLD}"    "${GLYPH_WORK} WORKING" ;;
        tool_use)       colorize "${C_TOOL}${C_BOLD}"    "${GLYPH_TOOL} TOOL" ;;
        reviewing)      colorize "${C_CAUTION}${C_BOLD}" "${GLYPH_REV} REVIEW" ;;
        error)          colorize "${C_WARN}${C_BOLD}"    "${GLYPH_ERR} ERROR" ;;
        initializing)   colorize "${C_META}"             "${GLYPH_WORK} INIT" ;;
        authenticating) colorize "${C_CAUTION}"          "${GLYPH_REV} AUTH" ;;
        *)              colorize "${C_META}"             "${GLYPH_DOT} ${AGENT_STATE^^}" ;;
      esac
      ;;

    dir)
      [[ -z "$DIR_NAME" ]] && return
      colorize "$C_DIR" "${DIR_NAME}/"
      ;;

    git)
      local git_str
      git_str=$(get_git_info 2>/dev/null) || true
      [[ -z "$git_str" ]] && return
      local git_color="$C_GIT_OK"
      [[ "$git_str" =~ [\?\+!↑↓] ]] && git_color="$C_GIT_DIRTY"
      colorize "$git_color" "$git_str"
      ;;

    model)
      [[ -z "$MODEL_NAME" ]] && return
      local label="$MODEL_NAME"
      if [[ -n "$AGENT_NAME" ]]; then
        label+="@${AGENT_NAME}"
      fi
      colorize "$C_MODEL" "$label"
      ;;

    mode)
      [[ -z "$CYCLE_MODE" ]] && return
      colorize "$C_MODE" "[${CYCLE_MODE}]"
      ;;

    context)
      [[ "$CTX_PCT" == "-1" || -z "$CTX_PCT" ]] && return
      local pct_int
      pct_int=$(LC_NUMERIC=C awk "BEGIN { printf \"%d\", ($CTX_PCT) + 0.5 }" 2>/dev/null)
      [[ "$pct_int" =~ ^[0-9]+$ ]] || pct_int=0
      local bar_width=10
      [[ "$compact" == "1" ]] && bar_width=6
      local bar color detail=""
      bar=$(make_bar "$pct_int" "$bar_width")
      color=$(used_color "$pct_int")
      if [[ "$compact" != "1" && "$CTX_SIZE" =~ ^[0-9]+$ ]] && (( CTX_SIZE > 0 )); then
        local used_tok="$CTX_CUR_TOKENS"
        (( used_tok <= 0 )) && used_tok=$(( CTX_TOTAL_IN + CTX_TOTAL_OUT ))
        if (( used_tok > 0 )); then
          detail=" ($(format_k "$used_tok")/$(format_k "$CTX_SIZE"))"
        fi
      fi
      colorize "$color" "${bar} ${pct_int}% ctx${detail}"
      ;;

    quota_5h)
      if [[ "$Q5_PCT" =~ ^[0-9]+$ ]]; then
        render_quota_bucket "5h" "$Q5_PCT" "$Q5_RESET" "$compact"
      elif [[ -n "$QFALL_LABEL" && "$QFALL_PCT" =~ ^[0-9]+$ ]]; then
        render_quota_bucket "$QFALL_LABEL" "$QFALL_PCT" "$QFALL_RESET" "$compact"
      fi
      ;;

    quota_7d)
      [[ "$Q7_PCT" =~ ^[0-9]+$ ]] || return
      render_quota_bucket "7d" "$Q7_PCT" "$Q7_RESET" "$compact"
      ;;

    activity)
      local items=()
      (( SUBAGENT_RUNNING > 0 )) && items+=("${SUBAGENT_RUNNING} sub")
      (( TASK_COUNT > 0 )) && items+=("${TASK_COUNT} task")
      (( ARTIFACT_COUNT > 0 )) && items+=("${ARTIFACT_COUNT} art")
      (( PENDING_INPUT > 0 )) && items+=("${PENDING_INPUT} queued")
      [[ "$SANDBOX_ON" == "true" ]] && items+=("sandbox")
      (( ${#items[@]} == 0 )) && return
      local joined="" item
      for item in "${items[@]}"; do
        [[ -n "$joined" ]] && joined+=" "
        joined+="$item"
      done
      colorize "$C_META" "$joined"
      ;;

    cost)
      [[ "$COST_USD" == "-1" || -z "$COST_USD" ]] && return
      local cost_disp
      cost_disp=$(LC_NUMERIC=C awk "BEGIN { printf \"\$%.2f\", ($COST_USD) }" 2>/dev/null)
      [[ -n "$cost_disp" ]] && colorize "$C_COST" "$cost_disp"
      ;;

    version)
      [[ -z "$AGY_VERSION" ]] && return
      colorize "$C_GRAY" "v${AGY_VERSION}"
      ;;
  esac
}

join_line() {
  local sep=" $(printf '%b%s%b' "$C_GRAY" "$GLYPH_SEP" "$C_RESET") "
  local out="" first=1 p
  for p in "$@"; do
    [[ -z "$p" ]] && continue
    if (( first )); then out="$p"; first=0; else out+="${sep}${p}"; fi
  done
  printf '%s' "$out"
}

render_spec_line() {
  local spec="$1" compact="${2:-0}"
  local seg_keys=() rendered=() key
  IFS=',' read -r -a seg_keys <<< "$spec"
  for key in "${seg_keys[@]}"; do
    key="${key// /}"
    [[ -z "$key" ]] && continue
    rendered+=("$(render_segment "$key" "$compact")")
  done
  join_line "${rendered[@]}"
}

build_output() {
  if [[ -n "$CUSTOM_SEGMENTS" ]]; then
    local line_specs=() line_out=() spec rendered_line
    IFS='|' read -r -a line_specs <<< "$CUSTOM_SEGMENTS"
    for spec in "${line_specs[@]}"; do
      rendered_line=$(render_spec_line "$spec" 0)
      [[ -n "$rendered_line" ]] && line_out+=("$rendered_line")
    done
    local i
    for i in "${!line_out[@]}"; do
      (( i > 0 )) && printf '\n'
      printf '%s' "${line_out[$i]}"
    done
    printf '\n'
    return
  fi

  local line1 line2
  if (( COLS >= 90 )); then
    line1=$(render_spec_line "state,dir,git,model,mode" 0)
    line2=$(render_spec_line "context,quota_5h,quota_7d,activity" 0)
    if [[ -n "$line1" && -n "$line2" ]]; then
      printf '%b%s%b %s\n%b%s%b %s\n' \
        "$C_GRAY" "$GLYPH_TOP" "$C_RESET" "$line1" \
        "$C_GRAY" "$GLYPH_BOT" "$C_RESET" "$line2"
    elif [[ -n "$line1" ]]; then
      printf '%s\n' "$line1"
    elif [[ -n "$line2" ]]; then
      printf '%s\n' "$line2"
    fi
  else
    # Compact layout for narrow terminals.
    line1=$(render_spec_line "state,git,model" 1)
    line2=$(render_spec_line "context,quota_5h,activity" 1)
    [[ -n "$line1" ]] && printf '%s\n' "$line1"
    [[ -n "$line2" ]] && printf '%s\n' "$line2"
  fi
}

build_output
