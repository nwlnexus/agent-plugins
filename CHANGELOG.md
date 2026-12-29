# Changelog

## Releasing

1. Bump `version` in `.claude-plugin/plugin.json` and add an entry below.
2. Merge the PR, then on updated `main`: `claude plugin tag --push`
   (creates and pushes `agent-harness--v<version>`; use `--dry-run` first).

## 0.8.2

- `pr-watch` with a fine-grained GitHub token names a job that fails while its run is still going. Before, the
  `CI-FAIL` event said only `CI`.

## 0.8.1

- `pr-watch` works with a fine-grained GitHub token, which may not read check runs: it uses the overall state of the
  head commit and the Actions API instead. The claim-verifier names the same sources for its CI check.

## 0.8.0

- New command `sandbox-vm` and skill of the same name: throwaway Linux VMs in which an agent is root. One script
  starts, prepares, tracks and deletes them; each ends after two hours at most, three run at once at most, and the
  network is off unless a reason is given and logged. A VM never reaches services on the host's loopback. Needs Linux on x86_64 with
  KVM, qemu 10.1 or later and passt.
- New hook `sudo-guard` (PreToolUse, off by default): on a host with
  `~/.config/agent-harness/sudo-guard`, visible root commands in sessions and subagents are refused with a pointer to
  `sandbox-vm` and to the host's own route (the text of that file). It does not see root commands inside a script.
- New hook `sandbox-vm-end` (SessionEnd): deletes the VMs the session started.
- Contract (both copies) and `claim-verifier`: never run a document's commands as root to check them.

## 0.7.2

- `gitnexus-no-churn`: the refresh script also rebuilds the index when functions are paired with the ids of other
  symbols, which the blank-row check does not see and which makes `impact` answer for the wrong symbol. It counts
  again after the rebuild and says so in the log when the index is still damaged. Repos that copied
  `gitnexus-refresh.sh` need the new copy.

## 0.7.1

- `long-task`: progress files no longer name the host or the memory registry id (task branches are public in public
  repos). The template's Session line reads `registered: <yes | no: ...>`; step 10 finds the registration again
  with `list_recent` by session name.

## 0.7.0

- New skill `diagnose` (model-invoked): debugging that starts from one red check that fails on the exact bug, then
  minimises, ranks 3 to 5 falsifiable hypotheses, probes one variable at a time with tagged debug logs, fixes with
  a regression test at a real seam and cleans up.
- New skill `grilling` (model-invoked): interviews in rounds over the decision frontier, numbered questions each
  with a recommended answer, facts looked up by the agent, action only after the user confirms.
- New skill `retro` (user-invoked): ranks environment changes (checks, hooks, pointers, access, removals) from a
  session's transcript, denial log and progress file; changes nothing until the owner picks.
- New skill `writing-for-agents` (model-invoked): how to write and prune text an agent reads (pointers, completion
  criteria, positive wording, one meaning in one place, no-op hunting).
- `claim-verifier`: a SPEC section compares the diff with the Goal; a clause whose implementation contradicts it
  fails, unrequested behaviour is a note.
- `long-task`: a slicing rule in planning (vertical slices, expand-contract for wide changes, serialise PRs that
  share golden files) and a Merge danger block (door, blast radius, before/after evidence) in the PR body, as
  information, not a gate.
- Session contract: a phase boundary rule; duplicates and procedure already in `long-task` pruned (5,619 to 4,951
  bytes). Subagents now get `fragments/subagent-contract.md`, a tested subset (1,573 bytes), instead of the full
  contract; the hook falls back to the session contract when that file is missing.
- Issue templates: task and feature templates gain Current behaviour, Desired behaviour and Out of scope fields
  (feature's Proposed Solution becomes Desired behaviour).
- Ideas adapted from [mattpocock/skills](https://github.com/mattpocock/skills) (MIT), rewritten for this harness.

## 0.6.0

- **PR watching as hooks, not a model step** (#26). New `scripts/pr-watch` (bash 3.2+, `gh`, `jq`): follows a PR
  through CI, the merge queue and the merge; detects the merge style per repo from the base branch rules (merge
  queue: enqueue on green; otherwise watch only); uses the session's `gh` auth only. Subcommands `start`, `list`,
  `pending`, `wait`, `stop` back the hooks; the foreground mode stays for ad-hoc use.
- New hook `pr-watch-start` (PostToolUse, Bash): `gh pr create`, `gh pr ready`, `gh pr edit … --add-label
  automerge` and `git push --force*` start or refresh exactly one detached watcher per repo and PR (lock under
  `$XDG_STATE_HOME/pr-watch`).
- New hook `pr-watch-wait` (Stop, `asyncRewake`, timeout 24 h): wakes the session, idle or not, when a watched PR
  fails CI, drops from the queue, closes or merges.
- New hook `pr-watch-status` (Stop, SessionEnd, UserPromptSubmit, SessionStart): lists PRs whose merge is not
  confirmed (user-visible, never blocks) and delivers events the waiter missed.
- `validate-skills.sh` also checks `scripts/pr-watch` and runs `tests/pr-watch.sh`.

## 0.5.0

- Session contract: three generic rules move in from hand-kept global instructions. **Model selection** (tiers
  fable, opus, sonnet, haiku with when to use each; opus by default; when to escalate or drop; `model` set on every
  Agent and Workflow call; plans and specs state the model per task). **Git hygiene** (worktrees from an
  up-to-date `origin/main`, local `main` brought current after the work, stale worktrees and branches cleaned up
  but never one another or a resumed agent may still use). **Other sessions may work in the same codebase**
  (coordinate to avoid collisions and duplicate builds).
- README: the plugin's hooks deliver the contract and hooks; host configuration only enables the plugin.
- New `.claude/CLAUDE.md` with this repo's own rules (under `.claude/` because a `CLAUDE.md` at the plugin root fails `claude plugin validate --strict`).

## 0.4.1

- `gitnexus-no-churn`: the refresh script now checks the index after each incremental refresh and rebuilds with
  `--force` when it finds blank File or Function rows. gitnexus 1.6.12 pins LadybugDB 0.18.3, whose incremental
  write can blank most rows while `analyze` exits 0 (upstream GitNexus#3818); impact and context then lose symbols
  and callers without any error. Drop the guard once gitnexus ships LadybugDB 0.22 or later.

## 0.4.0

- New skill `batch-in-code`: fold many related, mechanical tool calls into one Bash script that prints a short,
  bounded result, and put independent MCP, subagent and file calls in one message. It gets most of Code Mode's
  benefit without Code Mode, which can't run with Remote Control or OpenTelemetry export on, under `-p` or in cloud
  sessions. Outward and destructive steps (push, merge, deploy, delete, remote writes) stay separate tool calls so
  permission rules, hooks and the auto-mode classifier review each one. Includes a dry-run and verify procedure for
  bulk edits, and examples that were run before release.

## 0.3.0

- Session contract: also injected into every subagent by a new `SubagentStart` hook (no matcher, so all agent
  types). `hooks/session-contract.sh` takes the event name as its first argument and sets `hookEventName` to
  `SubagentStart` or `SessionStart`; the SessionStart output is unchanged. Costs about 3.5 KB of context
  (roughly 900 tokens) per subagent start.

## 0.2.0

- `long-task`: the Plan carries a **Blast radius** section in repos with a GitNexus index (`impact` upstream,
  depth 2 or more, or the `gitnexus-plan` skill: d=1 dependents, affected processes, risk; HIGH/CRITICAL called out
  before work starts), or one line `Blast radius: no index (<reason>)`. The work loop logs a `detect_changes` row
  before each code commit. The progress template gains the `### Blast radius` subsection.
- `claim-verifier`: for a code change in an indexed repo, requires a `detect_changes` Evidence row whose scope
  matches the diff, and fails when it is missing or HIGH/CRITICAL risk is unaddressed.
- New hook `detect-changes-reminder` (PreToolUse, Bash): warns, never blocks, at `git commit` in an indexed repo
  when the session ran no `detect_changes` since the last commit.

## 0.1.1

- Session contract: memory ownership rule (three stores, one owner each, one-way proposals into the wiki inbox).

## 0.1.0

- First release of the `agent-harness` plugin.
