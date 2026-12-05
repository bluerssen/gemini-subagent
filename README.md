# gemini-subagent

Hand any task to Google's Gemini from inside Claude Code or Codex.

It is one skill, `/gemini`, and one bash script. Your agent writes a brief, the script runs Gemini through Google's Antigravity CLI (`agy`), and your agent checks what comes back. Use it to have Gemini draft or rewrite prose, edit files, review a diff, or give a second opinion.

```
/gemini rewrite the README intro so it is half as long
/gemini review
/gemini challenge focus on the retry logic
```

## Before you install

You need a working, signed-in `agy`. Set it up the way [Google documents](https://antigravity.google/docs/getting-started), and check that `agy --version` works. This repo does no install or sign-in of its own.

You also need `git` and `jq`. It is written for macOS and Linux, and so far it has only been tested on macOS.

## Install

**As a personal skill.** This gives you the short `/gemini` command.

```bash
git clone https://github.com/bluerssen/gemini-subagent ~/gemini-subagent
ln -s ~/gemini-subagent/skills/gemini ~/.claude/skills/gemini   # Claude Code
ln -s ~/gemini-subagent/skills/gemini ~/.codex/skills/gemini    # Codex
```

**As a Claude Code plugin.** The command is then `/gemini-subagent:gemini`.

```
/plugin marketplace add bluerssen/gemini-subagent
/plugin install gemini-subagent@gemini-subagent
```

**As a Codex plugin.**

```bash
codex plugin marketplace add bluerssen/gemini-subagent
codex plugin add gemini-subagent
```

## How it works

1. Your agent writes a brief that stands on its own, because Gemini sees none of your conversation.
2. `gemini-run` wraps the brief in a short preamble and runs `agy` headless.
3. The script prints a status block, then Gemini's answer word for word.
4. Your agent reads the status, checks the work, and tells you what it recommends.

You can also run the script yourself:

```bash
S=~/gemini-subagent/skills/gemini/scripts

echo "Rewrite docs/intro.md to be half as long. Keep every fact." | $S/gemini-run
echo "Write a two-line product description for a bakery." | $S/gemini-run --read-only --out draft.md
$S/gemini-run review < /dev/null
echo "Now make it funnier." | $S/gemini-run --continue --read-only
```

A run reports like this:

```
STATUS: ok
MODEL: gemini-4-neon-high
MODE: edit (accept-edits)
DURATION: 41s
TOKENS: 18204
CONVERSATION: 2fbf766f-f79e-42d7-b664-2b50bdff096d
CHANGED: 1 file(s)
  M docs/intro.md
RESTORE: /path/to/gemini-run --restore /path/to/repo 1852845… 05d3d51…
--- response ---
Shortened docs/intro.md from 14 lines to 7.
```

| Status | Exit code | Meaning |
|---|---|---|
| `ok` | 0 | Gemini finished and answered. |
| `failed` | 1 | The run did not start, or `agy` reported an error: not installed, not signed in, an unknown model, nothing to review. |
| `incomplete` | 2 | It timed out, gave no answer, stopped early, or needed a tool it was refused. |
| `violation` | 3 | Files changed during a read-only run, or git's config or hooks changed. |

Only the lines above the first `--- response ---` come from the script. Everything after it is Gemini's text.

## What Gemini can and cannot do

| Run | Gemini can | Gemini cannot |
|---|---|---|
| Edit (the default inside a git repo when you ask for Gemini) | Change files inside the repo. Run commands in `agy`'s OS sandbox, which can also write temp folders. | Write anywhere else. Use the network from a command. Write inside `.git`. |
| Read-only (`--read-only`, `review`, `challenge`, and every run your agent starts on its own) | Read files. | Write any file. Run any command. |
| Outside a git repo | Read-only, unless you pass `--edit`. | |

How that is enforced:

- **Read-only is a hard block.** The script passes `agy` per-run deny rules for all writes and all commands. They beat any allow rule of yours, and they are never saved to your `agy` settings.
- **Edit runs are scoped by `agy` itself.** The script uses `agy`'s accept-edits mode with its sandbox. It never uses `--dangerously-skip-permissions`.
- **You see what changed.** The script records the working tree before and after each run and lists the difference under `CHANGED:`. The `RESTORE:` command undoes exactly that, and nothing runs it for you. See the limits below for what git cannot see.
- **A refused tool is not reported as success.** `agy` exits 0 when it refuses a tool, so the script reads the result itself. In a read-only run, a blocked write is the guard working, so it is listed in a note and the answer still counts.
- **Only a clean finish is `ok`.** A timeout, an early stop, a non-zero exit, an empty answer or a different model than you asked for all report `incomplete`.
- **The script's own git calls cannot be turned against you.** They switch off every filter, hook and fsmonitor your git config names, and they skip submodules, where git would run that repo's own config. The script reports a `violation` if git's config or hooks changed during a run.
- **Nothing the script trusts sits where Gemini can write.** Its work files live in `~/.local/state/gemini-subagent`, not in temp, and an edit run is refused if the skill itself is inside the repo.

## Settings

| Variable | Default | Purpose |
|---|---|---|
| `GEMINI_SUBAGENT_MODEL` | `gemini-4-neon-high` | The model. `agy models` lists the names. `--model` overrides it for one run. |
| `GEMINI_SUBAGENT_EDIT_MODE` | `accept-edits` | Set to `auto` to use `agy`'s auto mode for edit runs. `agy` offers auto mode only to personal Google accounts, not business or enterprise ones. |
| `GEMINI_SUBAGENT_AGY` | found automatically | Path to the `agy` binary. Without it, the script tries `~/.local/bin/agy`, then your `PATH`. |

Flags: `--read-only`, `--edit`, `--out FILE`, `--continue`, `--model NAME`, `--timeout DUR` (default `9m`), `--base REF`.

## Known limits

- **Read-only runs cannot run any command,** not even a harmless one like `git log`. Put what Gemini needs in the brief.
- **Commands in an edit run have no network.** If Gemini tries something the sandbox does not allow, `agy` ends the turn and the run is `incomplete`.
- **Files ignored by git are not tracked.** A change to `.env` would not show under `CHANGED:`, and neither would files under an ignore rule the run itself added. `agy`'s sandbox blocks commands from sensitive paths, and this script adds nothing to that.
- **Changes inside nested git repos are not tracked.** That covers submodules and clones kept inside the repo. A note names the submodules.
- **`RESTORE:` is wrong for files behind a git filter** such as Git LFS. The script reads and writes them unfiltered, so restore those with git itself.
- **`RESTORE:` works for about two weeks.** After that, git's own cleanup may have removed the snapshot.
- **One run per repo at a time when a run writes into the repo.** The script cannot tell your change, or another run's `--out` file, from Gemini's, and reports a `violation`.
- **An edit run is refused when the skill lives inside the repo it would edit.** Use `--read-only` there, or install the skill somewhere else.
- **Logs of runs that did not finish are kept for a week** in `~/.local/state/gemini-subagent`. They hold the brief and `agy`'s raw output.
- **Gemini follows your repo's `AGENTS.md`,** because `agy` reads it.

## Terms

This runs the unmodified `agy` in headless mode. Google's Antigravity FAQ says doing so, "including calling it as a tool or subagent from another harness", is permitted under its Terms of Service. Read [the FAQ entry](https://antigravity.google/docs/faq#can-i-use-antigravity-cli-headless-mode-from-another-harness-or-share-accounts) yourself: your use is under your own Antigravity account and its terms.

## Development

```bash
tests/run.sh      # the script against a fake agy that replays recorded output
tests/smoke.sh    # four live checks against your real agy (uses your quota)
shellcheck skills/gemini/scripts/gemini-run tests/run.sh tests/fake-agy tests/smoke.sh
```

Changes go through pull requests, with a failing test written first. [AGENTS.md](AGENTS.md) has the rules for the script and the security model behind them.

## License

MIT
