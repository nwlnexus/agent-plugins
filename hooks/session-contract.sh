#!/bin/sh
# SessionStart and SubagentStart hook (agent-harness plugin): injects the session contract as context. A
# CLAUDE.md inside a plugin is not loaded, so the contract is delivered this way. The main session gets
# fragments/session-contract.md; a subagent gets the shorter fragments/subagent-contract.md (a subset of the
# session contract), or the session contract when that file is missing. Prints the fragment body (frontmatter
# stripped) as additionalContext for the event named by $1 (SessionStart or SubagentStart; default and fallback
# SessionStart).
# Always exits 0.
set -u
case "${1:-}" in
  SubagentStart) event=SubagentStart ;;
  *) event=SessionStart ;;
esac
root=${CLAUDE_PLUGIN_ROOT:-$(dirname "$0")/..}
fragment="$root/fragments/session-contract.md"
if [ "$event" = SubagentStart ] && [ -r "$root/fragments/subagent-contract.md" ]; then
  fragment="$root/fragments/subagent-contract.md"
fi
[ -r "$fragment" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } fm { next } !started && $0 == "" { next } { started = 1; print }' "$fragment" |
  jq -Rs --arg event "$event" '{hookSpecificOutput: {hookEventName: $event, additionalContext: .}}'
exit 0
