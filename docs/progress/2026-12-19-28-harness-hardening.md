# Progress: nwlnexus/agent-plugins#28 Harden the harness (skills review)

- **Issue:** `https://github.com/nwlnexus/agent-plugins/issues/28`
- **Branch / worktree:** `feat/28-harness-hardening` in `.worktrees/28-harness-hardening`
- **Session:** `personal-agent-plugins-28`; registered in the memory service
- **Started:** 2026-12-19 · **Turn cap:** 60
- **Draft PR:** `https://github.com/nwlnexus/agent-plugins/pull/29`

## Goal

```text
/goal nwlnexus/agent-plugins#28 Done when holds: skills diagnose, retro, writing-for-agents, grilling exist and validate; claim-verifier has a SPEC check; long-task has Merge danger and expand-contract; contract has the phase boundary rule and is at most 5619 bytes; task and feature templates have Desired behaviour; version bumped, merged, tag pushed. Checks: sh scripts/validate-skills.sh exit 0; claude plugin validate . --strict exit 0; grep -c SPEC agents/claim-verifier.md >= 2; grep -cE 'Merge danger|expand-contract' skills/long-task/SKILL.md >= 2; grep -c 'phase boundary' fragments/session-contract.md >= 1; wc -c < fragments/session-contract.md <= 5619; grep -l 'Desired behaviour' .github/ISSUE_TEMPLATE/*.yml lists task.yml and feature_request.yml; git ls-remote --tags origin 'agent-harness--v*' includes the new version. Progress file current until its removal before merge. Or stop after 60 turns.
```

## Done-when checks

| # | Check (command) | Expected result | Last result | Commit |
| --- | --- | --- | --- | --- |
| 1 | `sh scripts/validate-skills.sh` | exit 0; `ok:` for diagnose, retro, writing-for-agents, grilling | PASS: `ok: skill diagnose|grilling|retro|writing-for-agents`, exit 0 | 3470750 |
| 2 | `claude plugin validate . --strict` | exit 0 | PASS: `✔ Validation passed` | 3470750 |
| 3 | `grep -c 'SPEC' agents/claim-verifier.md` | >= 2 | PASS: 6 | 3470750 |
| 4 | `grep -cE` for `Merge danger` or `expand-contract` in `skills/long-task/SKILL.md` | >= 2 | PASS: 2 | 3470750 |
| 5 | `grep -c 'phase boundary' fragments/session-contract.md` | >= 1 | PASS: 2 | 3470750 |
| 6 | `wc -c < fragments/session-contract.md` | <= 5619 | PASS: 4951 | 3470750 |
| 7 | `grep -l 'Desired behaviour' .github/ISSUE_TEMPLATE/*.yml` | task.yml, feature_request.yml | PASS: feature_request.yml task.yml | 3470750 |
| 8 | `git ls-remote --tags origin 'agent-harness--v*'` | includes new version | not run | |

## Plan

### Blast radius

Blast radius: no index (no `.gitnexus/` in the worktree or main checkout; Markdown, YAML and shell only).

### Steps

| # | Step | Model | Tier | State |
| --- | --- | --- | --- | --- |
| 1 | A1-A4 skills: diagnose, retro, writing-for-agents, grilling | opus | main | done |
| 2 | B1 claim-verifier SPEC section | opus | main | done |
| 3 | B2 + B3 long-task edits; B6 templates (here, ~/projects/.github source; olympus-memory in its own PR) | sonnet | subagent | done |
| 4 | B4 + B5 contract prune with phase-boundary rule (draft), and suite-rules dedupe | fable | subagent (draft only) | done |
| 5 | Apply B5 draft; README rows, plugin.json version + description, CHANGELOG | opus | main | done |
| 6 | Validate, claim-verifier, PR, automerge, tag | opus / sonnet verifier | main | todo |

## Evidence log

| When | Command | Exit | Key output line | Commit |
| --- | --- | --- | --- | --- |
| 21:10 | `sh scripts/validate-skills.sh` | 0 | `ok: skill diagnose` / `ok: skill grilling` / `ok: skill retro` / `ok: skill writing-for-agents` | 3adf6a4 |
| 21:10 | `python3 yaml.safe_load` over all issue templates (repo + local source) | 0 | `YAML OK` | 3adf6a4 |
| 21:40 | `sh tests/session-contract.sh` | 0 | `15 passed, 0 failed` | 3470750 |
| 21:40 | `npx markdownlint-cli2 '**/*.md'` | 1 then fixed | `MD034/no-bare-urls` in the progress file; fixed | 3470750 |
| 21:55 | claim-verifier (sonnet) | FAIL | markdownlint MD056 on Done-when row 4 (escaped pipe); internal host name and registry id in this file | 6d7ecc7 |

## Decisions

- 2026-12-19: owner approved A1-A4 and B1-B6 "as recommended", including the model split. Why: review of mattpocock/skills in this session.
- 2026-12-19: one issue and one PR for all agent-plugins changes; suite-rules (B5) and templates (B6) in olympus-memory get their own PR; `~/projects/.github` is a local folder, not a repo, so it is edited in place. Why: keep the plugin release atomic.
- 2026-12-19: open PR #27 (#26) also bumps `plugin.json` / CHANGELOG / README; whichever lands second rebases and takes the next version.

- 2026-12-19: feature_request.yml: the existing Proposed Solution field was relabelled Desired behaviour (id kept) instead of adding a second field. Why: one meaning, one place.
- 2026-12-19: B2/B3 done by the sonnet subagent as planned; skills and B1 written in the main session (opus).

- 2026-12-19: fable draft applied with two changes: the `/goal` sentence stays in the contract (headless and post-compaction sessions may not have the skill loaded), and the phase boundary rule says to suggest `/clear`, `/fork`, `/compact` to the owner (Claude cannot run them). Why: drafter flagged both.
- 2026-12-19: subagents get `fragments/subagent-contract.md` (1,573 bytes) instead of the full contract; the hook falls back to the session contract if it is missing; a test checks each subagent rule is in the session contract. Why: B5 "shorter or justified"; the full text could make a subagent start its own long task, and the claim-verifier received "call the claim-verifier".
- 2026-12-19: suite-rules dedupe (contract duplicates removed, owner-only lines merged) goes to olympus-memory in its own PR with the B6 template copies.

## Blocked-on

- none

## Next

1. olympus-memory PR (suite-rules + templates); then claim-verifier on #28, remove progress file, PR ready + automerge, tag after merge.
