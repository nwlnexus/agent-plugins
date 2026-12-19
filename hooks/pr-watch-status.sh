#!/bin/sh
# PR-watch status hook for Stop, SessionEnd, UserPromptSubmit and SessionStart (event name as the first argument).
#
# Reads the hook JSON on stdin (`session_id`; $CLAUDE_CODE_SESSION_ID when absent) and asks scripts/pr-watch about
# the watchers this session subscribes to:
#   Stop              PRs whose merge is not confirmed (watching, died, stopped) go in a `systemMessage` the user
#                     sees: {"systemMessage": "pr-watch: not merged yet: owner/repo#N (watching), ..."}. It never
#                     blocks or continues the turn, so it cannot loop while a PR is pending.
#   SessionEnd        the same list on stderr with exit 2 (Claude Code shows SessionEnd stderr to the user); the
#                     watchers keep running after the session.
#   UserPromptSubmit  undelivered events (the waiter timed out or the session was not running) as additionalContext.
#   SessionStart      undelivered events plus the unconfirmed list as additionalContext, so a compacted or resumed
#                     session knows which PRs it is still waiting on.
# Prints nothing when there is nothing to say. Exits 0 (2 only for a non-empty SessionEnd list). Fail-open.
# Set PR_WATCH_HOOKS=0 to turn the PR-watch hooks off.
# Portable: POSIX sh.
set -u
[ "${PR_WATCH_HOOKS:-1}" = 0 ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0
event=${1:-Stop}
here=$(cd "$(dirname "$0")" && pwd)
prw=${PR_WATCH_BIN:-$here/../scripts/pr-watch}
[ -x "$prw" ] || exit 0

input=$(cat 2>/dev/null || true)
session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null) || session=
[ -n "$session" ] || session=${CLAUDE_CODE_SESSION_ID:-}
[ -n "$session" ] || exit 0

# unconfirmed: "owner/repo#N (state)" items, comma-separated.
unconfirmed() {
  "$prw" list --session "$session" --unconfirmed 2>/dev/null |
    awk -F '\t' 'NF >= 2 { printf "%s%s (%s)", sep, $1, $2; sep = ", " }'
}

case $event in
  Stop)
    list=$(unconfirmed)
    [ -n "$list" ] || exit 0
    jq -n --arg m "pr-watch: not merged yet: $list. The watchers keep going and wake the session on CI failure or merge." '{systemMessage: $m}'
    ;;
  SessionEnd)
    list=$(unconfirmed)
    [ -n "$list" ] || exit 0
    echo "pr-watch: not merged yet: $list. The watchers keep running after this session; check them with: \"$prw\" list" >&2
    exit 2
    ;;
  UserPromptSubmit | SessionStart)
    events=$("$prw" pending --session "$session" 2>/dev/null)
    list=
    [ "$event" = SessionStart ] && list=$(unconfirmed)
    [ -n "$events$list" ] || exit 0
    msg="pr-watch (agent-harness):"
    [ -n "$events" ] && msg="$msg events not yet delivered to this session:
$events"
    [ -n "$list" ] && msg="$msg
PRs this session watches whose merge is not confirmed: $list. Status: \"$prw\" list --session $session"
    jq -n --arg e "$event" --arg c "$msg" '{hookSpecificOutput: {hookEventName: $e, additionalContext: $c}}'
    ;;
esac
exit 0
