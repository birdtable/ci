# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# unit: false drops the unit job alone: the other runners keep their legs and race keeps its job.
check() {
  run go-lib/plan.sh UNIT=false TEST=true 'DOMAINS=["all"]' 'RACE_PARTS=["all"]' 'OS=["ubuntu-latest","windows-latest"]'
  want_exit 0
  want_jq unit 'length == 0' 'no unit job'
  want_jq legs 'map(.runner) == ["windows-latest"]' 'the other legs stay'
  want_jq run '.unit == false and ."os-leg" == true and .race == true' 'unit alone off in run'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]'
  want_jq run '.unit == true' 'unit on by default'
}
break_file=go-lib/plan.sh
break_from='if [ "${UNIT:-true}" = true ]; then'
break_to='if true; then'
