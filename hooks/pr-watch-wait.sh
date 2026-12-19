#!/bin/sh
# Stop hook, run with `asyncRewake: true`: wait in the background for events on the PRs this session watches and
# wake the session when one arrives, so a CI failure or a merge reaches the model without it polling.
#
# Reads the Stop hook JSON on stdin (`session_id`; $CLAUDE_CODE_SESSION_ID when absent) and runs
# `scripts/pr-watch wait --session <id>`. When that prints events (CI-FAIL, MERGED, CLOSED, DROPPED, DEPLOY,
# ACTION, ENQUEUE-REFUSED, STOPPED lines from a watcher this session subscribes to), the hook writes them to stderr
# and exits 2: Claude Code wakes the session, idle or not, and shows the text as a system reminder. Otherwise it
# exits 0 silently: nothing watched, the waiter was replaced by a newer one (one per session; every main-session
# Stop re-arms it), or the wait reached PR_WATCH_WAIT_TIMEOUT seconds (default 86000, under the hook's `timeout` of
# 86400; the watchers themselves stop after 24 hours). Events that arrive while no waiter runs are delivered by pr-watch-status at the next prompt.
# Subagents' Stop is SubagentStop, so this arms only in the main session, which also covers watchers a subagent
# started. Set PR_WATCH_HOOKS=0 to turn the PR-watch hooks off.
# Portable: POSIX sh.
set -u
[ "${PR_WATCH_HOOKS:-1}" = 0 ] && exit 0
here=$(cd "$(dirname "$0")" && pwd)
prw=${PR_WATCH_BIN:-$here/../scripts/pr-watch}
[ -x "$prw" ] || exit 0

input=$(cat 2>/dev/null || true)
session=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
[ -n "$session" ] || session=${CLAUDE_CODE_SESSION_ID:-}
[ -n "$session" ] || exit 0

events=$("$prw" wait --session "$session" --timeout "${PR_WATCH_WAIT_TIMEOUT:-86000}" 2>/dev/null)
rc=$?
if [ "$rc" = 0 ] && [ -n "$events" ]; then
  {
    echo "pr-watch (agent-harness): new events on pull requests this session watches:"
    printf '%s\n' "$events"
    echo "Act on them: fix a CI failure and push (the watcher follows the new head), or confirm the merge and continue. A STOPPED or died watcher can be restarted with: \"$prw\" start --session $session -R <owner/repo> <PR>. Status: \"$prw\" list --session $session"
  } >&2
  exit 2
fi
exit 0
