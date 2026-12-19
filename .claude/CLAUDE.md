# agent-plugins

> Part of **olympus-suite**. Suite-wide rules and the repo map come from the `olympus-suite` plugin (olympus-private marketplace); this file holds only this repo's own rules.

- **Public repo.** No internal detail anywhere: not in files, commit messages or PR bodies. No IP addresses,
  internal hostnames, secret-store paths, account names or content from private issues.
- **Repo-agnostic content.** Skills, agents, hooks and the contract must work in any repo; generalise rather than
  hardcode one stack or one owner's setup.
- **The session contract** lives in `fragments/session-contract.md` and reaches sessions only through
  `hooks/session-contract.sh` (SessionStart and SubagentStart). Keep it concise; every line costs context in every
  session and subagent.
- **Checks.** `sh scripts/validate-skills.sh` (frontmatter, shellcheck, hook tests), `claude plugin validate .
  --strict` and markdownlint run in CI (`.github/workflows/validate.yml`); run the first two locally.
- **Release.** Every change that ships bumps `version` in `.claude-plugin/plugin.json` and adds a `CHANGELOG.md`
  entry in the same PR. After merge, on updated `main`, `claude plugin tag --push` creates the
  `agent-harness--v<version>` tag (see `CHANGELOG.md`, Releasing).
- **Merge.** Open a ready PR and label it `automerge`; it squash-merges once the required checks pass.
- **Subagent contract.** `fragments/subagent-contract.md` holds only a subset of the session contract, in the same
  or fewer words. A rule changes in the session contract first; then trim or update the subagent copy.
