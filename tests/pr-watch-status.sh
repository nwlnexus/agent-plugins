#!/bin/sh
# shellcheck disable=SC2016,SC2034 # t() evaluates single-quoted tests that read $rc later
# Behaviour tests for hooks/pr-watch-status.sh (Stop, SessionEnd, UserPromptSubmit, SessionStart).
#   sh tests/pr-watch-status.sh        (needs bash, jq; run by scripts/validate-skills.sh)
set -u
here=$(cd "$(dirname "$0")" && pwd)
hook="$here/../hooks/pr-watch-status.sh"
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
jqe() { printf '%s' "$1" | jq -e "$2" >/dev/null 2>&1; }

export PR_WATCH_STATE_DIR="$tmp/state" PATH="$here/fixtures/fake-gh:$PATH" FAKE_GH="$tmp/gh"
mkdir -p "$FAKE_GH"
j='{"session_id":"sess-1"}'
run() { printf '%s' "$j" | sh "$hook" "$1" 2>"$tmp/stderr"; }

# 1. nothing watched: every event silent
for e in Stop SessionEnd UserPromptSubmit SessionStart; do
  out=$(run "$e")
  rc=$?
  check "nothing watched: $e silent, exit 0" t '[ -z "$out" ] && [ "$rc" = 0 ] && [ ! -s "$tmp/stderr" ]'
done

# Watcher records: #12 live, #13 merged, #14 died (lock, dead pid), #15 stopped at the lifetime limit.
rec() { # n
  w="$PR_WATCH_STATE_DIR/w/acme_widgets_$1"
  mkdir -p "$w"
  echo acme/widgets >"$w/repo"; echo "$1" >"$w/pr"; echo sess-1 >"$w/sessions"; : >"$w/log"
}
rec 12; sleep 60 & sleeper=$!
mkdir -p "$PR_WATCH_STATE_DIR/w/acme_widgets_12/lock"; echo "$sleeper" >"$PR_WATCH_STATE_DIR/w/acme_widgets_12/lock/pid"
rec 13; echo 'MERGED acme/widgets#13 aaaaaaaa' >"$PR_WATCH_STATE_DIR/w/acme_widgets_13/done"
rec 14; mkdir -p "$PR_WATCH_STATE_DIR/w/acme_widgets_14/lock"; echo 999999 >"$PR_WATCH_STATE_DIR/w/acme_widgets_14/lock/pid"
touch -t 202001010000 "$PR_WATCH_STATE_DIR/w/acme_widgets_14/lock"
rec 15; echo 'STOPPED acme/widgets#15 at the lifetime limit' >"$PR_WATCH_STATE_DIR/w/acme_widgets_15/done"

# 2. Stop: systemMessage with the unconfirmed PRs only, no decision
out=$(run Stop)
check "Stop: systemMessage JSON" jqe "$out" '.systemMessage | startswith("pr-watch: not merged yet:")'
check "Stop: live PR listed" has "$out" 'acme/widgets#12 (watching (pid'
check "Stop: died PR listed" has "$out" 'acme/widgets#14 (watcher died, merge unconfirmed)'
check "Stop: stopped PR listed" has "$out" 'acme/widgets#15 (stopped)'
check "Stop: merged PR not listed" sh -c "! printf '%s' '$(printf '%s' "$out" | tr -d "'")' | grep -q '#13'"
check "Stop: never blocks or continues" jqe "$out" '(has("decision") or has("continue") or has("hookSpecificOutput")) | not'

# 3. SessionEnd: the list on stderr, exit 2
out=$(run SessionEnd)
rc=$?
check "SessionEnd: exit 2" [ "$rc" = 2 ]
check "SessionEnd: list on stderr" grep -q 'not merged yet: .*acme/widgets#12' "$tmp/stderr"
check "SessionEnd: stdout empty" [ -z "$out" ]

# 4. UserPromptSubmit: undelivered wake events once; SessionStart adds the unconfirmed list
mkdir -p "$PR_WATCH_STATE_DIR/s/sess-1"
echo 0 >"$PR_WATCH_STATE_DIR/s/sess-1/acme_widgets_12"
printf '%s\n' '2026-12-19 10:00:00 WATCH acme/widgets#12 (pid 1)' '2026-12-19 10:05:00 CI-FAIL acme/widgets#12 at bbbbbbbb: validate' >"$PR_WATCH_STATE_DIR/w/acme_widgets_12/log"
out=$(run UserPromptSubmit)
check "UserPromptSubmit: additionalContext" jqe "$out" '.hookSpecificOutput.hookEventName == "UserPromptSubmit"'
check "UserPromptSubmit: carries the event" has "$out" 'CI-FAIL acme/widgets#12 at bbbbbbbb: validate'
check "UserPromptSubmit: no WATCH noise" sh -c "! printf '%s' '$(printf '%s' "$out" | tr -d "'")' | grep -q WATCH"
out=$(run UserPromptSubmit)
check "UserPromptSubmit: delivered once" [ -z "$out" ]
out=$(run SessionStart)
check "SessionStart: lists unconfirmed PRs" jqe "$out" '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | contains("acme/widgets#12"))'

# 5. other session, switch off, bad input
out=$(printf '{"session_id":"other"}' | sh "$hook" Stop)
check "other session: silent" [ -z "$out" ]
out=$(printf '%s' "$j" | PR_WATCH_HOOKS=0 sh "$hook" Stop)
check "PR_WATCH_HOOKS=0: silent" [ -z "$out" ]
out=$(printf 'garbage' | env -u CLAUDE_CODE_SESSION_ID sh "$hook" Stop)
rc=$?
check "bad JSON: silent, exit 0" t '[ "$rc" = 0 ] && [ -z "$out" ]'

printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
