#!/bin/sh
# Behaviour tests for the gitnexus-no-churn refresh script, against a fake gitnexus.
#   sh tests/gitnexus-refresh.sh [path/to/gitnexus-refresh.sh]
# Run by scripts/validate-skills.sh. Pass a repo's own copy to test that one.
set -u
here=$(cd "$(dirname "$0")" && pwd)
script=${1:-$here/../skills/gitnexus-no-churn/scripts/gitnexus-refresh.sh}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

# The fake answers each count from a file, logs its analyze calls, and `--force` heals the index unless $tmp/broken.
mkdir -p "$tmp/bin" "$tmp/repo/.gitnexus"
cat >"$tmp/bin/gitnexus" <<EOF
#!/bin/sh
case "\$*" in
  *--force*) echo force >>"$tmp/calls"; [ -f "$tmp/broken" ] || echo 0 | tee "$tmp/files" "$tmp/blank" >"$tmp/mismatch" ;;
  analyze*) echo refresh >>"$tmp/calls" ;;
  *"n:File"*) printf '"markdown": "| blank |\\\\n| --- |\\\\n| %s |"\n' "\$(cat "$tmp/files")" ;;
  *"NOT n.id CONTAINS n.name"*) printf '"markdown": "| mismatched |\\\\n| --- |\\\\n| %s |"\n' "\$(cat "$tmp/mismatch")" ;;
  *"n:Function"*) printf '"markdown": "| blank |\\\\n| --- |\\\\n| %s |"\n' "\$(cat "$tmp/blank")" ;;
esac
EOF
chmod +x "$tmp/bin/gitnexus"
git -C "$tmp/repo" init -q
git -C "$tmp/repo" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m x
echo '{"lastCommit": "0000"}' >"$tmp/repo/.gitnexus/gitnexus.json"
log="$tmp/repo/.gitnexus/refresh.log"

# run <files> <blank> <mismatch>: the calls the script made, on one line. The script works detached, so wait for it.
run() {
  echo "$1" >"$tmp/files"
  echo "$2" >"$tmp/blank"
  echo "$3" >"$tmp/mismatch"
  rm -f "$tmp/calls" "$log"
  (cd "$tmp/repo" && PATH="$tmp/bin:$PATH" GITNEXUS_HOOK=1 sh "$script")
  last=
  same=0
  n=0
  while [ "$same" -lt 5 ] && [ "$n" -lt 100 ]; do
    now=$(cat "$log" "$tmp/calls" 2>/dev/null)
    if [ -n "$now" ] && [ "$now" = "$last" ]; then same=$((same + 1)); else same=0; fi
    last=$now
    n=$((n + 1))
    sleep 0.1
  done
  tr '\n' ' ' <"$tmp/calls"
}
expect() { # name, got, want
  if [ "$2" = "$3" ]; then echo "ok   $1"; else
    fail=1
    echo "FAIL $1: got '$2', want '$3'"
  fi
}
logged() { if grep -q "$1" "$log"; then echo yes; else echo no; fi; }

expect "a healthy index is not rebuilt" "$(run 0 0 0)" "refresh "
expect "the counts are in refresh.log" "$(logged 'Function ids without their name=0')" yes
expect "blank File rows rebuild" "$(run 3382 0 0)" "refresh force "
expect "blank Function rows rebuild" "$(run 0 7 0)" "refresh force "
expect "names paired with other ids rebuild" "$(run 0 0 997)" "refresh force "
expect "the damage is in refresh.log" "$(logged 'Function ids without their name=997')" yes
expect "a rebuild that worked is not called damaged" "$(logged 'still damaged')" no
touch "$tmp/broken"
expect "a rebuild that did not help runs once" "$(run 0 0 5)" "refresh force "
expect "and says so" "$(logged 'still damaged')" yes
exit $fail
