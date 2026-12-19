#!/bin/sh
# Behaviour tests for hooks/pr-watch-start.sh (PostToolUse, Bash): which commands start a watcher, with which
# arguments, and that repeated triggers leave exactly one watcher per repo and PR.
#   sh tests/pr-watch-start.sh        (needs jq, bash; run by scripts/validate-skills.sh)
set -u
here=$(cd "$(dirname "$0")" && pwd)
hook="$here/../hooks/pr-watch-start.sh"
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
until_true() { t=$1; shift; while [ "$t" -gt 0 ]; do "$@" && return 0; sleep 0.1; t=$((t - 1)); done; "$@"; }

export PR_WATCH_STATE_DIR="$tmp/state"
# A recorder in place of scripts/pr-watch: writes its arguments, one per line, to $tmp/args.
cat >"$tmp/recorder" <<EOF
#!/bin/sh
printf '%s\n' "\$@" >"$tmp/args.tmp" && mv "$tmp/args.tmp" "$tmp/args"
EOF
chmod +x "$tmp/recorder"

# payload <command> <stdout> [cwd]: a PostToolUse JSON for a Bash call.
payload() {
  jq -n --arg c "$1" --arg o "$2" --arg d "${3:-$tmp}" \
    '{session_id: "sess-1", cwd: $d, hook_event_name: "PostToolUse", tool_name: "Bash",
      tool_input: {command: $c}, tool_response: {stdout: $o, stderr: "", interrupted: false}}'
}
# fire <command> <stdout> [cwd]: run the hook with the recorder; stdout is the hook's output.
fire() {
  rm -f "$tmp/args"
  payload "$@" | PR_WATCH_BIN="$tmp/recorder" sh "$hook"
}
args() { until_true 30 test -f "$tmp/args" && tr '\n' ' ' <"$tmp/args"; }
silent_case() { # name command stdout
  out=$(fire "$2" "$3")
  sleep 0.3
  if [ -z "$out" ] && [ ! -f "$tmp/args" ]; then ok "$1"; else bad "$1"; fi
}

# 1. gh pr create: the URL from stdout
out=$(fire 'gh pr create --title "x" --body "y"' 'https://github.com/acme/widgets/pull/12')
pto() { printf '%s' "$1" | jq -e '.hookSpecificOutput.hookEventName == "PostToolUse" and (.hookSpecificOutput.additionalContext | type == "string")' >/dev/null; }
check "create: additionalContext JSON" pto "$out"
check "create: names the PR" has "$out" 'watching acme/widgets#12 (after: create)'
check "create: start args" [ "$(args)" = "start --session sess-1 --dir $tmp https://github.com/acme/widgets/pull/12 " ]

# 2. gh pr ready: owner/repo#N from stdout
fire 'gh pr ready 12' '✓ Pull request acme/widgets#12 is marked as "ready for review"' >/dev/null
check "ready: URL from owner/repo#N" [ "$(args)" = "start --session sess-1 --dir $tmp https://github.com/acme/widgets/pull/12 " ]
fire 'gh pr ready' '' >/dev/null
check "ready without output or number: current branch" [ "$(args)" = "start --session sess-1 --dir $tmp --current " ]

# 3. gh pr edit --add-label automerge
fire 'gh pr edit 12 --add-label automerge' 'https://github.com/acme/widgets/pull/12' >/dev/null
check "label: URL from stdout" [ "$(args)" = "start --session sess-1 --dir $tmp https://github.com/acme/widgets/pull/12 " ]
fire 'gh pr edit --add-label "bug,automerge" -R acme/widgets 34' '' >/dev/null
check "label: number and -R from the command" [ "$(args)" = "start --session sess-1 --dir $tmp -R acme/widgets 34 " ]
fire 'gh pr edit 34 --add-label=automerge --repo acme/widgets' '' >/dev/null
check "label: --add-label= and --repo" [ "$(args)" = "start --session sess-1 --dir $tmp -R acme/widgets 34 " ]
silent_case "label: other label is ignored" 'gh pr edit 12 --add-label bug' 'https://github.com/acme/widgets/pull/12'

# 4. git push --force*
fire 'git push --force-with-lease origin feat/x' 'Everything up-to-date' >/dev/null
check "push: --force-with-lease with a branch" [ "$(args)" = "start --session sess-1 --dir $tmp --branch feat/x " ]
fire 'git push -f origin +HEAD:refs/heads/feat/y' '' >/dev/null
check "push: -f with a refspec" [ "$(args)" = "start --session sess-1 --dir $tmp --branch feat/y " ]
mkdir -p "$tmp/repo"
fire "cd $tmp/repo && git push --force" '' >/dev/null
check "push: cd dir, current branch" [ "$(args)" = "start --session sess-1 --dir $tmp/repo --current " ]
fire "git -C $tmp/repo push --force-with-lease" '' >/dev/null
check "push: git -C dir" [ "$(args)" = "start --session sess-1 --dir $tmp/repo --current " ]
silent_case "push: plain push is ignored" 'git push origin feat/x' ''
silent_case "push: --force in another segment is ignored" 'git push origin x && echo --force' ''

# 5. not triggers
silent_case "unrelated command" 'ls -la' ''
silent_case "gh pr create that printed no URL" 'gh pr create --title x' 'aborted'
silent_case "gh pr ready --undo" 'gh pr ready 12 --undo' 'acme/widgets#12 converted to draft'
silent_case "gh pr view" 'gh pr view 12' 'https://github.com/acme/widgets/pull/12'
out=$(payload 'gh pr create' 'https://github.com/acme/widgets/pull/12' | PR_WATCH_HOOKS=0 PR_WATCH_BIN="$tmp/recorder" sh "$hook")
check "PR_WATCH_HOOKS=0: silent" [ -z "$out" ]
out=$(printf 'not json' | PR_WATCH_BIN="$tmp/recorder" sh "$hook")
check "bad JSON: silent, exit 0" [ -z "$out" ]
out=$(printf '' | PR_WATCH_BIN="$tmp/recorder" sh "$hook")
check "empty stdin: silent, exit 0" [ -z "$out" ]

# 6. end to end with the real scripts/pr-watch and a fake gh: repeated triggers, exactly one watcher
export FAKE_GH="$tmp/gh" PATH="$here/fixtures/fake-gh:$PATH" PR_WATCH_INTERVAL=0.2
mkdir -p "$FAKE_GH"
mkpr "$FAKE_GH/pr-12.json" 12 OPEN abcdef1234567890 false false "$RUNNING"
p=$(payload 'gh pr create --fill' 'https://github.com/acme/widgets/pull/12')
start=$(date +%s)
printf '%s' "$p" | sh "$hook" >/dev/null
end=$(date +%s)
check "e2e: hook returns fast (under 3 s)" [ $((end - start)) -lt 3 ]
for _ in 1 2 3 4; do printf '%s' "$p" | sh "$hook" >/dev/null & done
wait
payload 'gh pr edit 12 --add-label automerge' 'https://github.com/acme/widgets/pull/12' | sh "$hook" >/dev/null
w="$PR_WATCH_STATE_DIR/w/acme_widgets_12"
live() { pid=$(cat "$w/lock/pid" 2>/dev/null) && kill -0 "$pid" 2>/dev/null; }
check "e2e: a watcher is live" until_true 50 live
sleep 1
# Counted by process group: bash forks subshells with the same command line; each watcher leads its own group.
n=$(ps -A -o pgid= -o args= | awk '/pr-watch run --key acme_widgets_12$/ { print $1 }' | sort -u | wc -l | tr -d ' ')
check "e2e: six triggers, exactly one watcher process ($n)" [ "$n" = 1 ]
check "e2e: session subscribed once" [ "$(grep -c '^sess-1$' "$w/sessions")" = 1 ]

printf '%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
