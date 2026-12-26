#!/bin/sh
# Behaviour tests for hooks/sandbox-vm-end.sh and "sandbox-vm stop --session", with a fake systemctl.
set -u
here=$(cd "$(dirname "$0")" && pwd)
hook="$here/../hooks/sandbox-vm-end.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
command -v jq >/dev/null 2>&1 || { echo "note: jq not found; skipping"; exit 0; }
XDG_STATE_HOME="$tmp/state"
export XDG_STATE_HOME
mkdir -p "$tmp/bin"
printf '#!/bin/sh\necho "$*" >>"%s/calls"\n' "$tmp" >"$tmp/bin/systemctl"
chmod +x "$tmp/bin/systemctl"
PATH="$tmp/bin:$PATH"
: >"$tmp/calls"
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else fail=1; echo "FAIL $1: got '$2', want '$3'"; fi; }

echo '{"session_id":"mine"}' | sh "$hook"
check "no state: nothing to do" "$(cat "$tmp/calls")" ""

runs="$XDG_STATE_HOME/agent-harness/sandbox-vm/runs"
mkdir -p "$runs/aaaaaaaa" "$runs/bbbbbbbb"
echo '{"session":"mine"}' >"$runs/aaaaaaaa/meta.json"
echo '{"session":"other"}' >"$runs/bbbbbbbb/meta.json"
echo '{"session_id":"mine"}' | sh "$hook"
check "stops only this session's VM" "$(cat "$tmp/calls")" "--user stop --no-block sandbox-vm-aaaaaaaa.service"
: >"$tmp/calls"
echo '{}' | sh "$hook"
check "no session id: stops nothing" "$(cat "$tmp/calls")" ""
exit $fail
