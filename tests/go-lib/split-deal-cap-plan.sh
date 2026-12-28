# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The tables of a whole plan are capped at 24576 bytes, since the gate job gets every copy of them in one environment
# variable (split-deal-needs.sh): the runners split by time have an even part each, and a runner's shares an even part
# of that.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  put times.json "{\"macos-latest\":$seconds,\"macos-15\":$seconds}"
  jq -n -c '{"./kern": {rest: 1, tests: ([range(1000) | {key: "Test\("x" * 29)\(. + 1000000)", value: (2000 - .)}] | from_entries)}}
    | {"macos-latest": ., "macos-15": .}' >"$work/tests.json"
  run go-lib/split.sh "${in[@]}" 'OS=["macos-latest","macos-15"]' 'SPLIT={"macos":{"by":"time","parts":5}}'
  want_exit 0
  want_jq split 'map_values([.jobs[].shares[] | select(.deal | add | length > 50)] | length) == {"macos-latest": 5, "macos-15": 5}' \
    'five shares with a table on each runner'
  local n
  n=$(jq '[.[].jobs[].shares[].deal | tojson | length] | add' <<<"$(got split)" | tr -d '\r')
  [ "$n" -le 24576 ] || fail "the tables of the plan: want at most 24576 bytes, got $n"
}
break_file=go-lib/split.sh
# The break gives each runner the whole of it.
break_from='plan_cap=$((plan_cap / timed_runners))'
break_to='plan_cap=$((plan_cap / 1))'
