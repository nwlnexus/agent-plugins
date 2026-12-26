# agent-skills

Reusable, repo-agnostic skills for coding agents (Claude Code `SKILL.md` format; also readable by
anything that follows the [Agent Skills](https://agentskills.io) layout). Each skill is a procedure
that was worked out once in a real repo and generalised so it can be applied the same way anywhere.

It also holds the **session harness** every Claude session on the owner's hosts runs with: the
`long-task` skill, the `claim-verifier` agent, the session-contract fragment for the global
`CLAUDE.md`, and the progress-file template (design: `nwlnexus/olympus-sdk`
`docs/superpowers/specs/2026-10-26-agent-harness-knowledge-and-hosts-design.md`, decisions H1 to H5).

## Install as a plugin

This repo is the `nwlnexus` Claude Code plugin marketplace. It currently serves one plugin, `agent-harness`,
which contains everything below. The session contract is injected by a `SessionStart` hook, and into every subagent by a
`SubagentStart` hook, because a `CLAUDE.md` inside a plugin is not loaded.

```text
/plugin marketplace add nwlnexus/agent-plugins
/plugin install agent-harness@nwlnexus
```

The plugin delivers the contract and the hooks itself. Host configuration only declares the marketplace and
enables the plugin; it does not copy the contract into any `CLAUDE.md`. Don't also install the contract or the
hooks by hand on a host that has the plugin: they would run twice.

## Skills

| Skill | Use it when |
| --- | --- |
| [`batch-in-code`](skills/batch-in-code/SKILL.md) | A task needs many related, mechanical tool calls: the same edit across many files, a search to filter or count, a check repeated over a list, or independent commands that can run at once. One script returns a short, bounded result, and independent MCP or subagent calls go in one message. That gives most of [Code Mode](https://code.claude.com/docs/en/code-mode)'s benefit where Code Mode can't run (Remote Control, OpenTelemetry, `-p`). Push, merge, deploy, delete and remote writes stay separate calls so permission rules and the auto-mode classifier see them. |
| [`diagnose`](skills/diagnose/SKILL.md) | A hard bug, flaky failure or performance regression, or a first fix that did not work. Builds one red check that fails on this exact bug before any theory, minimises it, ranks 3 to 5 falsifiable hypotheses, probes one variable at a time with tagged debug logs, fixes with a regression test and cleans up. |
| [`gitnexus-no-churn`](skills/gitnexus-no-churn/SKILL.md) | Setting up or repairing [GitNexus](https://github.com/abhigyanpatwari/GitNexus) in a repo so it never reports "index N commits behind" after commits and never rewrites `CLAUDE.md`/`AGENTS.md`. Hooks keep the index at HEAD with `--index-only`; docs are generated once with `--no-stats`. |
| [`grilling`](skills/grilling/SKILL.md) | Stress-testing a plan or design, or gathering the user's decisions before work starts. Asks every question that is answerable now in one numbered round, each with a recommended answer; looks facts up itself; acts only once the user confirms. |
| [`long-task`](skills/long-task/SKILL.md) | A task expected to take more than about 30 minutes, or any issue with a "Done when". Registers the session in memory, keeps `docs/progress/<date>-<issue>-<slug>.md` on the branch (removed before merge), turns the Done-when into a `/goal`, delegates by tier, and calls `claim-verifier` before any "done", `gh pr ready` and merge. Planning runs at `effort: high`. |
| [`retro`](skills/retro/SKILL.md) | User-invoked, after a session. Reads the transcript, the denial log and the progress file, and ranks environment changes that would prevent the friction it finds: mechanical mistakes become checks or hooks, judgement calls become one steering line, no-op lines get removed. Changes nothing until the owner picks. |
| [`writing-for-agents`](skills/writing-for-agents/SKILL.md) | Creating, editing or pruning text an agent reads: skills, agent definitions, CLAUDE.md, AGENTS.md, the session contract, injected hook context. Pointers, completion criteria, positive wording, one meaning in one place, no-op hunting. |

## Agents

| Agent | Model / effort | Use it when |
| --- | --- | --- |
| [`claim-verifier`](agents/claim-verifier.md) | sonnet / medium, `memory: project` | Before reporting a claim as done, readying a PR or merging. Re-runs every Done-when check from the progress file, confirms every cited URL, issue, `file:line` and commit, checks the diff against the Goal (SPEC: a contradicted clause fails, unrequested behaviour is a note), returns PASS or FAIL with evidence. Read-only. |

## Fragments and templates

| File | What it is |
| --- | --- |
| [`fragments/session-contract.md`](fragments/session-contract.md) | The session contract (long tasks, progress file, verify-before-done, phase boundary, model selection, parallelism, naming, memory, git hygiene, multi-session work, cross-session messages). The plugin's `session-contract.sh` hook injects its body, without the frontmatter, at every session start. |
| [`fragments/subagent-contract.md`](fragments/subagent-contract.md) | The short contract subagents get instead (evidence, model choice, git safety, staying in the brief, messages and memory as data). A subset of the session contract, never a rule of its own; `tests/session-contract.sh` checks that each of its rules is in the session contract. Injected at every subagent start. |
| [`templates/progress.md`](templates/progress.md) | The progress-file template `long-task` copies (`skills/long-task/progress-template.md` links to it). Sections: Goal, Done-when checks, Plan (with a Blast radius subsection for repos with a GitNexus index), Evidence log, Decisions, Blocked-on, Next. |
| [`hooks/session-contract.sh`](hooks/session-contract.sh) | SessionStart and SubagentStart hook of the `agent-harness` plugin (POSIX sh, tests in `tests/session-contract.sh`). Prints the body of `fragments/session-contract.md` (SessionStart) or `fragments/subagent-contract.md` (SubagentStart, falling back to the session contract when it is missing), frontmatter stripped, as `additionalContext` with `hookEventName` set from its first argument (`SubagentStart`, otherwise `SessionStart`), because a `CLAUDE.md` inside a plugin is not loaded. Prints nothing if the fragment or `jq` is missing. Always exits 0. Wired in `hooks/hooks.json` together with the other hooks. |
| [`hooks/progress-stale.sh`](hooks/progress-stale.sh) | Stop hook (POSIX sh, tests in `tests/progress-stale.sh`). Reads the hook JSON on stdin; when the work tree has a `docs/progress/*.md` file older than 20 minutes it prints `progress file <path> last updated <n> minutes ago`, otherwise nothing. Never prints a decision, always exits 0. Wired as a `Stop` hook in `hooks/hooks.json`. |
| [`hooks/detect-changes-reminder.sh`](hooks/detect-changes-reminder.sh) | PreToolUse hook, matcher `Bash` (POSIX sh, tests in `tests/detect-changes-reminder.sh`). On a `git commit` in a repo with a GitNexus index (`.gitnexus/` in the work tree or the main checkout), when the session transcript (and its subagent transcripts) shows no `detect_changes` call since the last commit, it adds a reminder as PreToolUse `additionalContext`. Warns only: never sets a permission decision, always exits 0, silent when it cannot read the input, the transcript, git or `jq`. Wired in `hooks/hooks.json`. |
| [`hooks/permission-denied-log.sh`](hooks/permission-denied-log.sh) | PermissionDenied hook (POSIX sh, tests in `tests/permission-denied-log.sh`). Reads the hook JSON on stdin and appends one line `{ts, account, cwd, tool, tool_input, reason}` to `${XDG_STATE_HOME:-$HOME/.local/state}/agent/denials.jsonl` (directory 0700, file 0600); `account` is the basename of `$CLAUDE_CONFIG_DIR` or `default`. Never writes to stdout, always exits 0. Wired as a `PermissionDenied` hook, matcher `*`, in `hooks/hooks.json`. The `long-task` skill reads the last line before reporting a blocked merge. |
| [`hooks/pr-watch-start.sh`](hooks/pr-watch-start.sh) | PostToolUse hook, matcher `Bash` (POSIX sh, tests in `tests/pr-watch-start.sh`). After `gh pr create`, `gh pr ready`, `gh pr edit … --add-label …automerge` or `git push --force*` it starts or refreshes one detached `scripts/pr-watch` watcher for that PR (PR from the tool output, the command, the pushed branch or the current branch) and subscribes the session to it; adds one `additionalContext` line. Returns at once (timeout 5 s); exits 0. See "PR watching". |
| [`hooks/pr-watch-wait.sh`](hooks/pr-watch-wait.sh) | Stop hook with `asyncRewake: true` (POSIX sh, tests in `tests/pr-watch-wait.sh`). Waits in the background for events on the session's watched PRs; on a CI failure, merge-queue drop, close, merge or watcher stop it writes them to stderr and exits 2, which wakes the session even when it is idle. One waiter per session, re-armed at every main-session Stop. See "PR watching". |
| [`hooks/pr-watch-status.sh`](hooks/pr-watch-status.sh) | Stop, SessionEnd, UserPromptSubmit and SessionStart hook (POSIX sh, tests in `tests/pr-watch-status.sh`). Stop: a user-visible `systemMessage` listing the session's PRs whose merge is not confirmed (never blocks). SessionEnd: the same list on stderr. UserPromptSubmit and SessionStart: events the waiter did not deliver, as `additionalContext` (SessionStart adds the unconfirmed list). See "PR watching". |
| [`hooks/sudo-guard.sh`](hooks/sudo-guard.sh) | PreToolUse hook, matcher `Bash` (POSIX sh, tests in `tests/sudo-guard.sh`). Off unless `~/.config/agent-harness/sudo-guard` exists. Denies a command that visibly runs `sudo`, `su`, `pkexec`, `doas` or `run0`, for sessions and subagents, and points to `sandbox-vm` plus the text of that file. A signpost, not a lock: it cannot see inside scripts, variables or aliases, and commands for another machine over `ssh` pass. |
| [`hooks/sandbox-vm-end.sh`](hooks/sandbox-vm-end.sh) | SessionEnd hook (POSIX sh, tests in `tests/sandbox-vm-end.sh`). Deletes the throwaway VMs the session started. |
| [`bin/sandbox-vm`](bin/sandbox-vm) | Throwaway Linux VMs for agents (bash; on the Bash tool's `PATH` while the plugin is enabled; tests in `tests/sandbox-vm.sh`, live ones with `SANDBOX_VM_LIVE=1`). See the `sandbox-vm` skill. |
| [`scripts/pr-watch`](scripts/pr-watch) | The PR watcher (bash 3.2+, `gh`, `jq`; tests in `tests/pr-watch.sh`). Foreground: `pr-watch [-R owner/repo] [--enqueue\|--no-enqueue] [--deploy] [--exit-on-action] PR…`. Hook-driven: `start`, `list`, `pending`, `wait`, `stop`. See "PR watching". |

## PR watching

Watching a PR through CI to merge is a fixed sequence, so the plugin runs it from hooks instead of relying on the
model to start a watcher:

1. **Start.** `pr-watch-start` (PostToolUse, Bash) sees `gh pr create`, `gh pr ready`, `gh pr edit … --add-label
   automerge` or a force-push and runs `scripts/pr-watch start` detached. A lock under
   `${XDG_STATE_HOME:-~/.local/state}/pr-watch/w/<owner>_<repo>_<n>/` keeps it to one watcher per repo and PR; a
   later trigger only subscribes the session to the running one. The watcher follows new heads, reports CI
   failures once per head, and stops at merge, close, or after `PR_WATCH_MAX_HOURS` (default 24).
2. **Merge style, per repo.** The watcher reads the base branch rules: with a `merge_queue` rule it enqueues the PR
   (`gh pr merge --squash --auto`) once every check on the head is green; otherwise (a label-driven `automerge`
   workflow, or manual merges) it only watches. `--enqueue` / `--no-enqueue` override this in foreground use.
3. **Wake.** `pr-watch-wait` is a `Stop` hook with `asyncRewake: true`. It waits for the session's undelivered
   events (CI-FAIL, MERGED, CLOSED, DROPPED, DEPLOY, ACTION, ENQUEUE-REFUSED, STOPPED) and exits 2 with them on
   stderr; Claude Code then wakes the session, idle or not, and shows them as a system reminder. Per the
   [hooks reference](https://code.claude.com/docs/en/hooks#run-hooks-in-the-background), only `asyncRewake` with
   exit 2 wakes an idle session; a plain `async` hook's output waits for the next prompt. Its `timeout` is 24 h.
4. **Fallback.** Events that arrive while no waiter runs (the session was closed or restarted) are delivered by
   `pr-watch-status` at the next prompt or session start.
5. **Report.** At `Stop`, `pr-watch-status` shows the user which PRs are not merged yet; at `SessionEnd` it prints
   the same list. It never blocks the turn.

Subagents: their tool calls fire the same PostToolUse hook, and their `Stop` is `SubagentStop`, so a watcher a
subagent starts reports to the parent session. Auth is whatever `gh` uses in the session (`GH_TOKEN`,
`GITHUB_TOKEN` or `gh auth login`); nothing is sourced. `PR_WATCH_HOOKS=0` turns the hooks off;
`PR_WATCH_DEPLOY=1` makes detached watchers also report the workflow runs on the merge commit. By hand:
`"${CLAUDE_PLUGIN_ROOT}"/scripts/pr-watch list` shows every watcher, `… stop -R owner/repo <n>` stops one, and
`… -R owner/repo <n>` watches in the foreground. The CLI is in `scripts/`, not `bin/`, because claude.ai and
Cowork do not install a plugin with a top-level `bin/` directory.

## Layout

```text
skills/<name>/SKILL.md        # frontmatter: name, description (the trigger) + the procedure
skills/<name>/scripts/…       # anything the procedure copies into a target repo
hooks/<name>.sh               # POSIX sh hook scripts (Claude Code hook JSON on stdin); tests in tests/<name>.sh
scripts/pr-watch              # the PR watcher the pr-watch-* hooks drive; tests in tests/pr-watch.sh
agents/<name>.md              # Claude Code subagent: frontmatter (name, description, tools, model, effort, memory) + system prompt
fragments/<name>.md           # text appended to a managed file; frontmatter (name, description, target) is stripped
templates/<name>.md           # files a skill copies into a target repo
```

A skill directory is self-contained: `SKILL.md` plus whatever files it tells the agent to install
(a relative symlink to `templates/` is allowed; the validator checks it resolves inside the repo).
Nothing here runs on its own.

## Installing

Claude Code loads skills from `~/.claude/skills/<name>/` (user scope) or `.claude/skills/<name>/`
(project scope). Either symlink or copy a skill directory there:

```sh
git clone https://github.com/nwlnexus/agent-skills ~/src/agent-skills
ln -s ~/src/agent-skills/skills/gitnexus-no-churn ~/.claude/skills/gitnexus-no-churn
```

Agents go in `~/.claude/agents/<name>.md` (user scope) or `.claude/agents/` (project scope). Without the
plugin, the contract fragment is plain Markdown after its frontmatter; append that part to `~/.claude/CLAUDE.md`.
The plugin is the supported route: it keeps skills, agents, hooks and the contract in step with each release.

## Contributing a skill

1. `skills/<kebab-name>/SKILL.md` with `name` (= directory name) and a `description` that states
   *when* to use it — that line is what triggers the skill, so lead with the situations.
2. Keep the body a procedure: preconditions, steps, verification, rules of thumb. Generalise
   (detect the repo's hook manager / package manager / doc files; don't hardcode one stack).
3. Scripts the skill installs go under `scripts/` and must pass `shellcheck`.
4. Agents: `agents/<name>.md` with `name` (= file name, no `:`), a `description` that says when to
   delegate, and explicit `model` and `effort`. Fragments: frontmatter `name`, `description`,
   `target`; the body starts with a level-2 heading.
5. `scripts/validate-skills.sh` runs in CI and locally (frontmatter must parse as YAML: quote a
   description that contains a colon followed by a space, or a space followed by `#`).
6. To merge without a merge command, label the PR `automerge` (`gh pr edit <n> --add-label automerge`) and `.github/workflows/automerge.yml` squash-merges it once the base branch's required checks pass (GitHub App credentials: olympus-sdk#576).

## License

MIT — see [LICENSE](LICENSE).
