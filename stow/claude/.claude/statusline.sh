#!/usr/bin/env bash

# Popular Claude Code statusline configuration.
# Shows host, model, effort, fast mode, thinking, context usage, weekly limit,
# directory, git status and session name. Items without data are left out.

input=$(cat)

# Extract all JSON data with one jq call. Each field is read on its own, so a
# field of an unexpected shape only leaves out its own item. Text for the line
# has control and direction-override characters replaced by spaces, and text
# that is blank counts as missing. Each field ends with NUL, which bash
# variables cannot hold, so the directory path is passed on without it.
mapfile -d '' -t fields < <(
  jq --raw-output0 '
    def safe(f): try f catch "";
    def text:
      if type == "string"
      then gsub("[\\p{Cc}\\x{2028}-\\x{202E}\\x{2066}-\\x{2069}]"; " ") | if test("\\S") then . else "" end
      else "" end;
    safe(.workspace.current_dir | if type == "string" then gsub("\\x00"; "") else "" end) as $cwd
    | safe(.model.display_name | text),
      $cwd,
      ($cwd | if . == "" then "" else split("/") | map(select(. != "")) | last // "/" | text end),
      safe(.context_window
        | .current_usage as $u
        | (.context_window_size // 0) as $size
        | if $u != null and $size > 0
          then (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0) + ($u.cache_read_input_tokens // 0)) * 100 / $size | floor
          else "" end),
      safe(.effort.level | text),
      safe(if .fast_mode == true then "1" else "" end),
      safe(if .thinking.enabled == true then "1" else "" end),
      safe(.rate_limits.seven_day.used_percentage | if . == null then "" else round end),
      safe(.rate_limits.seven_day.resets_at | if . == null then "" else floor end),
      safe(.session_name | text)' 2>/dev/null <<<"$input"
)
model_name="${fields[0]}"
cwd="${fields[1]}"
dir_name="${fields[2]}"
pct="${fields[3]}"
effort="${fields[4]}"
fast="${fields[5]}"
thinking="${fields[6]}"
week_pct="${fields[7]}"
week_reset="${fields[8]}"
session_name="${fields[9]}"

# Build status line components.
components=()

# 1. Host name, so sessions on different machines are easy to tell apart.
host="${HOSTNAME%%.*}"
[ -n "$host" ] && components+=("$host")

# 2. Model name.
[ -n "$model_name" ] && components+=("$model_name")

# 3. Effort level, fast mode and thinking.
mode=""
[ -n "$effort" ] && mode="$effort"
[ -n "$fast" ] && mode="${mode:+$mode }⚡"
[ -n "$thinking" ] && mode="${mode:+$mode }💭"
[ -n "$mode" ] && components+=("$mode")

# 4. Context window percentage (if available).
if [[ "$pct" =~ ^[0-9]+$ ]]; then
  # Color code based on usage.
  if [ "$pct" -lt 50 ]; then
    components+=("${pct}%")
  elif [ "$pct" -lt 80 ]; then
    components+=("${pct}% ⚠")
  else
    components+=("${pct}% 🔴")
  fi
fi

# 5. Weekly limit usage and reset time in local time. Today's reset shows the
# time only, a later one also shows the weekday.
if [[ "$week_pct" =~ ^[0-9]+$ ]]; then
  week="7d ${week_pct}%"
  if [[ "$week_reset" =~ ^[0-9]+$ ]]; then
    printf -v reset_day '%(%F)T' "$week_reset"
    printf -v today '%(%F)T' -1
    if [ "$reset_day" = "$today" ]; then reset_format='%H:%M'; else reset_format='%a %H:%M'; fi
    printf -v reset_text "%($reset_format)T" "$week_reset"
    week="$week ↻ $reset_text"
  fi
  components+=("$week")
fi

# 6. Directory name.
[ -n "$dir_name" ] && components+=("$dir_name")

# 7. Git information.
if [ -n "$cwd" ] && git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --quiet --short HEAD 2>/dev/null || \
           git -C "$cwd" --no-optional-locks describe --all --exact-match HEAD 2>/dev/null || \
           git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null || \
           echo '(unknown)')

  # Check git status.
  git_status=""

  if ! git -C "$cwd" --no-optional-locks diff --quiet --cached 2>/dev/null; then
    git_status="${git_status}+"
  fi

  if ! git -C "$cwd" --no-optional-locks diff --quiet 2>/dev/null; then
    git_status="${git_status}*"
  fi

  if [ -n "$(git -C "$cwd" --no-optional-locks ls-files --others --exclude-standard 2>/dev/null)" ]; then
    git_status="${git_status}?"
  fi

  if [ -n "$git_status" ]; then
    components+=(" $branch [$git_status]")
  else
    components+=(" $branch")
  fi
fi

# 8. Session name, shortened to stay compact.
if [ -n "$session_name" ]; then
  [ "${#session_name}" -gt 30 ] && session_name="${session_name:0:29}…"
  components+=("$session_name")
fi

# Join components with separator.
if [ "${#components[@]}" -gt 0 ]; then
  printf "%s" "${components[0]}"
  for ((i=1; i<${#components[@]}; i++)); do
    printf " | %s" "${components[i]}"
  done
fi
exit 0
