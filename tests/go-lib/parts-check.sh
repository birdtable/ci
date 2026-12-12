# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The parts job: green when the records of a job's parts hold every listed test once; red on a test run
# in no part or in two, and on a part with no record.
record() { # $1 part, $2... tests it ran
  local i=$1
  shift
  put "rec/$i.json" "$(jq -n -c --argjson part "$i" '{kind: "unit", runner: "ubuntu-latest", domain: "all",
    part: $part, parts: 2, listed: [["p","TestA"],["p","TestB"]], ran: [$ARGS.positional[] | ["p", .]],
    passed: ($ARGS.positional | length), failed: 0, skipped: 0}' --args "$@")"
}
judge() {
  run go-lib/parts.sh "RECORDS=$work/rec" \
    'UNIT_JOBS=[{"runner":"ubuntu-latest","domain":"all","part":1,"parts":2},{"runner":"ubuntu-latest","domain":"all","part":2,"parts":2}]'
}

check() {
  record 1 TestA
  record 2 TestB
  judge
  want_exit 0
  want_summary '2 parts, 2 tests listed, 2 runs: 2 passed, 0 failed, 0 skipped'
  record 2
  judge
  want_exit 1
  want_says 'ran in no part (1): p TestB'
  record 2 TestB TestA
  judge
  want_exit 1
  want_says 'ran more than once (1): p TestA'
  rm "$work/rec/2.json"
  judge
  want_exit 1
  want_says 'no record of part 2 of 2'
}
break_file=go-lib/parts.sh
break_from='      | ($listed - $ran) as $never'
break_to='      | [] as $never'
