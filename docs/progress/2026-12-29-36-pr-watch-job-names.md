# Progress: nwlnexus/agent-plugins#36 pr-watch names a job that fails while its run is still going

- Branch: `fix/36-pr-watch-job-names`. Registered: yes.
- Goal: the two Done-when boxes of the issue.
- Blast radius: no index (this repository has none). `scripts/pr-watch` runs in every session with the plugin.

## Done-when checks

| Check | Command | Expected | Result |
| --- | --- | --- | --- |
| A failed job of a run that is still going is named in `CI-FAIL` | `sh tests/pr-watch.sh` | `ok no check runs: a job that failed in a run that is still going is named` | PASS |
| The test fails on the old script | `git show origin/main:scripts/pr-watch` in place of the new one, then `sh tests/pr-watch.sh` | that one test fails | PASS |
| Nothing else broke | `sh scripts/validate-skills.sh` | exit 0 | PASS |

## Evidence log

- Old script, new test: `FAIL no check runs: a job that failed in a run that is still going is named`, `53 passed, 1 failed`.
- New script: `54 passed, 0 failed`.
- `sh scripts/validate-skills.sh`: only `ok:` lines, exit 0.

## Next

Claim-verifier, remove this file, ready, merge, tag 0.8.2.
