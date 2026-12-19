# Progress: nwlnexus/agent-plugins#26 feat(agent-harness): PR watching as a hook, not a model step

- **Issue:** `https://github.com/nwlnexus/agent-plugins/issues/26`
- **Branch / worktree:** `feat/26-pr-watch-hook` in `.worktrees/26-pr-watch-hook`
- **Session:** `personal-agent-plugins-26` (subagent); registry id `9109a43d-1f94-4179-bf6e-a3d25ae343b9`
- **Started:** 2026-12-19 · **Turn cap:** 120
- **Draft PR:** <https://github.com/nwlnexus/agent-plugins/pull/27>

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
| 1 | `sh scripts/validate-skills.sh` | exit 0 | PASS | 4dbd78a |
| 2 | `claude plugin validate . --strict` | exit 0 | PASS | 4dbd78a |
| 3 | `sh tests/pr-watch.sh` | `0 failed` | PASS (48) | next |
| 4 | `sh tests/pr-watch-start.sh` | `0 failed` | PASS (26) | 4dbd78a |
| 5 | `sh tests/pr-watch-wait.sh` | `0 failed` | PASS (17) | 4dbd78a |
| 6 | `sh tests/pr-watch-status.sh` | `0 failed` | PASS (21) | 4dbd78a |
| 7 | real PR: feed PostToolUse payloads repeatedly, count live watchers | exactly one | PASS (Evidence 15:39) | 4dbd78a |
| 8 | `jq -r .version .claude-plugin/plugin.json`; CHANGELOG/README rows | 0.6.0, entries present | PASS | 4dbd78a |
| 9 | wake of an idle session by a watcher event | session wakes, no model polling | PASS (Evidence 15:41, live session) | 4dbd78a |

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
| 2 | `scripts/pr-watch` (bash 3.2-safe, gh auth only, merge-style detection, start/list/wait/pending/stop) | opus | main | done |
| 3 | Hooks `pr-watch-start` (PostToolUse), `pr-watch-wait` (Stop, asyncRewake), `pr-watch-status` (Stop, SessionEnd, UserPromptSubmit, SessionStart) | opus | main | done |
| 4 | Tests in `tests/` with a fake `gh`; validate-skills covers `scripts/pr-watch` | opus | main | done |
| 5 | README, CHANGELOG, version 0.6.0 | opus | main | done |
| 6 | Real check on this PR; claim-verifier; ready; automerge | opus / sonnet (verifier) | main / subagent | doing |

## Evidence log

| When | Command | Exit | Key output line | Commit |
| --- | --- | --- | --- | --- |
| 15:20 | `sh tests/pr-watch.sh` | 0 | `44 passed, 0 failed` | 4dbd78a |
| 15:20 | `sh tests/pr-watch-start.sh` | 0 | `26 passed, 0 failed` (incl. `e2e: six triggers, exactly one watcher process (1)`) | 4dbd78a |
| 15:20 | `sh tests/pr-watch-wait.sh` | 0 | `17 passed, 0 failed` | 4dbd78a |
| 15:20 | `sh tests/pr-watch-status.sh` | 0 | `21 passed, 0 failed` | 4dbd78a |
| 15:25 | `sh scripts/validate-skills.sh` | 0 | `ok: hook pr-watch-start` ... `ok: scripts/pr-watch` | 4dbd78a |
| 15:25 | `claude plugin validate . --strict` | 0 | `✔ Validation passed` | 4dbd78a |
| 15:39 | real PR: `hooks/pr-watch-start.sh` fed 4 PostToolUse payloads for #27 (create x2, `git push --force-with-lease`, `gh pr edit 27 --add-label automerge`), real gh | 0 | hook 0.02s each; hook.log: 1x `started a watcher for nwlnexus/agent-plugins#27 (pid 1538185`, 3x `already watching`; process groups for `pr-watch run --key nwlnexus_agent-plugins_27`: `1`; log `STYLE nwlnexus/agent-plugins#27 no merge queue on main: watch only` | 4dbd78a |
| 15:41 | live wake test: `claude --plugin-dir <worktree>` in a throwaway tmux socket; model ran `pr-watch start --session $CLAUDE_CODE_SESSION_ID ...`, turn ended (Stop systemMessage shown: `pr-watch: not merged yet: nwlnexus/agent-plugins#27 (watching ...)`), session idle; appended a CI-FAIL line to the watcher log | 0 | idle session woke by itself: `● Stop hook feedback` / `● WOKE 2026-12-19 15:42:06 CI-FAIL nwlnexus/agent-plugins#27 at deadbeef: synthetic-wake-test`; waiter re-armed (new pid 1541981) | 4dbd78a |
| 15:43 | same session `/exit` | 0 | `SessionEnd hook [command hook 2] failed: pr-watch: not merged yet: nwlnexus/agent-plugins#27 (watching ...)`; no `pr-watch wait` process left after exit | 4dbd78a |
| 15:44 | claim-verifier (sonnet) on 4b5fb6d | - | `VERDICT: FAIL` only because CI was pending; checks 1-8 PASS | 4b5fb6d |
| 15:45 | CI on 4b5fb6d; watcher log | - | validate failed (markdownlint MD034 bare URL in this file); the real watcher logged no CI-FAIL: a draft PR skipped failure reporting (inherited `[ draft ] && continue`) | 4b5fb6d |
| 15:46 | fix: drafts report CI failures (never enqueued); `stop` ends a sleeping watcher at once; tests `draft ci fail`, `draft green: never enqueued`, `stop: a watcher in a 30 s sleep ends within 2 s`; `sh tests/pr-watch.sh` | 0 | `48 passed, 0 failed` | next |
| 15:46 | real re-check: 3 concurrent PostToolUse push payloads for #27 with real gh | 0 | 1x `started`, 2x `already watching`; process groups `1`; log `CI-FAIL nwlnexus/agent-plugins#27 at 4b5fb6da: validate`; `pr-watch pending --session real-check-1` delivered it | next |

## Decisions

- 2026-12-19: wake mechanism = `asyncRewake` waiter armed on `Stop`; fallback = UserPromptSubmit/SessionStart
  injection of undelivered events. Why: only documented idle wake (spike above).
- 2026-12-19: CLI in `scripts/`, not `bin/`. Why: top-level `bin/` blocks claude.ai/Cowork install.
- 2026-12-19: merge style from the base branch rules: `merge_queue` rule → enqueue on green; otherwise no enqueue
  (label automerge or manual merge). `--enqueue` / `--no-enqueue` still override.

## Blocked-on

- none

Notes for the PR body: SessionEnd output is labelled "failed" by Claude Code because exit 2 is the only way
SessionEnd stderr reaches the user; cosmetic.

## Next

1. CI green on #27, claim-verifier, remove this file, PR body, ready, label automerge; watcher 1538185 (scratch
   state dir) should record MERGED.
