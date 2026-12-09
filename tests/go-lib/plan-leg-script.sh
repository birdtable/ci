# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# leg-script puts a runner's script on the first of that runner's os legs alone, so it runs once per run;
# no other leg, and no leg of a runner it does not name, carries a script.
check() {
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel","app"]' 'RACE_PARTS=[]' \
    'OS=["ubuntu-latest","windows-latest","macos-latest"]' 'LEG_SCRIPT={"macos-latest":"scripts/rosetta.sh"}'
  want_exit 0
  want_jq legs 'map([.runner, .domain, .script]) == [["windows-latest","kernel",null],["windows-latest","app",null],["macos-latest","kernel","scripts/rosetta.sh"],["macos-latest","app",null]]' \
    'the script on the first macOS leg alone'
  want_jq unit 'all(.[]; has("script") | not)' 'no script on a unit job'
  run go-lib/plan.sh TEST=true 'DOMAINS=["kernel"]' 'RACE_PARTS=[]' 'OS=["ubuntu-latest","macos-latest"]'
  want_jq legs 'all(.[]; has("script") | not)' 'no script without leg-script'
}
break_file=go-lib/plan.sh
break_from="      script=''"
break_to='      :'
