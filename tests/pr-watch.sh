#!/bin/sh
# Behaviour tests for scripts/pr-watch (the PR watcher the pr-watch-* hooks drive), against a fake `gh`.
#   sh tests/pr-watch.sh        (needs bash, jq; run by scripts/validate-skills.sh)
set -u
here=$(cd "$(dirname "$0")" && pwd)
prw="$here/../scripts/pr-watch"
# shellcheck source=/dev/null # tests/fixtures/fake-gh/pr.sh: mkpr and the GREEN/RED/RUNNING check lists
. "$here/fixtures/fake-gh/pr.sh"
tmp=$(mktemp -d)
pass=0
fail=0
cleanup() {
  cat "$tmp"/state/w/*/lock/pid 2>/dev/null | while read -r p; do kill "$p" 2>/dev/null; done
  rm -rf "$tmp"
}
trap cleanup EXIT

ok() { pass=$((pass + 1)); printf 'ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf 'FAIL %s\n' "$1"; }
check() { name=$1; shift; if "$@"; then ok "$name"; else bad "$name"; fi; }
has() { printf '%s\n' "$1" | grep -q -- "$2"; }
# until_true <tenths> <command...>: retry a check for up to that many tenths of a second.
until_true() { t=$1; shift; while [ "$t" -gt 0 ]; do "$@" && return 0; sleep 0.1; t=$((t - 1)); done; "$@"; }

export FAKE_GH="$tmp/gh" PATH="$here/fixtures/fake-gh:$PATH" PR_WATCH_STATE_DIR="$tmp/state" PR_WATCH_INTERVAL=0.1
mkdir -p "$FAKE_GH"
reset() { rm -rf "$FAKE_GH" "$PR_WATCH_STATE_DIR"; mkdir -p "$FAKE_GH"; }

# 1. foreground: a merged PR reports MERGED and DONE, exit 0
reset
mkpr "$FAKE_GH/pr-5.json" 5 MERGED abcdef1234567890 false false "$GREEN" 0123456789abcdef
out=$(bash "$prw" -R acme/widgets 5 2>&1)
rc=$?
check "merged: exit 0" [ "$rc" = 0 ]
check "merged: MERGED line" has "$out" 'MERGED acme/widgets#5 as 01234567'
check "merged: DONE line" has "$out" 'DONE all watched PRs'

# 2. --exit-on-action on a failing check: CI-FAIL and ACTION, exit 10
reset
mkpr "$FAKE_GH/pr-6.json" 6 OPEN abcdef1234567890 false false "$RED"
out=$(bash "$prw" -R acme/widgets --exit-on-action 6 2>&1)
rc=$?
check "ci fail: exit 10" [ "$rc" = 10 ]
check "ci fail: CI-FAIL names the check" has "$out" 'CI-FAIL acme/widgets#6 at abcdef12: validate'
check "ci fail: ACTION line" has "$out" 'ACTION acme/widgets#6 CI failed'

# 2b. a draft PR still reports a CI failure
reset
mkpr "$FAKE_GH/pr-16.json" 16 OPEN abcdef1234567890 true false "$RED"
out=$(bash "$prw" -R acme/widgets --exit-on-action 16 2>&1)
rc=$?
check "draft ci fail: exit 10" [ "$rc" = 10 ]
check "draft ci fail: CI-FAIL line" has "$out" 'CI-FAIL acme/widgets#16 at abcdef12: validate'

# 2c. a green draft in a merge-queue repo is not enqueued
reset
echo '[{"type":"merge_queue"}]' >"$FAKE_GH/rules.json"
mkpr "$FAKE_GH/pr-17.json" 17 OPEN abcdef1234567890 true false "$GREEN"
(sleep 1 && mkpr "$FAKE_GH/pr-17.json" 17 CLOSED abcdef1234567890 true false "$GREEN") &
bash "$prw" -R acme/widgets 17 >/dev/null 2>&1
check "draft green: never enqueued" sh -c "! grep -q '^pr merge' '$FAKE_GH/calls'"

# 3. merge-queue repo, checks green: detects the queue and enqueues
reset
echo '[{"type":"merge_queue"},{"type":"pull_request"}]' >"$FAKE_GH/rules.json"
mkpr "$FAKE_GH/pr-7.json" 7 OPEN abcdef1234567890 false false "$GREEN"
out=$(FAKE_GH_MERGE_MERGES=1 bash "$prw" -R acme/widgets 7 2>&1)
check "queue: style detected" has "$out" 'STYLE acme/widgets#7 merge queue on main'
check "queue: enqueued on green" has "$out" 'ENQUEUED acme/widgets#7 at abcdef12 (checks green: 1)'
check "queue: gh pr merge --squash --auto called" grep -q '^pr merge 7 -R acme/widgets --squash --auto' "$FAKE_GH/calls"
check "queue: then merged" has "$out" 'MERGED acme/widgets#7'

# 4. no merge queue (label automerge or manual merge): watch only, never calls gh pr merge
reset
echo '[{"type":"pull_request"},{"type":"required_status_checks"}]' >"$FAKE_GH/rules.json"
mkpr "$FAKE_GH/pr-8.json" 8 OPEN abcdef1234567890 false false "$GREEN"
(sleep 1 && mkpr "$FAKE_GH/pr-8.json" 8 MERGED abcdef1234567890 false false "$GREEN" 1111111122222222) &
out=$(bash "$prw" -R acme/widgets 8 2>&1)
check "watch-only: style detected" has "$out" 'STYLE acme/widgets#8 no merge queue on main: watch only'
check "watch-only: no gh pr merge" sh -c "! grep -q '^pr merge' '$FAKE_GH/calls'"
check "watch-only: merged reported" has "$out" 'MERGED acme/widgets#8 as 11111111'
out=$(bash "$prw" -R acme/widgets --enqueue 8 2>&1)
check "--enqueue overrides detection (no STYLE line)" sh -c "! printf '%s' '$out' | grep -q STYLE"

# 5. start is idempotent: two starts, one live watcher, both sessions subscribed
reset
mkpr "$FAKE_GH/pr-9.json" 9 OPEN abcdef1234567890 false false "$RUNNING"
o1=$(bash "$prw" start --session s1 -R acme/widgets 9)
o2=$(bash "$prw" start --session s2 https://github.com/acme/widgets/pull/9)
w="$PR_WATCH_STATE_DIR/w/acme_widgets_9"
check "start: first starts" has "$o1" 'started a watcher for acme/widgets#9'
check "start: second refreshes" has "$o2" 'already watching acme/widgets#9'
pid=$(cat "$w/lock/pid")
check "start: watcher alive" kill -0 "$pid"
# Watcher processes, counted by process group: bash forks subshells with the same command line, and each
# detached watcher leads its own group (setsid).
running() { ps -A -o pgid= -o args= | awk '/pr-watch run --key acme_widgets_9$/ { print $1 }' | sort -u | wc -l | tr -d ' '; }
check "start: exactly one watcher process" [ "$(running)" = 1 ]
check "start: both sessions subscribed" [ "$(sort "$w/sessions" | tr '\n' ' ')" = "s1 s2 " ]
check "list: shows watching" has "$(bash "$prw" list --session s1)" 'acme/widgets#9	watching (pid'

# 6. the detached watcher ends on merge: done file, lock released, not unconfirmed
mkpr "$FAKE_GH/pr-9.json" 9 MERGED abcdef1234567890 false false "$GREEN" 9999999900000000
gone() { [ ! -d "$w/lock" ]; }
check "run: lock released after merge" until_true 50 gone
check "run: done records the merge" grep -q '^MERGED acme/widgets#9 99999999' "$w/done"
check "list --unconfirmed: merged PR not listed" [ -z "$(bash "$prw" list --session s1 --unconfirmed)" ]

# 7. pending and wait deliver wake events once per session
out=$(bash "$prw" pending --session s1)
check "pending: delivers MERGED" has "$out" 'MERGED acme/widgets#9 as 99999999'
check "pending: no WATCH/STYLE noise" sh -c "! printf '%s' '$out' | grep -q 'WATCH\|STYLE'"
check "pending: second call empty" [ -z "$(bash "$prw" pending --session s1)" ]
out=$(bash "$prw" wait --session s2 --timeout 5)
rc=$?
check "wait: exit 0 with the events" [ "$rc" = 0 ]
check "wait: delivers to the other session too" has "$out" 'MERGED acme/widgets#9'
bash "$prw" wait --session s2 --timeout 5 >/dev/null
check "wait: nothing watched, nothing pending -> exit 3" [ $? = 3 ]
bash "$prw" wait --session nobody --timeout 5 >/dev/null
check "wait: unknown session -> exit 3" [ $? = 3 ]

# 8. wait times out (exit 4) and a newer waiter replaces an older one
mkpr "$FAKE_GH/pr-10.json" 10 OPEN abcdef1234567890 false false "$RUNNING"
bash "$prw" start --session s3 -R acme/widgets 10 >/dev/null
PR_WATCH_WAIT_POLL=0.2 bash "$prw" wait --session s3 --timeout 1 >/dev/null
check "wait: timeout -> exit 4" [ $? = 4 ]
PR_WATCH_WAIT_POLL=0.2 bash "$prw" wait --session s3 --timeout 30 >/dev/null &
first=$!
sleep 0.5
PR_WATCH_WAIT_POLL=0.2 bash "$prw" wait --session s3 --timeout 1 >/dev/null
wait "$first"
check "wait: replaced waiter exits (not 0)" [ $? != 0 ]
check "wait: replaced waiter gone" sh -c "! kill -0 $first 2>/dev/null"

# 9. CI failure on a detached watcher is a wake event; a push (new head) is followed
mkpr "$FAKE_GH/pr-10.json" 10 OPEN abcdef1234567890 false false "$RED"
out=$(PR_WATCH_WAIT_POLL=0.2 bash "$prw" wait --session s3 --timeout 10)
check "detached: CI-FAIL wakes" has "$out" 'CI-FAIL acme/widgets#10 at abcdef12: validate'
mkpr "$FAKE_GH/pr-10.json" 10 OPEN 1234567890abcdef false false "$RUNNING"
w10="$PR_WATCH_STATE_DIR/w/acme_widgets_10"
moved() { grep -q 'HEAD acme/widgets#10 moved abcdef12 -> 12345678' "$w10/log"; }
check "detached: new head followed" until_true 50 moved

# 10. stop (promptly, even mid-sleep), and a watcher whose process died is reported as died
out=$(bash "$prw" stop -R acme/widgets 10)
check "stop: stops it" has "$out" 'stopped the watcher for acme/widgets#10'
gone10() { [ ! -d "$w10/lock" ]; }
check "stop: lock released" until_true 50 gone10
mkpr "$FAKE_GH/pr-18.json" 18 OPEN abcdef1234567890 false false "$RUNNING"
PR_WATCH_INTERVAL=30 bash "$prw" start --session s3 -R acme/widgets 18 >/dev/null
w18="$PR_WATCH_STATE_DIR/w/acme_widgets_18"
sleeping() { grep -q 'STYLE acme/widgets#18' "$w18/log"; }
until_true 50 sleeping
bash "$prw" stop -R acme/widgets 18 >/dev/null
gone18() { [ ! -d "$w18/lock" ]; }
check "stop: a watcher in a 30 s sleep ends within 2 s" until_true 20 gone18
check "stop: listed as stopped" has "$(bash "$prw" list --session s3)" 'acme/widgets#10	stopped'
mkdir -p "$PR_WATCH_STATE_DIR/w/acme_widgets_11/lock"
echo acme/widgets >"$PR_WATCH_STATE_DIR/w/acme_widgets_11/repo"
echo 11 >"$PR_WATCH_STATE_DIR/w/acme_widgets_11/pr"
echo s3 >"$PR_WATCH_STATE_DIR/w/acme_widgets_11/sessions"
echo 999999 >"$PR_WATCH_STATE_DIR/w/acme_widgets_11/lock/pid"
touch -t 202001010000 "$PR_WATCH_STATE_DIR/w/acme_widgets_11/lock"
check "died: listed as unconfirmed" has "$(bash "$prw" list --session s3 --unconfirmed)" 'acme/widgets#11	watcher died, merge unconfirmed'
mkpr "$FAKE_GH/pr-11.json" 11 OPEN abcdef1234567890 false false "$RUNNING"
out=$(bash "$prw" start --session s3 -R acme/widgets 11)
check "died: start replaces the stale lock" has "$out" 'started a watcher for acme/widgets#11'
bash "$prw" stop -R acme/widgets 11 >/dev/null

# 11. start resolves --current / --branch through gh pr view, and skips a closed PR
echo '{"number":12,"url":"https://github.com/acme/widgets/pull/12","state":"OPEN"}' >"$FAKE_GH/view-feat-x.json"
mkpr "$FAKE_GH/pr-12.json" 12 OPEN abcdef1234567890 false false "$RUNNING"
out=$(bash "$prw" start --session s4 --branch feat-x)
check "start --branch: resolves the PR" has "$out" 'started a watcher for acme/widgets#12'
bash "$prw" stop -R acme/widgets 12 >/dev/null
echo '{"number":13,"url":"https://github.com/acme/widgets/pull/13","state":"MERGED"}' >"$FAKE_GH/view.json"
out=$(bash "$prw" start --session s4 --current)
check "start --current: merged PR is not watched" has "$out" 'is not open'
rm -f "$FAKE_GH/view.json"
out=$(bash "$prw" start --session s4 --current)
check "start --current: no PR is quiet" has "$out" 'no pull request for the current branch'

# 12. a token that may not read check runs: the overall state decides, the Actions API names the failed jobs
export FAKE_GH_NO_CHECKS=1
reset
mkpr "$FAKE_GH/pr-21.json" 21 OPEN abcdef1234567890 false false "$RED"
rollup "$FAKE_GH/pr-21.json" FAILURE
echo '{"workflow_runs":[{"id":1,"conclusion":"success"},{"id":2,"conclusion":"failure"}]}' >"$FAKE_GH/runs.json"
echo '{"jobs":[{"name":"build","conclusion":"success"},{"name":"unit tests","conclusion":"failure"},{"name":"lint","conclusion":"cancelled"}]}' >"$FAKE_GH/jobs.json"
out=$(bash "$prw" -R acme/widgets --exit-on-action 21 2>&1)
check "no check runs: CI-FAIL names the failed jobs only" has "$out" 'CI-FAIL acme/widgets#21 at abcdef12: unit tests,lint$'
check "no check runs: only the failed run is asked for its jobs" [ "$(grep -c '/jobs?' "$FAKE_GH/calls")" = 1 ]
echo '{"workflow_runs":[{"id":1,"status":"completed","conclusion":"success"},{"id":3,"status":"in_progress","conclusion":null}]}' >"$FAKE_GH/runs.json"
echo '{"jobs":[{"name":"build","status":"in_progress","conclusion":null},{"name":"unit tests","status":"completed","conclusion":"failure"}]}' >"$FAKE_GH/jobs.json"
out=$(bash "$prw" -R acme/widgets --exit-on-action 21 2>&1)
check "no check runs: a job that failed in a run that is still going is named" has "$out" 'CI-FAIL acme/widgets#21 at abcdef12: unit tests$'
rm "$FAKE_GH/runs.json"
out=$(bash "$prw" -R acme/widgets --exit-on-action 21 2>&1)
check "no check runs: a failure without a job is still reported" has "$out" 'CI-FAIL acme/widgets#21 at abcdef12: CI$'
reset
echo '[{"type":"merge_queue"}]' >"$FAKE_GH/rules.json"
mkpr "$FAKE_GH/pr-22.json" 22 OPEN abcdef1234567890 false false "$RUNNING"
rollup "$FAKE_GH/pr-22.json" PENDING
(sleep 1 && mkpr "$FAKE_GH/pr-22.json" 22 CLOSED abcdef1234567890 false false "$RUNNING") &
bash "$prw" -R acme/widgets 22 >/dev/null 2>&1
check "no check runs: pending is not enqueued" sh -c "! grep -q '^pr merge' '$FAKE_GH/calls'"
reset
echo '[{"type":"merge_queue"}]' >"$FAKE_GH/rules.json"
mkpr "$FAKE_GH/pr-23.json" 23 OPEN abcdef1234567890 false false "$GREEN"
rollup "$FAKE_GH/pr-23.json" SUCCESS
out=$(FAKE_GH_MERGE_MERGES=1 bash "$prw" -R acme/widgets 23 2>&1)
check "no check runs: green is enqueued and merged" has "$out" 'MERGED acme/widgets#23'
unset FAKE_GH_NO_CHECKS

# 13. auth: the session's gh only, no env-file sourcing
check "auth: no .envrc or GITHUB_PAT" sh -c "! grep -q 'envrc\|GITHUB_PAT' '$prw'"

printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
