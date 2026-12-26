#!/bin/sh
# SessionEnd hook: delete the throwaway VMs (bin/sandbox-vm) this session started. Quick and silent: it only asks the
# service manager to stop them. A VM it misses still ends at its own time limit.
set -u
[ -d "${XDG_STATE_HOME:-$HOME/.local/state}/agent-harness/sandbox-vm/runs" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
sid=$(jq -r '.session_id // empty' 2>/dev/null) || exit 0
[ -n "$sid" ] || exit 0
"$(dirname "$0")/../bin/sandbox-vm" stop --session "$sid" >/dev/null 2>&1
exit 0
