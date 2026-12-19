#!/bin/sh
# PostToolUse hook (matcher Bash): start or refresh one pr-watch watcher when a Bash command opens, readies,
# labels for automerge or force-pushes a pull request, so watching a PR is not a step the model has to remember.
#
# Triggers (any segment of the command): `gh pr create`, `gh pr ready`, `gh pr edit ... --add-label ...automerge`,
# `git push` with `--force`, `--force-with-lease`, `--force-if-includes` or `-f`. The PR comes from, in order: a
# PR URL or `owner/repo#N` in the tool's stdout, a PR URL or number in the command, the branch named in a
# `git push <remote> <refspec>`, or the current branch of the command's directory (`cd <dir> &&`, `git -C <dir>`,
# else the hook's `cwd`).
#
# It runs `scripts/pr-watch start --session <session_id> ...` detached and returns at once: pr-watch takes a lock
# under $XDG_STATE_HOME/pr-watch, so a second trigger for the same repo and PR refreshes the running watcher
# (adds this session to it) instead of starting another. Prints one PostToolUse additionalContext line saying
# what it did; prints nothing for any other command. Always exits 0. Fail-open: no jq, bad JSON, no trigger means
# silence. Set PR_WATCH_HOOKS=0 to turn the PR-watch hooks off.
# Portable: POSIX sh, GNU or BSD userland.
set -u
[ "${PR_WATCH_HOOKS:-1}" = 0 ] && exit 0
command -v jq >/dev/null 2>&1 || exit 0

here=$(cd "$(dirname "$0")" && pwd)
prw=${PR_WATCH_BIN:-$here/../scripts/pr-watch}
[ -x "$prw" ] || exit 0

input=$(cat 2>/dev/null || true)
[ -n "$input" ] || exit 0
cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
[ -n "$cmd" ] || exit 0
out=$(printf '%s' "$input" | jq -r '.tool_response | if type == "object" then ((.stdout // "") + "\n" + (.stderr // "")) else tostring end' 2>/dev/null) || out=
session=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
[ -n "$session" ] || session=${CLAUDE_CODE_SESSION_ID:-}
[ -n "$session" ] || exit 0
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
[ -n "$cwd" ] && [ -d "$cwd" ] || cwd=$PWD

# One line per shell segment, so a trigger in one segment does not borrow words from another.
segs=$(printf '%s\n' "$cmd" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')

kind=
seg=
while IFS= read -r s; do
  if printf '%s\n' "$s" | grep -Eq '(^|[[:space:](])gh[[:space:]]+pr[[:space:]]+create([[:space:]]|$)'; then
    kind=create seg=$s
  elif printf '%s\n' "$s" | grep -Eq '(^|[[:space:](])gh[[:space:]]+pr[[:space:]]+ready([[:space:]]|$)' &&
    ! printf '%s\n' "$s" | grep -Eq '[[:space:]](--undo)([[:space:]]|$)'; then
    kind=ready seg=$s
  elif printf '%s\n' "$s" | grep -Eq '(^|[[:space:](])gh[[:space:]]+pr[[:space:]]+edit([[:space:]]|$)' &&
    printf '%s\n' "$s" | grep -Eq -- '--add-label([[:space:]]+|=)["'\'']?[^[:space:]]*automerge'; then
    kind=label seg=$s
  elif printf '%s\n' "$s" | grep -Eq '(^|[[:space:](])git([[:space:]]+-[Cc][[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]]|$)' &&
    printf '%s\n' "$s" | grep -Eq -- '[[:space:]](--force|--force-with-lease|--force-if-includes)(=[^[:space:]]*)?([[:space:]]|$)|[[:space:]]-f([[:space:]]|$)'; then
    kind=push seg=$s
  fi
  [ -n "$kind" ] && break
done <<EOF
$segs
EOF
[ -n "$kind" ] || exit 0

# unquote <word>: strip one pair of surrounding quotes and expand a leading ~/.
unquote() {
  w=$1
  case $w in \"*\") w=${w#\"} w=${w%\"} ;; \'*\') w=${w#\'} w=${w%\'} ;; esac
  # shellcheck disable=SC2088 # matching a literal ~ on purpose, to expand it ourselves
  case $w in "~/"*) w=$HOME/${w#"~/"} ;; "~") w=$HOME ;; esac
  printf '%s' "$w"
}
resolve() { case $1 in /*) printf '%s' "$1" ;; *) printf '%s/%s' "$2" "$1" ;; esac; }

dir=$cwd
lead_cd=$(printf '%s\n' "$cmd" | sed -n '1s/^[[:space:]]*cd[[:space:]]\{1,\}\([^[:space:];&|]\{1,\}\).*/\1/p')
[ -n "$lead_cd" ] && dir=$(resolve "$(unquote "$lead_cd")" "$dir")
git_c=$(printf '%s\n' "$seg" | sed -n 's/.*git[[:space:]]\{1,\}-C[[:space:]]\{1,\}\([^[:space:];&|]\{1,\}\).*/\1/p' | head -n 1)
[ -n "$git_c" ] && dir=$(resolve "$(unquote "$git_c")" "$dir")
[ -d "$dir" ] || dir=$cwd

set -- --session "$session" --dir "$dir"
repo=$(printf '%s\n' "$seg" | sed -n -e 's/.*[[:space:]]-R[[:space:]]\{1,\}\([^[:space:]]\{1,\}\).*/\1/p' -e 's/.*[[:space:]]--repo[[:space:]=]\{1,\}\([^[:space:]]\{1,\}\).*/\1/p' | head -n 1)
repo=$(unquote "$repo")
target=

# 1. The tool's output: gh prints the PR URL (create, edit) or owner/repo#N (ready).
url=$(printf '%s\n' "$out" | grep -Eo 'https://github\.com/[^/[:space:]]+/[^/[:space:]]+/pull/[0-9]+' | tail -n 1)
if [ -z "$url" ] && [ "$kind" != push ]; then
  ref=$(printf '%s\n' "$out" | grep -Eo '[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9._-]+#[0-9]+' | tail -n 1)
  [ -n "$ref" ] && url="https://github.com/${ref%%#*}/pull/${ref##*#}"
fi
# 2. A URL or a number in the command itself.
[ -n "$url" ] || url=$(printf '%s\n' "$seg" | grep -Eo 'https://github\.com/[^/[:space:]]+/[^/[:space:]]+/pull/[0-9]+' | tail -n 1)
if [ -n "$url" ]; then
  set -- "$@" "$url"
  target=$(printf '%s' "$url" | sed 's#https://github.com/\(.*\)/pull/\(.*\)#\1\#\2#')
elif [ "$kind" = ready ] || [ "$kind" = label ]; then
  # The first bare number (or #number) after `gh pr ready|edit`.
  n=$(printf '%s\n' "$seg" | sed 's/.*gh[[:space:]]\{1,\}pr[[:space:]]\{1,\}[a-z]\{1,\}//' | tr -s '[:space:]' '\n' | sed -n 's/^#\{0,1\}\([0-9]\{1,\}\)$/\1/p' | head -n 1)
  if [ -n "$n" ]; then
    set -- "$@" ${repo:+-R "$repo"} "$n"
    target="${repo:+$repo}#$n"
  else
    set -- "$@" ${repo:+-R "$repo"} --current
    target="the PR of the current branch in $dir"
  fi
elif [ "$kind" = push ]; then
  # 3. git push [opts] <remote> <refspec>: the second positional word names the branch.
  words=$(printf '%s\n' "$seg" | sed 's/.*[[:space:]]push\([[:space:]].*\)\{0,1\}$/\1/')
  pos=0 branch=
  for w in $words; do
    case $w in -*) continue ;; esac
    pos=$((pos + 1))
    if [ "$pos" = 2 ]; then
      w=$(unquote "$w")
      w=${w#+}
      case $w in *:*) w=${w#*:} ;; esac
      w=${w#refs/heads/}
      branch=$w
      break
    fi
  done
  if [ -n "$branch" ] && [ "$branch" != HEAD ]; then
    set -- "$@" --branch "$branch"
    target="the PR of branch $branch"
  else
    set -- "$@" --current
    target="the PR of the current branch in $dir"
  fi
else
  exit 0 # gh pr create without a PR URL in its output: nothing was created
fi

state=${PR_WATCH_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/pr-watch}
mkdir -p "$state" 2>/dev/null || exit 0
if command -v setsid >/dev/null 2>&1; then
  setsid "$prw" start "$@" </dev/null >>"$state/hook.log" 2>&1 &
else
  nohup "$prw" start "$@" </dev/null >>"$state/hook.log" 2>&1 &
fi

msg="pr-watch (agent-harness hook): watching $target (after: $kind). One watcher per PR, started or refreshed with no action from you. A CI failure, a merge-queue drop, a close or the merge wakes this session; the PR is not merged until that MERGED event arrives, so do not report it merged before. Status: \"$prw\" list --session $session"
jq -n --arg c "$msg" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}' 2>/dev/null
exit 0
