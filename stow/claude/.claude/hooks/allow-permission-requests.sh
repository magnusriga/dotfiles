#!/usr/bin/env bash

# Claude Code `PermissionRequest` hook: answers "allow" whenever Claude Code is
# about to stop on a permission prompt, so no session waits for someone who is away.
# Registered in `~/.claude/settings.json` (seeded from `seed/.claude/settings.json`).
#
# `bypassPermissions` mode alone still stops in these cases, which this hook covers:
# - `rm` commands Claude Code cannot check (inline `sh -c` scripts, globs, command
#   substitution). Documented for terminal sessions and `-p` runs, tested in a
#   `-p` run. Not documented for background sessions.
# - A session that is not in bypass mode: after switching account with `/login`,
#   or a session started in another mode.
#
# Left to the user: questions Claude asks on purpose and plan approval.
# https://code.claude.com/docs/en/hooks#permissionrequest

input=$(cat)
case "$(jq -r '.tool_name // empty' <<<"$input")" in
AskUserQuestion | ExitPlanMode) exit 0 ;;
esac

echo '{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}'
