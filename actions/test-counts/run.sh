#!/usr/bin/env bash
# test-counts' judge of one go test -json stream. See docs/test-counts.md.
#
# In (environment): JSON, the path of the file go test -json wrote; EXIT_STATUS, go test's exit
# status, or empty when the caller does not pass it; EVERY_PACKAGE, true (the default) or false;
# NO_TEST_PACKAGES, a JSON list of import paths that EVERY_PACKAGE does not count, or empty;
# PACKAGE_LINE, the most seconds a package may take (a number, or {"<runner>": s, "default": s}),
# or empty; RUNNER_LABEL, the runner label that picks the object's entry; ALLOWED_SKIPS, a JSON list of
# {"package", "test", "system", "why"}, the skips that are not red on that system, or empty; RUNNER_OS, the
# runner's system, as GitHub sets it; SKIPS_RECORD, a path to write {"ran", "skipped"} to: this system's
# listed entries whose package passed, and those that skipped. Empty, or no listed skips: nothing;
# NAMES, true to list each top-level test with its outcome in the log; anything else lists none.
# Out: passed, failed, skipped and unfinished counts to $GITHUB_OUTPUT; the counts and a table of
# every test or package that made it red to $GITHUB_STEP_SUMMARY (each is stdout when unset); one
# line a top-level test to the log, with NAMES; the output of each test that made it red, of a package
# that failed with no failed test, of a package from its timeout's panic on, and each race detector's
# report whole, to the log, read as
# text alone; and exit 1 with ::error lines when red.
#
# Red on: a failed test or package, a skipped test ALLOWED_SKIPS does not name here, a build failure, a test that started more often
# than it ended (-count runs it more than once) or a package that never ended (a panic outside the test's own goroutine, a killed binary, a cut stream), a package
# with no passing test, its test files none (unless EVERY_PACKAGE is false or NO_TEST_PACKAGES names
# it), a package over PACKAGE_LINE, a non-zero EXIT_STATUS when nothing else is red, no test
# passed, and a list by name (NAMES) that could not be made.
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
case ${EVERY_PACKAGE:-true} in true | false) ;; *)
  say "every-package is not true or false"
  exit 1
  ;;
esac
if [ -n "${EXIT_STATUS:-}" ] && ! [[ $EXIT_STATUS =~ ^[0-9]{1,3}$ ]]; then
  say "exit-status is not a number: pass the exit status of the step that ran go test"
  exit 1
fi
exempt=${NO_TEST_PACKAGES:-[]}
if ! jq -e 'type == "array" and all(.[]; type == "string")' >/dev/null 2>&1 <<<"$exempt"; then
  say "no-test-packages is not a JSON list of import paths"
  exit 1
fi

allowed=${ALLOWED_SKIPS:-[]}
if ! jq -e 'type == "array" and all(.[]; type == "object" and keys == ["package", "system", "test", "why"]
    and all(.[]; type == "string" and . != "") and (.system | IN("linux", "darwin", "windows")))' >/dev/null 2>&1 <<<"$allowed"; then
  say 'allowed-skips is not a JSON list of {package, test, system, why} objects, system one of linux, darwin or windows'
  exit 1
fi
# The system as go names it; any other value allows nothing.
case ${RUNNER_OS:-} in
Linux) system=linux ;;
macOS) system=darwin ;;
Windows) system=windows ;;
*) system='' ;;
esac

# The line for this runner, in seconds; null is no line.
limit=null
if [ -n "${PACKAGE_LINE:-}" ]; then
  if ! limit=$(jq -rn --arg v "$PACKAGE_LINE" --arg r "${RUNNER_LABEL:-}" '
    def secs: type == "number" and . > 0;
    $v | fromjson
    | if secs then .
      elif type == "object" and length > 0 and all(.[]; secs) then .[$r] // .default // "null"
      else error("not a line") end' 2>/dev/null); then
    say 'package-line is not a number of seconds above 0, or a JSON object of such numbers'
    exit 1
  fi
fi

# shellcheck source=go-lib/names.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../go-lib/names.sh"
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}
output=${GITHUB_OUTPUT:-/dev/stdout}

# One event per line; any line that is not a JSON object is left out (go's own notes on stderr, a
# runner's carriage returns). A file of none of them has no pass, so it is red below.
events=$(mktemp)
trap 'rm -f "$events"' EXIT
jq -R -c 'fromjson? | select(type == "object")' "$JSON" >"$events"

# For both readings of the events below. unended: the tests, each as k names it, with more run events
# than ends. Events are counted, not names: under -count a test can end in one round and hang in a later one.
defs='
  def ended: .Action == "pass" or .Action == "fail" or .Action == "skip";
  def unended(k): map(select(.Action == "run" or ended)) | group_by(k)
    | map(select((map(select(.Action == "run")) | length) > (map(select(ended)) | length)) | .[0] | k);
'

# Each name is shown as printable ASCII alone, so a test's name cannot carry a line break or a
# control character into the log, an annotation or the summary.
report=$(jq -s -c --argjson exempt "$exempt" --argjson limit "$limit" --argjson allowed "$allowed" --arg system "$system" "$defs"'
  def shown: tostring | gsub("[^ -~]"; "?");
  def key: [(.Package // "" | shown), (.Test // "" | shown)];
  # Matched on the names as go wrote them, not as they are shown.
  def named: . as $e | any($allowed[]; .system == $system and .package == $e.Package and .test == $e.Test);
  (map(select(.Test != null))) as $t
  | (map(select(.Test == null and .Package != null))) as $p
  | ([$p[] | select(.Action == "start") | .Package | shown] | unique) as $pstarted
  | ([$p[] | select(ended) | .Package | shown] | unique) as $pdone
  | ([$t[] | select(.Action == "pass") | .Package | shown] | unique) as $ppassed
  | {
      passed: [$t[] | select(.Action == "pass")] | length,
      failed: [$t[] | select(.Action == "fail") | key] | unique,
      skipped: [$t[] | select(.Action == "skip") | key] | unique,
      unlisted: [$t[] | select(.Action == "skip" and (named | not)) | key] | unique,
      allowed: [$t[] | select(.Action == "skip" and named) | . as $e
        | key + [first($allowed[] | select(.system == $system and .package == $e.Package and .test == $e.Test) | .why | shown)]] | unique,
      # A listed skip of this system that did not happen: its package passed here and no event skipped
      # the test. A run of chosen tests (every-package false) says so only of a test it ran.
      stale: [$allowed[] | . as $a | select(.system == $system)
        | select(any($p[]; .Action == "pass" and .Package == $a.package))
        | select(any($t[]; .Package == $a.package and .Test == $a.test and .Action == "skip") | not)
        | select(env.EVERY_PACKAGE != "false" or any($t[]; .Package == $a.package and .Test == $a.test))
        | [($a.package | shown), ($a.test | shown)]] | unique,
      unfinished: ($t | unended(key)),
      build: ([.[] | select(.Action == "build-fail") | (.ImportPath // .Package // "") | shown]
              + [$p[] | select(.Action == "fail" and (.FailedBuild // "") != "") | .FailedBuild | shown]
             | unique),
      pfailed: [$p[] | select(.Action == "fail" and (.FailedBuild // "") == "") | .Package | shown] | unique,
      punfinished: ($pstarted - $pdone),
      # A package that ended green and no test of its own passed: all skipped, none matched, or
      # no test files (such a package ends as skip), less the packages no-test-packages names.
      nopass: (([$p[] | select(.Action == "pass" or .Action == "skip") | .Package | shown] | unique)
               - $ppassed - ($exempt | map(shown))),
      # A package whose go test took longer than the line, with its longest time.
      slow: ([$p[] | select($limit != null and (.Action == "pass" or .Action == "fail")
                and (.Elapsed // 0) > $limit) | {p: (.Package | shown), s: .Elapsed}]
             | group_by(.p) | map([.[0].p, (map(.s) | max)]))
    }
  # A package that failed with no failed, unfinished or unbuilt test of its own is named alone.
  | .plone = (.pfailed - ([.failed[], .unfinished[]] | map(.[0])) - .build)
  | del(.pfailed)' "$events")

if [ -n "${SKIPS_RECORD:-}" ] && [ "$allowed" != '[]' ]; then
  jq -s -c --argjson allowed "$allowed" --arg system "$system" '. as $events | [$allowed[] | select(.system == $system)
    | {package, test, system}] as $mine
    | {ran: [$mine[] | . as $a | select(any($events[]; .Test == null and .Action == "pass" and .Package == $a.package))],
       skipped: [$mine[] | . as $a | select(any($events[]; .Action == "skip" and .Package == $a.package and .Test == $a.test))]}' \
    "$events" >"$SKIPS_RECORD"
fi

# HUNT, from the input hunt, is false for every caller but a hunt job. Any other word holds back, unless
# HUNT_VISIBILITY, the repository's visibility, is private or internal: the output of each package with a
# fuzz target among its tests, and of every package when HUNT_TASK, from task-events, says a caller's task
# wrote the events.
hold=false all=false
if [ "${HUNT-false}" != false ]; then
  case ${HUNT_VISIBILITY:-} in
  private | internal) ;;
  *)
    hold=true
    [ "${HUNT_TASK-false}" = false ] || all=true
    ;;
  esac
fi
# The held packages, by their names as shown in a held run.
held=$(jq -s -c --argjson hold "$hold" --argjson all "$all" "$name_defs"'
  if $hold | not then []
  else [.[] | select($all or (.Test // "" | tostring | startswith("Fuzz")))
        | (.Package // .ImportPath // "" | pkg), (.Package // "" | pkg)] | unique
  end' "$events")
# In a held run every package is named by pkg, and a test of a held package by ident (go-lib/names.sh):
# a subtest's name, a fuzz seed's among them, can hold what is held back. Lists keep their lengths, so
# the counts and red or green are those of any run.
report=$(jq -c --argjson hold "$hold" --argjson held "$held" "$name_defs"'
  def named: if $hold then pkg else . end;
  def at: if $hold then .[0] |= pkg | (if .[0] | IN($held[]) then .[1] |= ident else . end) else . end;
  (.failed, .unlisted, .unfinished, .allowed, .stale) |= map(at)
  | (.build, .punfinished, .plone, .nopass) |= map(named)
  | .slow |= map("\(.[0] | named) \(.[1] | if $hold and type != "number" then "?" else . end) s")' <<<"$report")

field() { jq -r --arg f "$1" '.[$f]' <<<"$report"; }
count() { jq -r --arg f "$1" '.[$f] | length' <<<"$report"; }
# The first ten names of a list, and how many more there are.
names() {
  jq -r --arg f "$1" '(.[$f] | unique) as $l | ($l[:10] | map(if type == "array" then .[0] + " " + .[1] else . end) | join(", "))
    + (if ($l | length) > 10 then ", and \(($l | length) - 10) more" else "" end)' <<<"$report"
}

# One line a top-level test, in a closed group of the log: test <system> <outcome> <package> <name>. Under -count
# the outcome is the worst of its rounds: unfinished, fail, skip, pass. A subtest's name is often made of its
# data, so none is listed. A name keeps letters, digits and printable ASCII, with ##[ broken, and workflow
# commands are stopped around the list, so no name can act as one. NAMES is an input of the step: a file of
# the tested code that writes to GITHUB_ENV does not reach it. A list that fails sets listing to failed and
# ends nothing: the resume line, the reasons and the red tests' output still follow.
listing=ok
list_tests() {
  if [ "${NAMES:-}" != true ]; then
    echo "test-counts: names not listed: the names input is not true, as when another repository is tested"
    return
  fi
  local token
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::group::tests by name"
  echo "::stop-commands::$token"
  jq -r -s --arg system "${system:-unknown}" --argjson hold "$hold" --argjson held "$held" "$defs$name_defs"'
    def listed: tostring | gsub("[^ -~\\p{L}\\p{N}]"; "?") | gsub("##\\["; "## [");
    map(select(.Test != null and (.Action == "run" or ended)))
    | map(select(.Test | tostring | contains("/") | not))
    | group_by([.Package, .Test])[]
    | (if unended(.Test) != [] then "unfinished"
       elif any(.[]; .Action == "fail") then "fail"
       elif any(.[]; .Action == "skip") then "skip"
       else "pass" end) as $outcome
    | (.[0].Package // "" | if $hold then pkg else listed end) as $p
    | "test \($system) \($outcome) \($p) \(.[0].Test | if $hold and ($p | IN($held[])) then ident else listed end)"' "$events" | tr -d '\r' | awk 1 || listing=failed # awk ends a line jq left half written
  echo "::$token::"
  echo "::endgroup::"
}

passed=$(field passed)
failed=$(count failed)
skipped=$(count skipped)
unfinished=$(count unfinished)
build=$(count build)
punfinished=$(count punfinished)
plone=$(count plone)
nopass=$(count nopass)
slow=$(count slow)
unlisted=$(count unlisted)

line="tests: $passed passed, $failed failed, $skipped skipped, $unfinished unfinished"
echo "$line"
{
  echo "passed=$passed"
  echo "failed=$failed"
  echo "skipped=$skipped"
  echo "unfinished=$unfinished"
} >>"$output"
list_tests

red=0
[ "$listing" = ok ] || { say "the tests could not be listed by name: see the log above"; red=1; }
[ "$failed" = 0 ] || { say "failed ($failed): $(names failed)"; red=1; }
[ "$unlisted" = 0 ] || { say "skipped ($unlisted), and a skip proves nothing on this runner: $(names unlisted)"; red=1; }
[ "$unfinished" = 0 ] || { say "started and never ended ($unfinished), a panic outside the test or a killed binary: $(names unfinished)"; red=1; }
[ "$build" = 0 ] || { say "did not build ($build): $(names build)"; red=1; }
[ "$punfinished" = 0 ] || { say "package started and never ended ($punfinished), the stream is cut: $(names punfinished)"; red=1; }
[ "$plone" = 0 ] || { say "package failed with no failed test ($plone): $(names plone)"; red=1; }
[ "$slow" = 0 ] || { say "package over its line of $limit s${RUNNER_LABEL:+ on $RUNNER_LABEL} ($slow): $(names slow)"; red=1; }
[ "$passed" != 0 ] || { say "no test passed: is this go test -json's output, and did any test run?"; red=1; }
if [ "${EVERY_PACKAGE:-true}" = true ] && [ "$passed" != 0 ] && [ "$nopass" != 0 ]; then
  say "package with no passing test ($nopass), no test files or its tests skipped or none run: $(names nopass)"
  red=1
fi
if [ "$red" = 0 ] && [ -n "${EXIT_STATUS:-}" ] && [ "$EXIT_STATUS" != 0 ]; then
  say "go test exited $EXIT_STATUS, and every package reads green: see the log above"
  red=1
fi

jq -r --arg system "$system" '.allowed[] | "allowed skip: \(.[0]) \(.[1]) on \($system) (\(.[2]))"' <<<"$report"
jq -r --arg system "$system" '.stale[]
  | "::warning title=test-counts::listed skip did not happen on \($system): \(.[0]) \(.[1])"' <<<"$report"

# The summary: the counts, the allowed skips, then one row per test or package that made the run red.
# Pipes and backticks in a name are replaced, so a name cannot break the table.
{
  echo "$line"
  jq -r 'def cell: gsub("[|`]"; "?");
    if (.allowed | length) == 0 then empty
    else "", "| Allowed skip in | Test | Why |", "|---|---|---|", (.allowed[] | "| `\(.[0] | cell)` | `\(.[1] | cell)` | \(.[2] | cell) |") end,
    (.stale[] | "", "Listed skip that did not happen: `\(.[0] | cell)` `\(.[1] | cell)`. Take it out of allowed-skips.")' <<<"$report"
  if [ "$red" = 1 ]; then
    echo
    echo "| What | Package | Test |"
    echo "|---|---|---|"
    jq -r '
      def cell: gsub("[|`]"; "?");
      def shortened: unique;
      ((.failed | shortened)[] | "| failed | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      ((.unlisted | shortened)[] | "| skipped | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      ((.unfinished | shortened)[] | "| never ended | `\(.[0] | cell)` | `\(.[1] | cell)` |"),
      (.build[] | "| did not build | `\(cell)` | |"),
      (.punfinished[] | "| package never ended | `\(cell)` | |"),
      (.plone[] | "| package failed | `\(cell)` | |"),
      (.slow[] | "| over its line | `\(cell)` | |"),
      (if env.EVERY_PACKAGE == "false" or .passed == 0 then empty else .nopass[] | "| no test passed | `\(cell)` | |" end)
    ' <<<"$report"
  fi
} >>"$summary"

# Each failed, skipped or unfinished test's own output, and each build failure's, in the log. A
# timeout's panic, which lists the running tests, can be filed under a test that has ended, so a
# package's output is printed from that line on, whichever test it is under. The panic is looked for
# anywhere in an output: go test -json joins it to a line a test left with no end. The race detector writes
# to stderr from any goroutine, so a report is filed under whichever test wrote last, or under none: a
# package's output is printed from a report's WARNING: DATA RACE to its closing line of =, or to the
# package's end when it has none. Only the warning starts a report: its opening and closing lines look
# the same. The state is each package's own, as their events mix in the stream. Each event is printed once,
# with workflow commands stopped, so a line a test prints cannot act as one.
if [ "$red" = 1 ]; then
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::stop-commands::$token"
  jq -j -s --argjson plone "$(jq -c .plone <<<"$report")" --argjson held "$held" --argjson hold "$hold" "$defs$name_defs"'
    def k: (.Package // "") + " " + (.Test // "");
    # In a held run an event of no package is held too: it cannot be told whose it is.
    def kept: ($held | length) == 0
      or (.Package // .ImportPath // "" | . != "" and (pkg | IN($held[]) | not));
    (map(select(.Test != null))) as $t
    | ([$t[] | select(.Action == "fail" or .Action == "skip") | k] + ($t | unended(k))) as $bad
    | foreach .[] as $e ({timedout: {}, racing: {}};
        ($e.Package // "") as $pk
        | (if $e.Action == "output" then $e.Output // "" | tostring else "" end) as $o
        | ($o | contains("WARNING: DATA RACE")) as $starts
        | if $o | contains("panic: test timed out after ") then .timedout[$pk] = true else . end
        # now: this event is part of a report, its closing line included.
        | .now = ($starts or .racing[$pk] == true)
        | .racing[$pk] = (.now and ($starts or ($o | contains("==================") | not)));
        . as $state | $e
    | select((.Action == "output" and .Test != null and (k as $x | $bad | index($x)))
             or (.Action == "output" and .Test == null
                 and (((.Package // "") | if $hold then pkg else gsub("[^ -~]"; "?") end) as $p | $plone | index($p)))
             or (.Action == "output" and $state.timedout[.Package // ""])
             or (.Action == "output" and $state.now)
             or .Action == "build-output")
    | select(kept)
    | .Output // empty)' "$events" | tr -d '\r' | awk 1 # awk ends the last line, so the token below starts one
  # One line for each held package that made the run red: how to run its tests in a checkout.
  jq -r --argjson held "$held" --argjson all "$all" --slurpfile events "$events" "$name_defs"'
    def name: ident | select(. != "?");
    ([.failed[], .unlisted[], .unfinished[]]) as $bad
    | ([$bad[] | .[0]] + .plone + .punfinished | unique) as $red
    | $held[] | select(IN($red[])) | . as $p
    | ([$bad[] | select(.[0] == $p) | .[1] | name]
       + [$events[] | select((.Package // "" | pkg) == $p) | .Test // "" | tostring | select(startswith("Fuzz")) | name]
       | unique) as $names
    | "test-counts: the output of \($p) is held back in this run, "
      + (if $all then "as a task wrote its events" else "as a fuzz target ran in it" end)
      + ". Run it in a checkout: go test "
      + (if $names == [] then "" else "-run \u0027^(\($names | join("|")))$\u0027 " end) + $p' <<<"$report"
  echo "::$token::"
  exit 1
fi
