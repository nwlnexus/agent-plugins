# Progress: nwlnexus/agent-plugins#26 feat(agent-harness): PR watching as a hook, not a model step

- **Issue:** `https://github.com/nwlnexus/agent-plugins/issues/26`
- **Branch / worktree:** `feat/26-pr-watch-hook` in `.worktrees/26-pr-watch-hook`
- **Session:** `personal-agent-plugins-26` (subagent); registry id `9109a43d-1f94-4179-bf6e-a3d25ae343b9`
- **Started:** 2026-12-19 · **Turn cap:** 120
- **Draft PR:** not yet

## Goal

```text
/goal pr-watch ships in agent-harness with tests in tests/; opening a PR, labelling it automerge or force-pushing
it starts exactly one watcher with no model action (hook test plus one real PR); a CI failure or merge on a watched
PR reaches the session without the model polling, or the spike documents why not and which fallback ships;
Stop/SessionEnd lists PRs with unconfirmed merges; CHANGELOG and README updated, plugin version bumped. Checks:
sh scripts/validate-skills.sh exit 0; claude plugin validate . --strict exit 0; sh tests/pr-watch-start.sh,
sh tests/pr-watch-wait.sh, sh tests/pr-watch-status.sh, sh tests/pr-watch.sh all "0 failed"; real PR payload starts
exactly one watcher (Evidence log). Progress file current until removal. Or stop after 120 turns.
```

## Done-when checks

| # | Check (command) | Expected result | Last result | Commit |
| --- | --- | --- | --- | --- |
| 1 | `sh scripts/validate-skills.sh` | exit 0 | not run | |
| 2 | `claude plugin validate . --strict` | exit 0 | not run | |
| 3 | `sh tests/pr-watch.sh` | `0 failed` | not run | |
| 4 | `sh tests/pr-watch-start.sh` | `0 failed` | not run | |
| 5 | `sh tests/pr-watch-wait.sh` | `0 failed` | not run | |
| 6 | `sh tests/pr-watch-status.sh` | `0 failed` | not run | |
| 7 | real PR: feed a PostToolUse payload twice, count live watchers | exactly one | not run | |
| 8 | `jq -r .version .claude-plugin/plugin.json`; CHANGELOG/README rows | 0.6.0, entries present | not run | |

## Spike: can a hook-started process wake an idle session?

Sources: code.claude.com/docs/en/hooks.md, plugins-reference.md, plugins/components.md, tools-reference.md,
env-vars.md (fetched 2026-12-19).

- **`asyncRewake: true` (command hook): wakes. Chosen.** hooks.md, "Run hooks in the background" > Limitations:
  "If the session is idle, an async hook's JSON response waits until the next user interaction. An `asyncRewake`
  hook that exits with code 2 wakes an idle session immediately." Its stderr (or stdout) reaches Claude as a system
  reminder. Caveat: "Claude Code still enforces `timeout` on a hook you run with `asyncRewake`", so the waiter is
  bounded by its `timeout` and is re-armed at every main-session `Stop`.
- **`async: true` without rewake: does not wake.** Its JSON waits for the next user interaction (same passage).
- **Plugin monitors (`experimental.monitors`):** output "reaches Claude as notifications", but experimental, not
  started under `-p`, no documented idle wake, and one per session whether or not it watches anything. Not chosen.
- **Monitor tool:** 30 min deadline, started by the model, which is the step this issue removes. Not chosen.
- **UserPromptSubmit / SessionStart injection:** cannot wake; used as the fallback when the waiter timed out.
- **Stop `additionalContext` / block:** continues the turn every time; would loop while a PR is pending. Stop uses a
  user-visible `systemMessage` instead.
- **SessionEnd:** JSON discarded; exit 2 shows stderr to the user only. Used for the closing list.
- **Session id:** `CLAUDE_CODE_SESSION_ID` is set in hook subprocesses and matches `session_id` (env-vars.md);
  subagent tool events carry `agent_id`; their `Stop` becomes `SubagentStop`, so the waiter arms only in the
  main session and covers watchers a subagent started.
- **Top-level `bin/`:** plugins-reference.md: "claude.ai and Cowork don't install a plugin that has this
  directory". The CLI ships as `scripts/pr-watch` instead.

## Plan

Blast radius: no index (shell plugin repo; no `.gitnexus/`).

| # | Step | Model | Tier | State |
| --- | --- | --- | --- | --- |
| 1 | Spike (docs), record here and on the issue | opus | main | done |
| 2 | `scripts/pr-watch` (bash 3.2-safe, gh auth only, merge-style detection, start/list/wait/pending/stop) | opus | main | todo |
| 3 | Hooks `pr-watch-start` (PostToolUse), `pr-watch-wait` (Stop, asyncRewake), `pr-watch-status` (Stop, SessionEnd, UserPromptSubmit, SessionStart) | opus | main | todo |
| 4 | Tests in `tests/` with a fake `gh`; validate-skills covers `scripts/pr-watch` | opus | main | todo |
| 5 | README, CHANGELOG, version 0.6.0 | opus | main | todo |
| 6 | Real check on this PR; claim-verifier; ready; automerge | opus / sonnet (verifier) | main / subagent | todo |

## Evidence log

| When | Command | Exit | Key output line | Commit |
| --- | --- | --- | --- | --- |

## Decisions

- 2026-12-19: wake mechanism = `asyncRewake` waiter armed on `Stop`; fallback = UserPromptSubmit/SessionStart
  injection of undelivered events. Why: only documented idle wake (spike above).
- 2026-12-19: CLI in `scripts/`, not `bin/`. Why: top-level `bin/` blocks claude.ai/Cowork install.
- 2026-12-19: merge style from the base branch rules: `merge_queue` rule → enqueue on green; otherwise no enqueue
  (label automerge or manual merge). `--enqueue` / `--no-enqueue` still override.

## Blocked-on

- none

## Next

1. Write `scripts/pr-watch`.
