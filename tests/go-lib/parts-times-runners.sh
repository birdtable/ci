# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The times entries are kept a runner: a runner whose every unit and os-leg job passed gets this run's times,
# one with a job that did not, or with no state in a record, keeps the old entry's, or is not in it. With no
# runner passed the outputs times and tests are false, so nothing is saved. job-state.sh writes the state.
plan() { # $1 runner -> its two jobs
  printf '{"runner":"%s","domain":"all","part":1,"parts":2},{"runner":"%s","domain":"all","part":2,"parts":2}' "$1" "$1"
}
record() { # $1 runner, $2 kind, $3 part: a part's record, with no state yet
  put "rec/$1-$3.json" "$(jq -n -c --arg runner "$1" --arg kind "$2" --argjson part "$3" '
    {kind: $kind, runner: $runner, domain: "all", part: $part, parts: 2, packed: false, times: {"./a": 5},
     tests: {"./a": {("Test\($part)"): 5}}, listed: [["a","Test1"],["a","Test2"]], ran: [["a","Test\($part)"]],
     passed: 1, failed: 0, skipped: 0}')"
}
state() { # $1 the record, $2 the job's state, $3 kind, $4 runner
  run go-lib/job-state.sh "RECORD=$work/rec/$1.json" "STATE=$2" "PART_KIND=$3" "PART_RUNNER=$4"
  want_exit 0
}
judge() {
  run go-lib/parts.sh "RECORDS=$work/rec" "UNIT_JOBS=[$(plan ubuntu-latest)]" \
    "LEG_JOBS=[$(plan windows-latest),$(plan macos-latest)]" "TIMES_OUT=$work/times.json" "TESTS_OUT=$work/tests.json"
  want_exit 0
}
want_times() { # $1 a jq filter's result for the entry a package
  [ "$(jq -c -S . "$work/times.json")" = "$1" ] || fail "TIMES_OUT: want $1, got '$(cat "$work/times.json")'"
}
all() { # $1 windows' second job's state, $2 ubuntu's
  local i
  for i in 1 2; do
    record ubuntu-latest unit "$i"
    state "ubuntu-latest-$i" "$2" unit ubuntu-latest
    record windows-latest os-leg "$i"
    state "windows-latest-$i" success os-leg windows-latest
    record macos-latest os-leg "$i"
    state "macos-latest-$i" success os-leg macos-latest
  done
  state windows-latest-2 "$1" os-leg windows-latest
}
old='{"macos-latest":{"./a":1},"ubuntu-latest":{"./a":1},"windows-latest":{"./a":1}}'

check() {
  # One red job keeps its runner's old times; a job with no parts that did not pass does so too.
  all failure success
  state macos-latest-unparted cancelled os-leg macos-latest
  put times.json "$old"
  put tests.json '{"windows-latest":{"./a":{"tests":{"Old":2},"rest":0}}}'
  judge
  want_times '{"macos-latest":{"./a":1},"ubuntu-latest":{"./a":10},"windows-latest":{"./a":1}}'
  jq -e '."windows-latest"."./a".tests == {Old: 2} and (."ubuntu-latest"."./a".tests | length) == 2 and (has("macos-latest") | not)' \
    >/dev/null "$work/tests.json" || fail "TESTS_OUT: got '$(cat "$work/tests.json")'"
  want_out times true
  want_out tests true
  want_summary 'test times not taken, a job of the runner did not pass: macos-latest, windows-latest'

  # No old entry, or one that is no object: a runner not taken is not in it.
  rm "$work/times.json" "$work/tests.json"
  judge
  want_times '{"ubuntu-latest":{"./a":10}}'
  put times.json 'no json'
  judge
  want_times '{"ubuntu-latest":{"./a":10}}'

  # A re-run that passed writes over the marker of the job with no parts.
  state macos-latest-unparted success os-leg macos-latest
  judge
  want_times '{"macos-latest":{"./a":10},"ubuntu-latest":{"./a":10}}'

  # A record with no state did not pass, and with no runner passed there is nothing to save.
  rm -r "$work/rec" "$work/times.json" "$work/tests.json"
  all failure failure
  record macos-latest os-leg 1
  put times.json "$old"
  judge
  want_times "$old"
  want_out times false
  want_out tests false
}
break_file=go-lib/parts.sh
# The break takes every runner, whatever its jobs did.
break_from='map(select(all(.[]; .state == "success")))'
break_to='map(select(true))'
