#!/usr/bin/env bash
# The test-counts rule over one job's go test -json events: a skipped test, a package with no passing
# test, a failed test, a package that failed with no test failed, and go test's own timeout, each a red
# line of its own, then one summary line. Its page: docs/go-lib.md, "Failure messages". Until the
# shared counts action lands, this script is the rule; its starting text is the inline step of go-run's
# and go-proc's test.yml.
#
# In (environment): CI_TEST_JSON (the events; other lines are passed over), STATUS (go test's or the
# task's exit status), JOB, LABEL ("<test-timeout> × <scale> on <runner>"), RACE (true or false), RUN
# (non-empty on a hunt, which runs one test, so a package with no passing test is not red there).
# Out: one ::error line per finding, "tests: ..." to stdout and the job summary, exit 1 on any finding.
set -uo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

events=$(jq -R -n -c '[inputs | fromjson? | select(type == "object" and (.Package | type) == "string")]' \
  "${CI_TEST_JSON:?}" 2>/dev/null | tr -d '\r')
[ -n "$events" ] || events='[]'

count() { jq --arg a "$1" '[.[] | select(.Test != null and .Action == $a)] | length' <<<"$events"; }
passed=$(count pass)
failed=$(count fail)
skipped=$(count skip)
race=off
[ "${RACE:-false}" = true ] && race=on

findings=$(jq -r --arg job "${JOB:-unit}" --arg label "${LABEL:-}" --arg hunt "${RUN:+yes}" '
  . as $e
  # go test hit its own -timeout: the binary panics with "test timed out after <d>".
  | ([$e[] | select(.Action == "output" and ((.Output // "") | test("^panic: test timed out after ")))
      | .Output | capture("after (?<d>[^ \n]+)").d] | unique) as $timeouts
  | ([$e[] | select(.Action == "output" and ((.Output // "") | test("^panic: test timed out after "))) | .Package] | unique) as $late
  | (if ($timeouts | length) > 0 then ["unit: deadline: \($job) passed \($timeouts[0]) (\($label)): \($late | join(" "))"] else [] end)
  + [$e[] | select(.Test != null and .Action == "skip") | "unit: \(.Package): \(.Test) was skipped"]
  + [$e[] | select(.Test != null and .Action == "fail") | "unit: \(.Package): \(.Test) failed"]
  + [$e | map(select(.Test == null and (.Action == "pass" or .Action == "fail" or .Action == "skip")))
      | group_by(.Package)[] | last | .Package as $p | .Action as $a
      | ($e | map(select(.Package == $p and .Test != null)) ) as $tests
      | if $a == "fail" then
          if ($tests | any(.Action == "fail")) or ($late | index($p)) then empty
          else "unit: \($p): failed with no test failed: a build error, a panic outside a test, or TestMain (see the log above)" end
        elif $hunt == "" and ($tests | any(.Action == "pass") | not) then "unit: \($p): no test passed"
        else empty end]
  | .[]' <<<"$events")

if [ -z "$findings" ]; then
  if [ "$events" = '[]' ]; then
    findings="unit: no test ran: CI_TEST_JSON holds no go test -json events"
  elif [ "${STATUS:-0}" != 0 ]; then
    findings="unit: go test exited ${STATUS} with every package green: see the log above"
  fi
fi

line="tests: $passed passed, $failed failed, $skipped skipped (race $race)"
echo "$line"
summary "${JOB:-unit}: $line"
if [ -n "$findings" ]; then
  while IFS= read -r f; do
    echo "::error title=go-lib::$f"
    summary "$f"
  done <<<"$findings"
  exit 1
fi
