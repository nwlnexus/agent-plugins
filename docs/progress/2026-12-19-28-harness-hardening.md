# Progress: nwlnexus/agent-plugins#28 Harden the harness (skills review)

- **Issue:** `https://github.com/nwlnexus/agent-plugins/issues/28`
- **Branch / worktree:** `feat/28-harness-hardening` in `.worktrees/28-harness-hardening`
- **Session:** `personal-agent-plugins-28` on ai-agent-host; registry id `e11e9415-4934-4b45-8712-df4b9475f5aa`
- **Started:** 2026-12-19 · **Turn cap:** 60
- **Draft PR:** not yet

## Goal

```text
/goal nwlnexus/agent-plugins#28 Done when holds: skills diagnose, retro, writing-for-agents, grilling exist and validate; claim-verifier has a SPEC check; long-task has Merge danger and expand-contract; contract has the phase boundary rule and is at most 5619 bytes; task and feature templates have Desired behaviour; version bumped, merged, tag pushed. Checks: sh scripts/validate-skills.sh exit 0; claude plugin validate . --strict exit 0; grep -c SPEC agents/claim-verifier.md >= 2; grep -cE 'Merge danger|expand-contract' skills/long-task/SKILL.md >= 2; grep -c 'phase boundary' fragments/session-contract.md >= 1; wc -c < fragments/session-contract.md <= 5619; grep -l 'Desired behaviour' .github/ISSUE_TEMPLATE/*.yml lists task.yml and feature_request.yml; git ls-remote --tags origin 'agent-harness--v*' includes the new version. Progress file current until its removal before merge. Or stop after 60 turns.
```

## Done-when checks

| # | Check (command) | Expected result | Last result | Commit |
| --- | --- | --- | --- | --- |
| 1 | `sh scripts/validate-skills.sh` | exit 0; `ok:` for diagnose, retro, writing-for-agents, grilling | not run | |
| 2 | `claude plugin validate . --strict` | exit 0 | not run | |
| 3 | `grep -c 'SPEC' agents/claim-verifier.md` | >= 2 | not run | |
| 4 | `grep -cE 'Merge danger\|expand-contract' skills/long-task/SKILL.md` | >= 2 | not run | |
| 5 | `grep -c 'phase boundary' fragments/session-contract.md` | >= 1 | not run | |
| 6 | `wc -c < fragments/session-contract.md` | <= 5619 | not run | |
| 7 | `grep -l 'Desired behaviour' .github/ISSUE_TEMPLATE/*.yml` | task.yml, feature_request.yml | not run | |
| 8 | `git ls-remote --tags origin 'agent-harness--v*'` | includes new version | not run | |

## Plan

### Blast radius

Blast radius: no index (no `.gitnexus/` in the worktree or main checkout; Markdown, YAML and shell only).

### Steps

| # | Step | Model | Tier | State |
| --- | --- | --- | --- | --- |
| 1 | A1-A4 skills: diagnose, retro, writing-for-agents, grilling | opus | main | todo |
| 2 | B1 claim-verifier SPEC section | opus | main | todo |
| 3 | B2 + B3 long-task edits; B6 templates (here, olympus-memory, ~/projects/.github source) | sonnet | subagent | todo |
| 4 | B4 + B5 contract prune with phase-boundary rule (draft), and suite-rules dedupe | fable | subagent (draft only) | todo |
| 5 | Apply B5 draft; README rows, plugin.json version + description, CHANGELOG | opus | main | todo |
| 6 | Validate, claim-verifier, PR, automerge, tag | opus / sonnet verifier | main | todo |

## Evidence log

| When | Command | Exit | Key output line | Commit |
| --- | --- | --- | --- | --- |

## Decisions

- 2026-12-19: owner approved A1-A4 and B1-B6 "as recommended", including the model split. Why: review of mattpocock/skills in this session.
- 2026-12-19: one issue and one PR for all agent-plugins changes; suite-rules (B5) and templates (B6) in olympus-memory get their own PR; `~/projects/.github` is a local folder, not a repo, so it is edited in place. Why: keep the plugin release atomic.
- 2026-12-19: open PR #27 (#26) also bumps `plugin.json` / CHANGELOG / README; whichever lands second rebases and takes the next version.

## Blocked-on

- none

## Next

1. Write the four skills (step 1).
