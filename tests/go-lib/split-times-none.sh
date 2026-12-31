# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A system split by time with no entry of main's test times says so in the summary: its name, and what it was split
# by instead. With both entries it says nothing.
check() {
  stub_cmd go '
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m/eng example.com/m/cli ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt 'engine eng/...' 'rest ...'
  put eng/a_test.go 'package eng'
  put cli/a_test.go 'package cli'
  local in=(TEST=true 'DOMAINS=["engine","rest"]' 'OS=["ubuntu-latest","macos-latest"]' UNIT=true
    'SPLIT={"macos":{"by":"time","parts":2}}' TIMES=times.json TEST_TIMES=tests.json)
  local head="split: macos-latest: split by time, and no entry of main's test times was found for it:"

  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_summary "$head its packages weigh their size, and the hash deals the tests of a package it cuts"

  put times.json '{"macos-latest":{"./eng":2,"./cli":1}}'
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_summary "$head the hash deals the tests of a package it cuts"

  put tests.json '{"macos-latest":{"./eng":{"tests":{"TestA":2},"rest":0}}}'
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_no_summary 'no entry of main'

  rm -f "$work/times.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_summary "$head its packages weigh their size"
}
break_file=go-lib/split.sh
break_from='    [ "$by" != time ] || instead "$r" "$share"'
break_to='    :'
