#!/bin/sh
# Tests for bin/sandbox-vm. Without KVM only the argument checks run. SANDBOX_VM_LIVE=1 also boots real VMs
# (at most two at a time, about a minute; needs the base image: sandbox-vm prepare).
# shellcheck disable=SC2016 # guest commands are literal on purpose
set -u
here=$(cd "$(dirname "$0")" && pwd)
vm="$here/../bin/sandbox-vm"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { fail=1; echo "FAIL $1"; }
check() { n=$1; shift; if "$@" >"$tmp/out" 2>&1; then ok "$n"; else bad "$n: $(tail -n 2 "$tmp/out")"; fi; }
refused() { n=$1; want=$2; shift 2; if "$@" >"$tmp/out" 2>&1; then bad "$n: not refused"; elif grep -q -- "$want" "$tmp/out"; then ok "$n"; else bad "$n: $(tail -n 2 "$tmp/out")"; fi; }

refused "no arguments: usage" "sandbox-vm run" "$vm"
refused "an id cannot be a path" "not a VM id" "$vm" stop ../../x
refused "run needs a script" "no such script" "$vm" run "$tmp/none.sh"
refused "--net needs a reason" "needs a reason" "$vm" start --net ""

if [ "${SANDBOX_VM_LIVE:-0}" != 1 ]; then echo "note: live tests skipped (SANDBOX_VM_LIVE=1)"; exit $fail; fi

runs="${XDG_STATE_HOME:-$HOME/.local/state}/agent-harness/sandbox-vm/runs"
log="$runs/../log.jsonl"
CLAUDE_CODE_SESSION_ID="test-$$"
export CLAUDE_CODE_SESSION_ID
echo keep >"$tmp/victim"
echo payload >"$tmp/with.txt"
cat >"$tmp/try.sh" <<'S'
#!/bin/bash
set -e
[ "$(cat with.txt)" = payload ]
[ "$1" = "two words" ]
[ "$(sudo id -u)" = 0 ]
sudo rm -rf /etc/machine-id "$2"
[ ! -e /etc/machine-id ]
if timeout 5 bash -c 'exec 3<>/dev/tcp/1.1.1.1/443' 2>/dev/null; then echo "network is on"; exit 9; fi
if timeout 5 bash -c 'exec 3<>/dev/tcp/10.0.2.2/22' 2>/dev/null; then echo "host is reachable"; exit 8; fi
exit 7
S
host_id=$(cat /etc/machine-id)
t0=$(date +%s)
"$vm" run --with "$tmp/with.txt" "$tmp/try.sh" "two words" "$tmp/victim" >"$tmp/out" 2>&1
rc=$?
id=$(sed -n 's/.*in VM \([a-z0-9]*\)$/\1/p' "$tmp/out")
echo "note: run took $(($(date +%s) - t0)) s"
if [ $rc = 7 ]; then ok "run: root inside, no network, exit code passed on"; else bad "run: rc $rc: $(tail -n 3 "$tmp/out")"; fi
check "host file untouched" test "$(cat "$tmp/victim")" = keep
check "host machine-id untouched" test "$(cat /etc/machine-id)" = "$host_id"
check "run: VM directory is gone" test -n "$id" -a ! -e "$runs/$id"

# A VM with a short life whose session is gone, and one with network that belongs to this session, side by side.
(CLAUDE_CODE_SESSION_ID=gone SANDBOX_VM_TTL=75 "$vm" start >"$tmp/short" 2>/dev/null) &
"$vm" start --net "test of --net" >"$tmp/net" 2>/dev/null
wait
short=$(cat "$tmp/short"); net=$(cat "$tmp/net")
refused "over the limit is refused" "already running" env SANDBOX_VM_MAX=1 "$vm" start
refused "short of memory is refused" "must stay free" env SANDBOX_VM_MAX=99 SANDBOX_VM_RESERVE=99999999 "$vm" start
check "--net gives network" "$vm" exec "$net" 'timeout 10 bash -c "exec 3<>/dev/tcp/1.1.1.1/443"'
check "--net reason is logged" grep -q "\"id\":\"$net\".*test of --net" "$log"
python3 -m http.server 0 --bind 127.0.0.1 --directory "$tmp" >"$tmp/http" 2>&1 &
http=$!
sleep 1
port=$(ss -ltnp | sed -n "s/.*127\.0\.0\.1:\([0-9]*\) .*pid=$http,.*/\1/p" | head -n 1)
check "test server answers on the host" curl -fsS -m 5 -o /dev/null "http://127.0.0.1:$port/with.txt"
check "--net resolves names" "$vm" exec "$net" 'timeout 10 getent ahostsv4 example.com'
for a in 10.0.2.2 10.0.2.3 127.0.0.1; do
  if "$vm" exec "$net" "curl -fsS -m 3 http://$a:$port/with.txt" >/dev/null 2>&1; then bad "--net reaches host loopback through $a"; else ok "--net does not reach host loopback through $a"; fi
done
kill "$http"
refused "another session cannot stop it" "belongs to session" env CLAUDE_CODE_SESSION_ID=other "$vm" stop "$net"
refused "no service manager: sweep refuses" "not reachable" env -u XDG_RUNTIME_DIR -u DBUS_SESSION_BUS_ADDRESS "$vm" sweep
mkdir -p "$runs/00000000"
check "sweep runs" "$vm" sweep
check "sweep removes a leftover" test ! -e "$runs/00000000"
check "sweep keeps a running VM" test -d "$runs/$net"
echo "{\"session_id\":\"$CLAUDE_CODE_SESSION_ID\"}" | sh "$here/../hooks/sandbox-vm-end.sh"
printf 'cat; sleep 50\n' >"$tmp/long.sh"
echo piped | CLAUDE_CODE_SESSION_ID=longrun "$vm" run "$tmp/long.sh" >"$tmp/longout" 2>/dev/null &
i=0
while ! grep -q piped "$tmp/longout" && [ $i -lt 30 ]; do sleep 1; i=$((i + 1)); done
check "run passes standard input on" grep -q piped "$tmp/longout"
long=$(basename "$(dirname "$(grep -l '"longrun"' "$runs"/*/meta.json | head -n 1)")")
pkill -TERM -f "sandbox-vm run $tmp/long.sh"
t0=$(date +%s)
i=0
while [ -e "$runs/$long" ] && [ $i -lt 20 ]; do sleep 1; i=$((i + 1)); done
check "a stopped run deletes its VM at once" test $(($(date +%s) - t0)) -lt 15 -a ! -e "$runs/$long"
CLAUDE_CODE_SESSION_ID=interrupted "$vm" start >"$tmp/int" 2>&1 &
pid=$!
sleep 3
int=$(basename "$(dirname "$(grep -l '"interrupted"' "$runs"/*/meta.json | head -n 1)")")
kill -TERM "$pid"
# shellcheck disable=SC2329 # called through check
gone() { i=0; while [ -e "$runs/$1" ] && [ "$i" -lt 60 ]; do sleep 1; i=$((i + 1)); done; [ -n "$1" ] && [ ! -e "$runs/$1" ]; }
check "session end deletes its VM" gone "$net"
check "another session's VM is left alone" test -n "$short" -a -d "$runs/$short"
check "an interrupted start leaves nothing" gone "$int"
check "time limit deletes an abandoned VM" gone "$short"
exit $fail
