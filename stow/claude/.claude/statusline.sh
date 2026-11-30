#!/usr/bin/env bash

# Popular Claude Code statusline configuration.
# Shows model, context usage, directory, and git status.

input=$(cat)

# Extract JSON data.
model_name=$(echo "$input" | jq -r '.model.display_name')
cwd=$(echo "$input" | jq -r '.workspace.current_dir')
context_data=$(echo "$input" | jq '.context_window')

# Build status line components.
components=()

# 1. Model name.
components+=("$model_name")

# 2. Context window percentage (if available).
current_usage=$(echo "$context_data" | jq '.current_usage')
if [ "$current_usage" != "null" ]; then
  input_tokens=$(echo "$current_usage" | jq '.input_tokens')
  cache_creation=$(echo "$current_usage" | jq '.cache_creation_input_tokens')
  cache_read=$(echo "$current_usage" | jq '.cache_read_input_tokens')
  context_size=$(echo "$context_data" | jq '.context_window_size')

  current_total=$((input_tokens + cache_creation + cache_read))
  pct=$((current_total * 100 / context_size))

  # Color code based on usage.
  if [ $pct -lt 50 ]; then
    components+=("${pct}%")
  elif [ $pct -lt 80 ]; then
    components+=("${pct}% ⚠")
  else
    components+=("${pct}% 🔴")
  fi
fi

# 3. Directory name.
dir_name=$(basename "$cwd")
[ "$dir_name" = "/" ] && dir_name="/"
components+=("$dir_name")

# 4. Git information.
if git -C "$cwd" rev-parse --git-dir > /dev/null 2>&1; then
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

# Join components with separator.
printf "%s" "${components[0]}"
for ((i=1; i<${#components[@]}; i++)); do
  printf " | %s" "${components[i]}"
done
