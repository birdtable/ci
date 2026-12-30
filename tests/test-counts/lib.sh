#!/usr/bin/env bash
# The test-counts suite: bash tests/run.sh test-counts from the repository's root. Needs bash and jq.
# standard-test.yml's test-counts-fixtures job runs the whole action on each fixture.
set -euo pipefail
cd "$(dirname "$0")/../.."

fails=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; fails=$((fails + 1)); }

# test-counts: each tests/test-counts/<name>.jsonl, a stream go test -json wrote, is judged by
# actions/test-counts/run.sh, with the inputs exit-status, every-package, no-test-packages, package-line and
# runner and allowed-skips when <name>.want sets them, on a Linux runner;
# <name>.want says the exit, an ::error line it must print ("says"),
# and the counts line, which must be in the log and the summary; an empty counts line is an input
# refused before anything is read, so no counts line and no output may be written; and, when set, a line
# or a list of lines, each of which the log must hold once ("prints"). A red run's log must stop workflow
# commands before any test's output and resume them at the end.
for f in tests/test-counts/*.jsonl; do
  name=$(basename "$f" .jsonl)
  want=tests/test-counts/$name.want
  [ -f "$want" ] || { fail "test-counts/$name" "no $want"; continue; }
  out=$(mktemp) gho=$(mktemp) ghs=$(mktemp)
  rec=$(mktemp)
  set +e
  JSON=$f EXIT_STATUS=$(jq -r '."exit-status" // ""' "$want") EVERY_PACKAGE=$(jq -r '."every-package" // "true"' "$want") \
    NO_TEST_PACKAGES=$(jq -r '."no-test-packages" // "" | if type == "string" then . else tojson end' "$want") \
    PACKAGE_LINE=$(jq -r '."package-line" // "" | if type == "string" then . else tojson end' "$want") \
    RUNNER_LABEL=$(jq -r '.runner // ""' "$want") RUNNER_OS=Linux \
    ALLOWED_SKIPS=$(jq -r '."allowed-skips" // "" | if type == "string" then . else tojson end' "$want") \
    SKIPS_RECORD=$rec GITHUB_OUTPUT=$gho GITHUB_STEP_SUMMARY=$ghs bash actions/test-counts/run.sh >"$out" 2>&1
  status=$?
  set -e
  want_exit=$(jq -r '.exit' "$want")
  says=$(jq -r '.says' "$want")
  counts=$(jq -r '.counts' "$want")
  lacks=$(jq -r '.prints // empty | if type == "array" then .[] else . end' "$want" | while IFS= read -r l; do
    [ "$(grep -cxF -- "$l" "$out")" = 1 ] || echo "'$l'"
  done)
  warns=$(jq -r '.warns // ""' "$want")
  warned=$(sed -n 's/^::warning title=test-counts:://p' "$out")
  record=$(jq -c '.record // empty' "$want")
  first=$(grep -n -m1 '^::stop-commands::' "$out" | cut -d: -f1 || true)
  token=$(grep -m1 '^::stop-commands::' "$out" | sed 's/^::stop-commands:://' || true)
  if [ "$status" != "$want_exit" ]; then
    fail "test-counts/$name" "run.sh exit $status, want $want_exit: $(tr '\n' ' ' <"$out")"
  elif [ -n "$says" ] && ! grep -qxF -- "::error title=test-counts::$says" "$out"; then
    fail "test-counts/$name" "no line '::error title=test-counts::$says' in: $(grep '^::error' "$out" | tr '\n' ' ')"
  elif [ -n "$record" ] && [ "$(jq -c . "$rec")" != "$record" ]; then
    fail "test-counts/$name" "record '$(cat "$rec")', want '$record'"
  elif [ "$warned" != "$warns" ]; then
    fail "test-counts/$name" "warnings '$warned', want '$warns'"
  elif [ -n "$lacks" ]; then
    fail "test-counts/$name" "not in the log once: $lacks"
  elif [ -z "$counts" ]; then
    if [ "$want_exit" != 1 ] || [ -s "$gho" ] || [ -s "$ghs" ] || grep -q '^tests: ' "$out"; then
      fail "test-counts/$name" "a refused input, yet it read the stream: $(tr '\n' ' ' <"$out")"
    else
      pass "test-counts/$name"
    fi
  elif ! grep -qxF -- "$counts" "$out" || ! grep -qxF -- "$counts" "$ghs"; then
    fail "test-counts/$name" "no line '$counts' in the log and the summary: $(head -1 "$out")"
  elif [ "$(grep -c -E '^(passed|failed|skipped|unfinished)=[0-9]+$' "$gho")" != 4 ]; then
    fail "test-counts/$name" "outputs: $(tr '\n' ' ' <"$gho")"
  elif [ "$want_exit" = 1 ] && { [ -z "$token" ] || [ "$(tail -1 "$out")" != "::$token::" ] ||
    grep -q -v -E '^(tests: |test-counts: names not listed: |allowed skip: |::warning title=test-counts::|::error title=test-counts::|::stop-commands::)' < <(head -n "$first" "$out"); }; then
    fail "test-counts/$name" "commands are not stopped around the tests' output: $(tr '\n' ' ' <"$out")"
  else
    pass "test-counts/$name"
  fi
  rm -f "$out" "$gho" "$ghs" "$rec"
done

# The line's planted break: with the comparison gone, over-line's stream goes green.
# The copy stands where run.sh does, beside go-lib, whose names.sh it reads.
tree=$(mktemp -d)
mkdir -p "$tree/actions/test-counts"
cp -R go-lib "$tree/go-lib"
broken=$tree/actions/test-counts/run.sh
# shellcheck disable=SC2016 # $limit is run.sh's own text, matched as written
sed 's/(.Elapsed \/\/ 0) > $limit/false/' actions/test-counts/run.sh >"$broken"
if cmp -s "$broken" actions/test-counts/run.sh; then
  fail "test-counts/line-break" "the break changed nothing"
elif JSON=tests/test-counts/over-line.jsonl PACKAGE_LINE=45 GITHUB_OUTPUT=/dev/null GITHUB_STEP_SUMMARY=/dev/null \
  bash "$broken" >/dev/null 2>&1; then
  pass "test-counts/line-break"
else
  fail "test-counts/line-break" "red with the comparison gone, so over-line is red for another reason"
fi
rm -rf "$tree"

echo "$fails failed"
[ "$fails" = 0 ]
