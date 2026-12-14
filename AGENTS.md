# Working in this repo

This repo is one skill, `/gemini`, and one bash script. They let Claude Code or Codex hand a task to Google's Gemini through the Antigravity CLI (`agy`). The README explains what it does for a user. This file is for an agent changing it.

`agy` reads this file too, so Gemini follows it when it works here.

## Layout

| Path | What it is |
|---|---|
| `skills/gemini/SKILL.md` | The instructions a host agent follows. Keep it under 150 lines. |
| `skills/gemini/scripts/gemini-run` | The only executable. bash, `jq`, `git`. |
| `tests/run.sh` | Every test, run against `tests/fake-agy`. |
| `tests/fake-agy` | Replays a recorded fixture and records how it was called. |
| `tests/fixtures/` | Output recorded from the real `agy`, with IDs and paths replaced. |
| `tests/smoke.sh` | Four live checks against a real, signed-in `agy`. |
| `.claude-plugin/` | Plugin and marketplace manifests. Codex reads the same ones. |

## Commands

```bash
tests/run.sh                     # all tests
tests/run.sh test_name           # one test
shellcheck skills/gemini/scripts/gemini-run tests/run.sh tests/fake-agy tests/smoke.sh
tests/smoke.sh                   # spends the owner's Antigravity quota: ask first
```

Both the tests and `shellcheck` must be clean before a commit.

## How changes are made

- **Every change goes through a pull request.** Branch from `main`. Do not push to `main`.
- **Write the failing test first.** Run it and watch it fail for the right reason, then make it pass. For a check that guards against something, prove the test has teeth: remove the check and see the test fail.
- **Docs change with the code.** The README and `SKILL.md` must describe what the script does. `tests/run.sh` checks part of this.
- **Tasks are tracked in Fiber,** in the team `gemini-subagent` (key `GEM`).
- **Planning notes stay out of git.** Design docs, plans and spike notes live in `docs/superpowers/`, which is kept local. Check `git status` shows nothing from that folder before you commit.
- **Fixtures are public.** Anything recorded from a real `agy` run must have conversation IDs, account names and local paths replaced before it is committed.

## Rules for the script

- **bash 3.2 must run it.** That is what macOS ships. No associative arrays, no `mapfile`, no `${var,,}`, and an empty array needs the `${a[@]+"${a[@]}"}` form under `set -u`. No GNU-only flags.
- **No new dependencies.** bash, `jq`, `git` and `agy` only.
- **The status block is a contract.** `STATUS:` is the first line, and only `ok` exits 0. Hosts and `SKILL.md` depend on the line names and their order.
- **Never report `ok` for work that did not finish.** `agy` exits 0 when it refuses a tool or times out, so the script reads the result itself.
- **Never pass `--dangerously-skip-permissions` or `agy`'s own `--continue`,** and never write to `agy`'s settings.

## The security model

The script runs with the user's full rights, right after an AI agent had write access to the repo. Treat the repo's contents and everything `agy` returns as untrusted.

- **All git calls go through `sgit`.** It switches off every filter, hook and fsmonitor that git config can name. A plain `git` call is only for reading config or refs.
- **Submodules are left out of the snapshot,** because git would run `git status` inside them under their own config.
- **Nothing the script trusts lives where Gemini can write.** Work files are in the state folder, not temp. An edit run is refused when the skill itself is inside the repo.
- **Values from `agy` are checked before they are printed above the answer or passed to a command.** Only the lines above `--- response ---` are the script's own.
- **`--out` and `--restore` take paths and IDs that could be planted.** Keep the checks that are there.

If a change touches any of this, add a test that plants the attack and shows it does not run.

## Good to know

- **`/gemini` edit runs on this repo are refused** when the skill is installed by symlink from this checkout. Use `--read-only`, or run the skill from a second clone.
- **`agy` offers its `auto` mode only to personal Google accounts.** The default edit mode is accept-edits with the sandbox, which works on every account.
- **Only macOS has been tested so far.**
