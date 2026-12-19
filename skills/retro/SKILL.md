---
name: retro
description: Retrospective on a coding session that proposes changes to the agent's environment (checks, hooks, steering files, tooling, information access), most severe first.
argument-hint: "[session id, transcript path or PR; default: this session]"
disable-model-invocation: true
---

# Retro

Find what made a session slower, costlier or less correct than it needed to be. Then propose the **environment**
change that would prevent it next time: a check, a hook, a tool, a pointer, or a removed line. Fix the cause, not
the symptom. The output is a ranked list for the owner. You change nothing and file nothing until they pick.

## 1. Gather the primary sources

Use the session the user names, or this one by default. Read what happened, not your memory of it:

- the transcript: `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/<project slug>/<session id>.jsonl`, and the
  subagent transcripts under `<session id>/subagents/`. Use `jq` to pull the tool calls, errors and retries rather
  than reading the whole file;
- the permission-denial log, `${XDG_STATE_HOME:-$HOME/.local/state}/agent/denials.jsonl`, filtered to the
  session's time window;
- the long task's progress file (`docs/progress/*.md`, or `git show <sha>:<path>` once removed), mainly its
  Decisions and Blocked-on sections;
- the PR's review comments and CI runs, when there is a PR.

Then load the `writing-for-agents` skill: you need its tests to judge steering files.

## 2. Find the friction

Look for these, and note the transcript evidence (a quoted line, a tool call, a timestamp) for each one:

- **Navigation**: long searches for a file, a command or a fact. The fix is a pointer in the repo's CLAUDE.md or
  AGENTS.md, or a clearer layout.
- **Automated checks**: a mistake a linter, type check, test or hook could have caught. Read the repo's own check
  command and CI first: a check that exists but is not wired, or is silently broken, is the finding. A repo with no
  pre-commit hook and no CI check is itself a finding.
- **Mechanical vs judgement**: classify each repeated mistake. A **mechanical** one (a banned API, an import shape,
  a file-location rule, a fixed sequence of steps) gets a deterministic check or hook. A **judgement** one gets one
  line in a steering file or in the review standards. Default to the check.
- **Denials and retries**: each denial or retried command in the log. The fix is a narrower allow rule, a wrapper
  that makes the safe form the easy form, or a step that belongs to the owner and should be handed over earlier.
  Never propose widening a permission the session was refused; name the rule and let the owner decide.
- **Tool economy**: expensive or repeated calls, large outputs read whole, polling a model could have handed to a
  hook or a watcher.
- **Information access**: a fact the session needed but could not reach (logs, a read-only view of a service, a
  doc). The fix is access, not a guess.
- **Steering files**: lines in CLAUDE.md, AGENTS.md, a skill or the session contract that the session ignored,
  contradicted, or obeyed by default anyway (a no-op). Propose removal as readily as addition.
- **Premature "done"**: a claim the verifier failed, or one reported without evidence. The fix is a sharper
  Done-when or a check.

## 3. Present

List the candidates, most severe first. For each one:

```text
N. <title>  [severity: high | medium | low]  [kind: check | hook | pointer | steering | access | tooling | removal]
Evidence: <quoted transcript line, denial log line or commit>
Change: <the exact change, and the file or repo it lives in>
Cost: <rough effort>; prevents: <what it stops>
```

End with the candidates you considered and rejected, one line each. Ask which to do. A real bug found on the way
gets an issue; everything else waits for the owner's pick.
