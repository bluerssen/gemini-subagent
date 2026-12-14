# gemini-subagent

[![Tests on macOS and Linux](https://github.com/bluerssen/gemini-subagent/actions/workflows/test.yml/badge.svg)](https://github.com/bluerssen/gemini-subagent/actions/workflows/test.yml)

**Get a second opinion from Gemini inside Claude Code or Codex.**

Ask Gemini to review a diff, challenge a design decision or edit a file. Your agent sends a brief through Google's Antigravity CLI (`agy`) and checks the result. Use your signed-in Google account without a separate API key.

```
/gemini rewrite the README intro so it is half as long
/gemini review
/gemini challenge focus on the retry logic
```

![Gemini reviews math.js and catches a subtraction bug. Calling add(2, 3) returns -1 instead of 5.](docs/assets/demo.gif)

*This recording shows a live read-only review of a sample project with `gemini-run` on the shell path. Playback is shortened and local paths and the conversation ID are omitted.*

## Before you install

You need Bash 3.2 or later, Git, `jq` and a signed-in [Antigravity CLI](https://antigravity.google/docs/getting-started) on macOS or Linux. Run `agy --version` and `agy models` to check your setup. If your account lacks the default model, set [`GEMINI_SUBAGENT_MODEL`](#settings) to one it lists.

**Check what you're sharing.** Runs use your Antigravity account and quota. Google receives the brief and any context Gemini reads. Review and challenge also send a Git diff, including uncommitted changes and new, non-ignored files. Use a trusted workspace and remove sensitive material first. Read-only mode still shares context.

## Install

Choose one method per host.

**Personal skill.** Clone once outside the project you want Gemini to edit.

```bash
git clone https://github.com/bluerssen/gemini-subagent "$HOME/gemini-subagent"

# Claude Code
mkdir -p "$HOME/.claude/skills"
ln -s "$HOME/gemini-subagent/skills/gemini" "$HOME/.claude/skills/"

# Codex
mkdir -p "$HOME/.agents/skills"
ln -s "$HOME/gemini-subagent/skills/gemini" "$HOME/.agents/skills/"
```

**As a Claude Code plugin.** The command is then `/gemini-subagent:gemini`.

```
/plugin marketplace add bluerssen/gemini-subagent
/plugin install gemini-subagent@gemini-subagent
```

**As a Codex plugin.**

```bash
codex plugin marketplace add bluerssen/gemini-subagent
codex plugin add gemini-subagent@gemini-subagent
```

## Try it

Start a new session in a scratch folder. Ask for a short answer first. This uses one model call and needs no project files or pending changes.

```text
/gemini What is 17 + 25? Reply with just the number. Do not edit files.
```

Use `/gemini-subagent:gemini` for the Claude Code plugin or `$gemini` in Codex. Look for `42` in the response. The host may add its recommendation.

With a personal install you can also run the script directly.

```bash
runner="$HOME/gemini-subagent/skills/gemini/scripts/gemini-run"
"$runner" --version
echo "What is 17 + 25? Reply with just the number." | "$runner" --read-only
```

Expect `STATUS: ok` followed by the run details and `42` below `--- response ---`. Use `-h`, `--help` or `--version` offline, even before signing in.

## How it works

1. Your agent writes a brief that stands on its own, because Gemini only sees the chat context your agent includes in it.
2. `gemini-run` wraps the brief in a short preamble and runs `agy` headless.
3. The script prints a status block, then Gemini's answer word for word.
4. Your agent reads the status, checks the work, and tells you what it recommends.

You can also run the script yourself:

```bash
S=~/gemini-subagent/skills/gemini/scripts

echo "Rewrite docs/intro.md to be half as long. Keep every fact." | "$S/gemini-run"
echo "Write a two-line product description for a bakery." | "$S/gemini-run" --read-only --out draft.md
echo "Now make it funnier." | "$S/gemini-run" --continue --read-only
"$S/gemini-run" review < /dev/null
```

A run reports like this:

```
STATUS: ok
MODEL: gemini-4-neon-high
MODE: edit (accept-edits)
DURATION: 41s
TOKENS: 18204
CONVERSATION: conv-123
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

## Permissions and change tracking

| Run | What the script requests |
|---|---|
| Task inside a Git repo | Edits by default, with `--mode=accept-edits`, `--sandbox` and sandboxed command approval. |
| `--read-only`, `review`, `challenge` | Per-run deny rules for `write_file(*)` and `command(*)`. The skill also uses this mode when the host initiates a task on its own. |
| Task outside a Git repo | Read-only by default. Explicit `--edit` has no change report or restore command. |

The script relies on [Antigravity's permission system](https://antigravity.google/docs/permissions/). Check your own rules, connected tools and sandbox settings before running it. The optional `auto` mode delegates command approval to `agy` and can allow commands outside the sandbox.

- **Read-only** keeps your existing permission rules. If the script can't read or merge your `~/.gemini/antigravity-cli/settings.json`, it stops before submitting the brief. An explicit `--out FILE` asks the wrapper to save a successful answer to a new file.
- **Change tracking** uses a temporary index and writes snapshots into Git's object store, including non-ignored untracked files. It leaves your staging area alone. Review the `CHANGED:` list before using `RESTORE:`, especially if another process edited files during the run.
- **Tool refusals** can occur even when `agy` exits successfully. The script checks the result and reports blocked tools. In read-only mode a deny rule can block a tool while Gemini still returns a usable answer.
- **Git checks** disable configured filters, hooks and fsmonitor for snapshots. A detected config or hook change triggers a `violation`. Follow the reported precautions before running Git again.

## Settings

| Variable | Default | Purpose |
|---|---|---|
| `GEMINI_SUBAGENT_MODEL` | `gemini-4-neon-high` | The model. `agy models` lists the names. `--model` overrides it for one run. |
| `GEMINI_SUBAGENT_EDIT_MODE` | `accept-edits` | Set to `auto` to use `agy`'s auto mode for edit runs. `agy` offers auto mode only to personal Google accounts, not business or enterprise ones. |
| `GEMINI_SUBAGENT_AGY` | found automatically | Path to the `agy` binary. Without it, the script tries `~/.local/bin/agy`, then your `PATH`. |

Flags: `--read-only`, `--edit`, `--out FILE`, `--continue`, `--model NAME`, `--timeout DUR` (default `9m`), `--base REF`.

## Known limits

- **Read-only runs cannot run any command,** not even a harmless one like `git log`. Put what Gemini needs in the brief.
- **Sandboxed commands can be refused.** Supply any required context in the brief.
- **Files ignored by git are not tracked.** A change to `.env` would not show under `CHANGED:`, and neither would files under an ignore rule the run itself added.
- **Changes inside nested git repos are not tracked.** That covers submodules and clones kept inside the repo. A note names the submodules.
- **`RESTORE:` is wrong for files behind a git filter** such as Git LFS. The script reads and writes them unfiltered, so restore those with git itself.
- **`RESTORE:` works for about two weeks.** After that, git's own cleanup may have removed the snapshot.
- **One run per repo at a time when a run writes into the repo.** The script cannot tell your change, or another run's `--out` file, from Gemini's, and reports a `violation`.
- **An edit run is refused when the skill lives inside the repo it would edit.** Use `--read-only` there, or install the skill somewhere else.
- **Failed runs can leave sensitive logs.** The brief, diff and raw output may remain in `${XDG_STATE_HOME:-~/.local/state}/gemini-subagent`. Later runs prune old run folders after about a week. The last conversation ID stays per workspace for `--continue`.
- **Gemini follows your repo's `AGENTS.md`,** because `agy` reads it.

Report suspected vulnerabilities [privately](SECURITY.md).

## Troubleshooting

| Symptom | What to check |
|---|---|
| Skill missing or still showing old behavior | Check that you installed it once per host. Update below and restart the host. In Claude Code, check whether your command needs the plugin prefix. |
| `agy` missing or signed out | Run `agy --version` in the host's shell. Run `agy` interactively to sign in. If needed, set `GEMINI_SUBAGENT_AGY` to the absolute executable path. |
| Model rejected | Pick a name from `agy models` and try it with `--model NAME`. |
| Nothing to review | Make a small change first or pass `--base REF` with an existing branch or commit. |
| Read-only permissions failed | Check that your Antigravity settings file contains valid JSON and that `permissions.deny` is an array if present. |
| A tool was refused | Read the `NOTE:` lines. Supply the missing context in the brief or narrow the task. Keep permission checks enabled. |

## Update or uninstall

Restart the host after changing the installation.

| Install | Update | Uninstall |
|---|---|---|
| Personal skill | `git -C "$HOME/gemini-subagent" pull --ff-only` | Check the link target with `readlink`, then use `unlink ~/.claude/skills/gemini` or `unlink ~/.agents/skills/gemini` for the link you created. The clone stays in place. |
| Claude Code plugin | `claude plugin marketplace update gemini-subagent` then `claude plugin update gemini-subagent@gemini-subagent` | `claude plugin uninstall gemini-subagent@gemini-subagent` |
| Codex plugin | `codex plugin marketplace upgrade gemini-subagent` then rerun the plugin add command | `codex plugin remove gemini-subagent@gemini-subagent` |

To remove the marketplace too, use `claude plugin marketplace remove gemini-subagent` or `codex plugin marketplace remove gemini-subagent`. Uninstalling leaves your Antigravity account, conversations, output files and runner state intact. Once all runs stop, you can delete the runner's `gemini-subagent` folder under `$XDG_STATE_HOME` (default `~/.local/state`) to clear logs and local resume IDs.

## Terms

This runs the unmodified `agy` in headless mode. Google's Antigravity FAQ says doing so, "including calling it as a tool or subagent from another harness", is permitted under its Terms of Service. Read [the FAQ entry](https://antigravity.google/docs/faq#can-i-use-antigravity-cli-headless-mode-from-another-harness-or-share-accounts) yourself: your use is under your own Antigravity account and its terms.

## Development

```bash
tests/run.sh      # the script against a fake agy that replays recorded output
tests/smoke.sh    # four live checks against your real agy (uses your quota)
shellcheck skills/gemini/scripts/gemini-run tests/run.sh tests/fake-agy tests/smoke.sh
```

See the [contribution guide](https://github.com/bluerssen/gemini-subagent/blob/main/CONTRIBUTING.md) for test and pull request instructions. [AGENTS.md](AGENTS.md) covers the security model.

## License

[MIT](LICENSE)
