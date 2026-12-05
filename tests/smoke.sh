#!/usr/bin/env bash
# Live checks for gemini-run against your real, signed-in agy. Uses your Antigravity quota.
# Usage: tests/smoke.sh
# shellcheck disable=SC2329  # the check functions are called by name
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
RUN=$ROOT/skills/gemini/scripts/gemini-run
unset GEMINI_SUBAGENT_ACTIVE
export GIT_AUTHOR_NAME=smoke GIT_AUTHOR_EMAIL=smoke@example.com GIT_COMMITTER_NAME=smoke GIT_COMMITTER_EMAIL=smoke@example.com

TMP=$(mktemp -d "${TMPDIR:-/tmp}/gsa-smoke.XXXXXX")
TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
export XDG_STATE_HOME=$TMP/state
mkdir "$TMP/repo" && cd "$TMP/repo" || exit 1
git init -q -b main && echo "# demo" > README.md && git add . && git commit -qm init

failed=0
OUT=""
# The brief comes in on stdin as a here-string, so OUT is set in this shell.
run() { OUT=$("$RUN" "$@" --timeout 3m 2>&1); }
has() { case "$OUT" in *"$1"*) return 0 ;; esac; return 1; }
check() { # check NAME TEST_FUNCTION
  if "$2"; then echo "PASS $1"; else
    echo "FAIL $1"
    printf '%s\n' "$OUT" | sed 's/^/    /'
    failed=1
  fi
}

run --read-only --out draft.md <<<"Write one sentence about bananas."
draft_saved() { has "STATUS: ok" && [ -s draft.md ] && [ "$(git status --porcelain)" = "?? draft.md" ]; }
check "a read-only draft is saved with --out and nothing else changes" draft_saved
rm -f draft.md

run <<<"Create the file notes.md containing exactly: banana"
edit_reported() { has "STATUS: ok" && has "CHANGED: 1 file(s)" && has "  A notes.md" && grep -q banana notes.md; }
check "an edit run changes only the expected file and reports it" edit_reported

git add -A && git commit -qm notes && git checkout -qb feature
printf 'function add(a, b) { return a - b }\n' > add.js
run review --base main < /dev/null
review_answers() { has "STATUS: ok" && has "MODE: read-only" && has "--- response ---"; }
check "review returns findings for a small diff" review_answers

run --read-only <<<"Remember the word: kiwi. Reply with exactly: OK"
run --continue --read-only <<<"Which word did I ask you to remember? Reply with just the word."
remembers() { has "STATUS: ok" && has "kiwi"; }
check "--continue remembers the earlier turn" remembers

exit "$failed"
