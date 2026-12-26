#!/bin/sh
# Behaviour tests for hooks/sudo-guard.sh. No command below is ever run: each is only text given to the hook.
#   sh tests/sudo-guard.sh        (needs jq; run by scripts/validate-skills.sh)
# shellcheck disable=SC2016 # the commands are literal on purpose
set -u
here=$(cd "$(dirname "$0")" && pwd)
hook="$here/../hooks/sudo-guard.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
command -v jq >/dev/null 2>&1 || { echo "note: jq not found; skipping"; exit 0; }
XDG_CONFIG_HOME="$tmp/config"
export XDG_CONFIG_HOME

run() { jq -nc --arg c "$1" '{hook_event_name: "PreToolUse", tool_name: "Bash", agent_id: "a1", tool_input: {command: $c}}' | sh "$hook"; }
denied() { printf '%s' "$1" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1; }
refuse() { if denied "$(run "$1")"; then echo "ok   refused: $1"; else fail=1; echo "FAIL not refused: $1"; fi; }
allow() { out=$(run "$1"); if [ -z "$out" ]; then echo "ok   allowed: $1"; else fail=1; echo "FAIL refused: $1"; fi; }

allow 'sudo rm x' # no marker file: off

mkdir -p "$tmp/config/agent-harness"
echo 'Use the fleet tool here.' >"$tmp/config/agent-harness/sudo-guard"

refuse 'sudo rm x'
refuse 'sudo -n true'
refuse '/usr/bin/sudo ls'
refuse 'cd /tmp && sudo rm x'
refuse 'true; sudo rm x'
refuse 'echo a | sudo tee /etc/x'
refuse 'FOO=1 sudo rm x'
refuse 'env FOO=1 sudo rm x'
refuse 'timeout 5 sudo rm x'
refuse 'if true; then sudo rm x; fi'
refuse '(sudo rm x)'
refuse 'x=$(sudo cat /etc/shadow)'
refuse 'echo "a $(sudo id) b"'
refuse 'echo `sudo id`'
refuse 'bash -c "sudo rm x"'
refuse "zsh -ic 'cd /; sudo rm x'"
refuse 'eval sudo rm x'
refuse 'find . -name x -exec sudo rm {} \;'
refuse 'ls | xargs sudo rm'
refuse 'ls 2>/dev/null; sudo id'
refuse 'su - root'
refuse 'pkexec ls'
refuse 'bash <<EOF
sudo rm x
EOF'
refuse 'cat <<EOF
text
EOF
sudo rm x'
refuse 'echo hi
sudo rm x'

refuse 'env -u FOO sudo id'
refuse 'timeout -s KILL 5 sudo id'
refuse 'timeout --signal KILL "$T" sudo id'
refuse 'xargs -I {} sudo ls {}'
refuse 'nice -n 10 sudo id'
refuse 'watch sudo id'
refuse 'watch -n 5 "sudo id"'
refuse 'flock /tmp/l sudo id'
refuse 'flock /tmp/l -c "sudo id"'
refuse 'script -qc "sudo id" /dev/null'
refuse 'case $x in a) sudo id ;; esac'
refuse 'case $x in a) ls ;; b|c) echo; sudo id ;; esac'
refuse 'case $x in a) ls ;; esac; sudo id'
refuse '[[ -f x ]] && sudo id'
refuse 'a=(x y); sudo id'
refuse 'x=$(cat <<EOF
1) text
EOF
); sudo id'

refuse '(( x = 1 << 2 ))
sudo id'
refuse '((x=1<<2)); sudo id'
refuse '((sudo id) || true)'
refuse '((cd /tmp; sudo id); ls)'
refuse 'script -q /dev/null -c "sudo id"'
refuse 'bash --rcfile f -c "sudo id"'
refuse 'bash -o pipefail -c "sudo id"'

allow 'bash x.sh -c sudo'
allow 'ls -la'
allow 'command -v sudo'
allow 'ls -l $(command -v sudo)'
allow 'tools=(sudo jq)'
allow 'case $x in sudo) echo a ;; su|doas) echo b ;; esac'
allow 'case $x in
  (sudo) echo a ;;
  su) echo b ;;
esac'
allow '[[ $a =~ ^(sudo|su)$ ]]'
allow 'timeout 5 grep sudo file'
allow 'xargs -I {} grep sudo {}'
allow 'git commit -m "$(cat <<'"'EOF'"'
1) refuse `sudo id` (and su)
sudo is refused
EOF
)"'
allow 'grep -rn sudo docs'
allow 'git commit -m "docs: explain sudo; sudo rm is refused"'
allow 'echo sudo'
allow 'man sudo'
allow 'ls # sudo rm x'
allow 'ssh host "sudo systemctl status x"'
allow 'ssh host sudo id'
allow 'sandbox-vm exec abcd1234 sudo rm -rf /etc'
allow 'cat > f.sh <<EOF
sudo rm x
EOF'
allow 'gh issue comment 1 --body "run: sudo id"'
allow 'cat sudo.txt > sudo'
allow 'npm run submit && echo result'

# Speed: this runs before every Bash call. 100 KB of non-ASCII text must stay far below the 5 s timeout.
big=$(awk 'BEGIN { for (i = 0; i < 4000; i++) print "zeile \303\251\303\251 \047x\047 mit sudo text" }')
t0=$(date +%s)
allow_quiet=$(run "cat >f <<EOF
$big
EOF")
refuse_quiet=$(run "cat >f <<EOF
$big
EOF
sudo id")
t=$(($(date +%s) - t0))
if [ -z "$allow_quiet" ] && denied "$refuse_quiet" && [ $t -le 3 ]; then echo "ok   100 KB commands in $t s"; else fail=1; echo "FAIL 100 KB commands: $t s"; fi

case $(run 'sudo id') in *'Use the fleet tool here.'*) echo "ok   host note is in the refusal" ;; *) fail=1; echo "FAIL host note missing" ;; esac
if [ -z "$(echo 'not json' | sh "$hook")" ]; then echo "ok   silent on bad input"; else fail=1; echo "FAIL bad input"; fi
exit $fail
