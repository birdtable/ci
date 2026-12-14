# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The plan: one unit job per domain on Linux; one os leg per domain on each other runner of os; race on
# the race parts, on Linux (race: linux) or on every runner (race: all); static per checks-os runner.
check() {
  run go-lib/plan.sh TEST=true STATIC=true 'DOMAINS=["kernel","app"]' 'RACE_PARTS=["kernel"]' \
    'OS=["ubuntu-latest","windows-latest","macos-latest"]' 'CHECKS_OS=["ubuntu-latest"]'
  want_exit 0
  want_jq unit 'map([.runner, .domain]) == [["ubuntu-latest","kernel"],["ubuntu-latest","app"]]' 'two Linux unit jobs'
  want_jq legs 'map([.runner, .domain]) == [["windows-latest","kernel"],["windows-latest","app"],["macos-latest","kernel"],["macos-latest","app"]]' 'a leg per other runner and domain'
  want_jq race 'map([.runner, .domain]) == [["ubuntu-latest","kernel"]]' 'race on kernel, on Linux'
  want_jq static 'length == 2' 'static per domain on Linux'
  want_jq run '.unit and .["os-leg"] and .race and .static' 'unit, os-leg, race and static on'
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=["kernel"]' 'OS=["ubuntu-latest","windows-latest"]' RACE=all
  want_jq race 'map(.runner) == ["ubuntu-latest","windows-latest"]' 'race on every runner'
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=["kernel"]' 'OS=["ubuntu-latest"]' RACE=off
  want_jq race 'length == 0' 'no race job'
  want_jq run '.race == false' 'race off in run'
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=["kernel"]' \
    'OS=["ubuntu-latest","macos-latest","windows-11-arm"]' RACE=legs
  want_jq race 'length == 0' 'no race job with race: legs'
  want_jq unit 'map(.race) == [true]' 'the unit job under -race'
  want_jq legs 'map([.runner, .race]) == [["macos-latest",true],["windows-11-arm",false]]' 'each leg under -race but windows arm'
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=["kernel"]' 'OS=["ubuntu-latest","windows-11-arm"]' RACE=all
  want_jq race 'map(.runner) == ["ubuntu-latest"]' 'no race job on windows arm'
  want_jq unit 'map(.race) == [false]' 'the unit job without -race under race: all'
}
break_file=go-lib/plan.sh
break_from='    { [ "$r" = "$linux" ] || [ "$r" = ubuntu-latest ]; } && continue'
break_to='    :'
