#!/usr/bin/env bash
# Tests for gemini-run, run against tests/fake-agy.
# Usage: tests/run.sh [test_name…]
# shellcheck disable=SC2034  # helpers set variables that the tests read
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
RUN=$ROOT/skills/gemini/scripts/gemini-run
unset GEMINI_SUBAGENT_AGY GEMINI_SUBAGENT_MODEL GEMINI_SUBAGENT_EDIT_MODE GEMINI_SUBAGENT_ACTIVE
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

# ---- helpers ---------------------------------------------------------------

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_eq() { [ "$1" = "$2" ] || fail "expected [$2], got [$1]"; }
assert_contains() { case "$1" in *"$2"*) ;; *) fail "expected to contain [$2], got [$1]" ;; esac; }
assert_not_contains() { case "$1" in *"$2"*) fail "expected not to contain [$2], got [$1]" ;; esac; }

setup_repo() {
  mkdir "$TMP/repo" && cd "$TMP/repo" || exit 1
  git init -q -b main && echo hello > README.md && git add README.md && git commit -qm init
  REPO=$PWD
}

# Runs gemini-run with the brief on stdin. Sets OUT, ERR, CODE.
gemini() {
  local cap agy=${GEMINI_SUBAGENT_AGY-$ROOT/tests/fake-agy}
  cap=$(mktemp -d "$TMP/cap.XXXXXX")
  CODE=0
  GEMINI_SUBAGENT_AGY=$agy "$RUN" "$@" < "$BRIEF_FILE" > "$cap/out" 2> "$cap/err" || CODE=$?
  OUT=$(cat "$cap/out"); ERR=$(cat "$cap/err")
}

agy_argv() { cat "$LOG/argv" 2>/dev/null || true; }
agy_prompt() { jq -j .message.content "$LOG/stdin"; }
agy_calls() { if [ -f "$LOG/calls" ]; then wc -l < "$LOG/calls" | tr -d ' '; else echo 0; fi; }
fixture_response() { jq -Rr 'fromjson? | select(.event == "result") | .result.response' "$ROOT/tests/fixtures/$1.jsonl"; }
state_dir() { echo "$XDG_STATE_HOME"/gemini-subagent/*; }

# ---- preflight -------------------------------------------------------------

test_missing_agy() {
  GEMINI_SUBAGENT_AGY=/nonexistent/agy gemini
  assert_eq "$CODE" 1; assert_contains "$OUT" "STATUS: failed"; assert_contains "$OUT" "GEMINI_SUBAGENT_AGY"
}
test_skips_standin() {
  mkdir -p home/.local/bin bin; ln -s "$ROOT/tests/fake-agy" home/.local/bin/agy
  printf '#!/bin/sh\necho "Error: agy not found in PATH"; exit 1\n' > bin/agy; chmod +x bin/agy
  HOME=$PWD/home PATH=$PWD/bin:$PATH GEMINI_SUBAGENT_AGY='' gemini
  assert_contains "$(agy_argv)" "--model"
}
test_only_standin() { FAKE_AGY_SCENARIO=standin gemini; assert_eq "$CODE" 1; assert_eq "$(agy_calls)" 0; }
test_recursion_guard() {
  GEMINI_SUBAGENT_ACTIVE=1 gemini
  assert_eq "$CODE" 1; assert_contains "$OUT" "already running inside"; assert_eq "$(agy_calls)" 0
}
test_empty_brief() {
  : > "$BRIEF_FILE"; gemini
  assert_eq "$CODE" 1; assert_contains "$OUT" "no brief"; assert_eq "$(agy_calls)" 0
}
test_unknown_flag() { gemini --bogus; assert_eq "$CODE" 1; assert_eq "$(agy_calls)" 0; }
test_review_with_edit() { gemini review --edit; assert_eq "$CODE" 1; assert_eq "$(agy_calls)" 0; }
test_status_first_line() { gemini --bogus; assert_eq "$(head -1 <<<"$OUT" | cut -c1-8)" "STATUS: "; }

# ---- run and report --------------------------------------------------------

test_ok() {
  gemini
  assert_eq "$CODE" 0; assert_eq "$(head -1 <<<"$OUT")" "STATUS: ok"
  assert_contains "$OUT" "MODEL: gemini-4-neon-high"; assert_contains "$OUT" "CONVERSATION: conv-123"
  assert_contains "$OUT" "TOKENS: 14384"; assert_contains "$OUT" "DURATION: 3s"
  assert_eq "$(sed '1,/^--- response ---$/d' <<<"$OUT")" "$(fixture_response ok)"
  assert_not_contains "$OUT" "LOGS: "
}
test_agy_flags() {
  gemini; a=$(agy_argv)
  for f in --model gemini-4-neon-high --disable-slash-commands --input-format --output-format stream-json --print-timeout 9m; do
    assert_contains "$a" "$f"
  done
  assert_not_contains "$a" "--dangerously-skip-permissions"; assert_not_contains "$a" "--continue"
  assert_eq "$(cat "$LOG/active")" 1
}
test_model_override() {
  GEMINI_SUBAGENT_MODEL=m-env gemini; assert_contains "$(agy_argv)" m-env
  gemini --model m-flag; assert_contains "$(agy_argv)" m-flag
}
test_timeout_flag() { gemini --timeout 30m; assert_contains "$(agy_argv)" 30m; }
test_brief_survives() {
  # shellcheck disable=SC2016  # the brief must contain these characters literally
  printf '/plan "quoted" back\\slash\nünïcödé 🍌\n$(not run) `nor this`\n' > "$BRIEF_FILE"; gemini
  assert_eq "$(wc -l < "$LOG/stdin" | tr -d ' ')" 1
  assert_eq "$(agy_prompt | tail -n 3)" "$(cat "$BRIEF_FILE")"
  assert_not_contains "$(agy_prompt | head -1)" "/plan"
}
test_preamble() { gemini; assert_contains "$(agy_prompt)" "subagent"; assert_contains "$(agy_prompt)" "/.claude, "; }
test_refused() {
  FAKE_AGY_SCENARIO=refused gemini
  assert_eq "$CODE" 2; assert_contains "$OUT" "STATUS: incomplete"
  assert_contains "$OUT" "NOTE: "; assert_contains "$OUT" "command"; assert_contains "$OUT" "LOGS: "
  assert_not_contains "$OUT" "dangerously"
}
test_timeout() { FAKE_AGY_SCENARIO=timeout gemini; assert_eq "$CODE" 2; assert_contains "$OUT" "timed out after 9m"; }
test_empty_response() { FAKE_AGY_SCENARIO=empty gemini; assert_eq "$CODE" 2; assert_contains "$OUT" "STATUS: incomplete"; }
test_unauth() { FAKE_AGY_SCENARIO=unauth gemini; assert_eq "$CODE" 1; assert_contains "$OUT" "sign in"; }
test_unknown_model() {
  FAKE_AGY_SCENARIO=unknown-model gemini --model nope
  assert_eq "$CODE" 1; assert_contains "$OUT" "STATUS: failed (agy rejected model nope)"
  assert_contains "$OUT" "$(awk 'NR==1{print $1}' "$ROOT/tests/fixtures/models.txt")"
}
test_noise_in_stream() { FAKE_AGY_SCENARIO=noise gemini; assert_eq "$CODE" 0; assert_contains "$OUT" "banana"; }
test_logs_kept_on_failure() {
  FAKE_AGY_SCENARIO=refused gemini
  logs=$(sed -n 's/^LOGS: //p' <<<"$OUT"); [ -s "${logs%% *}" ] || fail "events log missing: $logs"
}

# ---- runner ----------------------------------------------------------------

run_test() (
  set -e
  TMP=$(mktemp -d "${TMPDIR:-/tmp}/gsa-test.XXXXXX"); TMP=$(cd "$TMP" && pwd -P)
  trap 'rm -rf "$TMP"' EXIT
  export HOME=$TMP/home XDG_STATE_HOME=$TMP/state FAKE_AGY_LOG=$TMP/log FAKE_AGY_FIXTURES=$ROOT/tests/fixtures
  LOG=$FAKE_AGY_LOG; BRIEF_FILE=$TMP/brief.txt
  mkdir -p "$HOME"; echo "Say banana" > "$BRIEF_FILE"
  setup_repo
  "$1"
)

if [ $# -gt 0 ]; then tests=$*; else tests=$(declare -F | awk '$3 ~ /^test_/ {print $3}'); fi
passed=0; failed=0
for t in $tests; do
  if out=$(run_test "$t" 2>&1); then passed=$((passed + 1)); echo "PASS $t"
  else failed=$((failed + 1)); echo "FAIL $t"; printf '%s\n' "$out" | sed 's/^/    /'; fi
done
echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]
