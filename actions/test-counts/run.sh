#!/usr/bin/env bash
# test-counts' judge of one go test -json stream. See docs/test-counts.md.
#
# In (environment): JSON, the path of the file go test -json wrote.
# Out: passed, failed, skipped and unfinished counts to $GITHUB_OUTPUT; the counts and a table of
# every test or package that made it red to $GITHUB_STEP_SUMMARY (each is stdout when unset); the
# output of each such test, and of a package that failed with no failed test, to the log, read as
# text alone; and exit 1 with ::error lines when red.
#
# Red on: a failed test or package, a skipped test (a package with no test files is not a test),
# a build failure, a test or package that started and never ended (a panic outside the test's own
# goroutine, a killed binary, a cut stream), and no test passed.
#
# Starting text: go-proc's "test counts" step in .github/workflows/test.yml (the jq counts and the
# failed and skipped tests' output), with hatch's rules for an unfinished test and a build failure.
set -euo pipefail

say() { echo "::error title=test-counts::$*"; }

if [ -z "${JSON:-}" ]; then
  say "json is empty: pass the path of the file go test -json wrote"
  exit 1
fi
if [ ! -f "$JSON" ]; then
  say "json names no file: go test -json's output was not written there"
  exit 1
fi

summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}
output=${GITHUB_OUTPUT:-/dev/stdout}

# One event per line; any line that is not a JSON object is left out (go's own notes on stderr, a
# runner's carriage returns). A file of none of them has no pass, so it is red below.
events=$(mktemp)
trap 'rm -f "$events"' EXIT
jq -R -c 'fromjson? | select(type == "object")' "$JSON" >"$events"

# Each name is shown as printable ASCII alone, so a test's name cannot carry a line break or a
# control character into the log, an annotation or the summary.
report=$(jq -s -c '
  def ended: .Action == "pass" or .Action == "fail" or .Action == "skip";
  def shown: tostring | gsub("[^ -~]"; "?");
  def key: [(.Package // "" | shown), (.Test // "" | shown)];
  (map(select(.Test != null))) as $t
  | (map(select(.Test == null and .Package != null))) as $p
  | ([$t[] | select(.Action == "run") | key] | unique) as $started
  | ([$t[] | select(ended) | key] | unique) as $done
  | ([$p[] | select(.Action == "start") | .Package | shown] | unique) as $pstarted
  | ([$p[] | select(ended) | .Package | shown] | unique) as $pdone
  | {
      passed: [$t[] | select(.Action == "pass")] | length,
      failed: [$t[] | select(.Action == "fail") | key] | unique,
      skipped: [$t[] | select(.Action == "skip") | key] | unique,
      unfinished: ($started - $done),
      build: ([.[] | select(.Action == "build-fail") | (.ImportPath // .Package // "") | shown]
              + [$p[] | select(.Action == "fail" and (.FailedBuild // "") != "") | .FailedBuild | shown]
             | unique),
      pfailed: [$p[] | select(.Action == "fail" and (.FailedBuild // "") == "") | .Package | shown] | unique,
      punfinished: ($pstarted - $pdone)
    }
  # A package that failed with no failed, unfinished or unbuilt test of its own is named alone.
  | .plone = (.pfailed - ([.failed[], .unfinished[]] | map(.[0])) - .build)
  | del(.pfailed)' "$events")

field() { jq -r --arg f "$1" '.[$f]' <<<"$report"; }
count() { jq -r --arg f "$1" '.[$f] | length' <<<"$report"; }
# The first ten names of a list, and how many more there are.
names() {
  jq -r --arg f "$1" '.[$f] as $l | ($l[:10] | map(if type == "array" then .[0] + " " + .[1] else . end) | join(", "))
    + (if ($l | length) > 10 then ", and \(($l | length) - 10) more" else "" end)' <<<"$report"
}

passed=$(field passed)
failed=$(count failed)
skipped=$(count skipped)
unfinished=$(count unfinished)
build=$(count build)
punfinished=$(count punfinished)
plone=$(count plone)

line="tests: $passed passed, $failed failed, $skipped skipped, $unfinished unfinished"
echo "$line"
{
  echo "passed=$passed"
  echo "failed=$failed"
  echo "skipped=$skipped"
  echo "unfinished=$unfinished"
} >>"$output"

red=0
[ "$failed" = 0 ] || { say "failed ($failed): $(names failed)"; red=1; }
[ "$skipped" = 0 ] || { say "skipped ($skipped), and a skip proves nothing on this runner: $(names skipped)"; red=1; }
[ "$unfinished" = 0 ] || { say "started and never ended ($unfinished), a panic outside the test or a killed binary: $(names unfinished)"; red=1; }
[ "$build" = 0 ] || { say "did not build ($build): $(names build)"; red=1; }
[ "$punfinished" = 0 ] || { say "package started and never ended ($punfinished), the stream is cut: $(names punfinished)"; red=1; }
[ "$plone" = 0 ] || { say "package failed with no failed test ($plone): $(names plone)"; red=1; }
[ "$passed" != 0 ] || { say "no test passed: is this go test -json's output, and did any test run?"; red=1; }

# The summary: the counts, then one row per test or package that made the run red. Pipes and
# backticks in a name are replaced, so a name cannot break the table.
{
  echo "$line"
  if [ "$red" = 1 ]; then
    echo
    echo "| What | Package | Test |"
    echo "|---|---|---|"
    jq -r '
      def cell: gsub("[|`]"; "?");
      (.failed[] | "| failed | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      (.skipped[] | "| skipped | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      (.unfinished[] | "| never ended | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      (.build[] | "| did not build | `\(cell)` | |"),
      (.punfinished[] | "| package never ended | `\(cell)` | |"),
      (.plone[] | "| package failed | `\(cell)` | |")
    ' <<<"$report"
  fi
} >>"$summary"

# Each failed, skipped or unfinished test's own output, and each build failure's, in the log. It is
# printed with workflow commands stopped, so a line a test prints cannot act as one.
if [ "$red" = 1 ]; then
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::stop-commands::$token"
  jq -j -s --argjson plone "$(jq -c .plone <<<"$report")" '
    def ended: .Action == "pass" or .Action == "fail" or .Action == "skip";
    def k: (.Package // "") + " " + (.Test // "");
    (map(select(.Test != null))) as $t
    | ([$t[] | select(.Action == "run") | k] | unique) as $started
    | ([$t[] | select(ended) | k] | unique) as $done
    | ([$t[] | select(.Action == "fail" or .Action == "skip") | k] + ($started - $done)) as $bad
    | .[]
    | select((.Action == "output" and .Test != null and (k as $x | $bad | index($x)))
             or (.Action == "output" and .Test == null
                 and (((.Package // "") | gsub("[^ -~]"; "?")) as $p | $plone | index($p)))
             or .Action == "build-output")
    | .Output // empty' "$events" | tr -d '\r' | awk 1 # awk ends the last line, so the token below starts one
  echo "::$token::"
  exit 1
fi
