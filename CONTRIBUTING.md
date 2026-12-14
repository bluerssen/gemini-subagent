# Contributing to gemini-subagent

Small fixes and reproducible bug reports are welcome. Use [GitHub Issues](https://github.com/bluerssen/gemini-subagent/issues) to discuss larger changes first. Follow the [code of conduct](CODE_OF_CONDUCT.md) and [report vulnerabilities privately](SECURITY.md).

## Run the checks

Fork the repo, branch from `main` and install Git, Bash, jq and ShellCheck. Run these commands from the repository root.

```bash
tests/run.sh test_read_only_flag
tests/run.sh
shellcheck skills/gemini/scripts/gemini-run tests/run.sh tests/fake-agy tests/smoke.sh
```

These checks use a stand-in for `agy` and need no account. The optional `tests/smoke.sh` makes five real calls using your Antigravity quota. Use a test account or workspace you are comfortable sharing with Google.

## Send a pull request

- Explain what changed for users and how you verified it. For a bug, start with a failing test in `tests/run.sh` and show it passes with your change.
- Keep the runner compatible with Bash 3.2 on macOS and Linux. Keep runtime dependencies unchanged. See [AGENTS.md](AGENTS.md) for the output contract and permission checks.
- Update the README and [skill instructions](skills/gemini/SKILL.md) when behavior changes.
- Use synthetic examples. Remove private paths, credentials, conversation IDs and account details from fixtures and verification output. Keep raw logs out of issues and PRs.

## Releasing a version

Maintainers update the version in `.claude-plugin/plugin.json` and the runner's `--version` output together. The offline suite checks that they match. After CI passes, verify a fresh install in both hosts and run the live checks with permission. Create a GitHub release tagged `vX.Y.Z` at the tested commit. Include the tested `agy` version, user-visible changes and any upgrade steps in the release notes.
