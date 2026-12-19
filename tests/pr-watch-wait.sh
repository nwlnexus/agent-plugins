#!/bin/sh
# shellcheck disable=SC2016,SC2034 # t() evaluates single-quoted tests that read $rc later
# Behaviour tests for hooks/pr-watch-wait.sh (Stop, asyncRewake): exit 2 with the events on stderr when a watched
# PR has news, exit 0 silently otherwise.
#   sh tests/pr-watch-wait.sh        (needs bash, jq; run by scripts/validate-skills.sh)
set -u
here=$(cd "$(dirname "$0")" && pwd)
hook="$here/../hooks/pr-watch-wait.sh"
tmp=$(mktemp -d)
pass=0
fail=0
sleeper=
cleanup() { [ -n "$sleeper" ] && kill "$sleeper" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }
check() { name=$1; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }
# t <shell test>: evaluated later on purpose, so `check` can report a compound test.
# shellcheck disable=SC2016
t() { eval "$1"; }
has() { printf '%s\n' "$1" | grep -q -- "$2"; }

export PR_WATCH_STATE_DIR="$tmp/state" PATH="$here/fixtures/fake-gh:$PATH" FAKE_GH="$tmp/gh" PR_WATCH_WAIT_POLL=0.2
mkdir -p "$FAKE_GH"
stop_json='{"session_id":"sess-1","hook_event_name":"Stop","stop_hook_active":false}'
run_hook() { printf '%s' "$1" | sh "$hook" 2>"$tmp/stderr" >"$tmp/stdout"; echo $? >"$tmp/status"; }
status() { cat "$tmp/status"; }

# 1. nothing watched: exit 0 at once, silent
start=$(date +%s)
run_hook "$stop_json"
check "nothing watched: exit 0" [ "$(status)" = 0 ]
check "nothing watched: silent" t '[ ! -s "$tmp/stderr" ] && [ ! -s "$tmp/stdout" ]'
check "nothing watched: returns at once" [ $(($(date +%s) - start)) -lt 3 ]

# A watcher record for sess-1 whose process is alive (a sleep stands in for pr-watch run).
w="$PR_WATCH_STATE_DIR/w/acme_widgets_12"
mkdir -p "$w/lock" "$PR_WATCH_STATE_DIR/s/sess-1"
sleep 60 &
sleeper=$!
echo "$sleeper" >"$w/lock/pid"
echo acme/widgets >"$w/repo"; echo 12 >"$w/pr"; echo sess-1 >"$w/sessions"
echo '2026-12-19 10:00:00 WATCH acme/widgets#12 (pid 1)' >"$w/log"
wc -c <"$w/log" | tr -d ' ' >"$PR_WATCH_STATE_DIR/s/sess-1/acme_widgets_12"

# 2. a live watcher with no news: waits until the timeout, then exit 0 silently
PR_WATCH_WAIT_TIMEOUT=1 run_hook "$stop_json"
check "no news: exit 0 at the timeout" [ "$(status)" = 0 ]
check "no news: silent" [ ! -s "$tmp/stderr" ]

# 3. a non-wake event (HEAD moved, QUEUED) does not wake
echo '2026-12-19 10:01:00 HEAD acme/widgets#12 moved aaaaaaaa -> bbbbbbbb; waiting for its checks' >>"$w/log"
echo '2026-12-19 10:02:00 QUEUED acme/widgets#12 at bbbbbbbb' >>"$w/log"
PR_WATCH_WAIT_TIMEOUT=1 run_hook "$stop_json"
check "HEAD/QUEUED: no wake" t '[ "$(status)" = 0 ] && [ ! -s "$tmp/stderr" ]'

# 4. a CI failure arriving while it waits: exit 2, the event on stderr
(sleep 1 && echo '2026-12-19 10:03:00 CI-FAIL acme/widgets#12 at bbbbbbbb: validate' >>"$w/log") &
PR_WATCH_WAIT_TIMEOUT=20 run_hook "$stop_json"
check "CI-FAIL: exit 2 (rewake)" [ "$(status)" = 2 ]
check "CI-FAIL: event on stderr" grep -q 'CI-FAIL acme/widgets#12 at bbbbbbbb: validate' "$tmp/stderr"
check "CI-FAIL: says what to do" grep -q 'fix a CI failure and push' "$tmp/stderr"
check "CI-FAIL: stdout empty" [ ! -s "$tmp/stdout" ]

# 5. delivered once: the same event does not wake again; the merge does
PR_WATCH_WAIT_TIMEOUT=1 run_hook "$stop_json"
check "delivered once: no second wake" [ "$(status)" = 0 ]
echo '2026-12-19 10:09:00 MERGED acme/widgets#12 as cccccccc' >>"$w/log"
run_hook "$stop_json"
check "MERGED: exit 2" [ "$(status)" = 2 ]
check "MERGED: event on stderr" grep -q 'MERGED acme/widgets#12 as cccccccc' "$tmp/stderr"

# 6. session id from the environment when the JSON has none; other sessions see nothing
echo '2026-12-19 10:10:00 ACTION acme/widgets#12 something' >>"$w/log"
printf '{}' | CLAUDE_CODE_SESSION_ID=sess-2 PR_WATCH_WAIT_TIMEOUT=1 sh "$hook" 2>"$tmp/stderr"
rc=$?
check "other session: not woken" t '[ "$rc" = 0 ] && [ ! -s "$tmp/stderr" ]'
printf '{}' | CLAUDE_CODE_SESSION_ID=sess-1 sh "$hook" 2>"$tmp/stderr"
rc=$?
check "env session id: woken" t '[ "$rc" = 2 ] && grep -q "ACTION acme/widgets#12" "$tmp/stderr"'

# 7. switches and bad input
printf '%s' "$stop_json" | PR_WATCH_HOOKS=0 sh "$hook" 2>"$tmp/stderr"
check "PR_WATCH_HOOKS=0: exit 0" [ $? = 0 ]
printf 'garbage' | env -u CLAUDE_CODE_SESSION_ID sh "$hook" 2>"$tmp/stderr"
check "no session id: exit 0" [ $? = 0 ]

printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
