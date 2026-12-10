# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A domain with parts=N has N entries in each test job's matrix, and run names parts; with none the
# matrices are as they were. A task has its parts too (the plan is the same).
check() {
  local in=(TEST=true 'DOMAINS=["journeys","rest"]' 'RACE_PARTS=["journeys"]' 'OS=["ubuntu-latest","windows-latest"]'
    'LEG_SCRIPT={"windows-latest":"x.sh"}')
  run go-lib/plan.sh "${in[@]}"
  want_exit 0
  want_jq unit 'length == 2 and all(has("part") | not)' 'one unit job a domain, with no part'
  want_jq run '.parts == false' 'no parts job'
  run go-lib/plan.sh "${in[@]}" 'PARTS={"journeys":3}'
  want_exit 0
  want_jq unit 'map([.domain, .part, .parts]) == [["journeys",1,3],["journeys",2,3],["journeys",3,3],["rest",null,null]]' 'journeys in three, rest whole'
  want_jq legs 'length == 4 and map(select(.script)) == [.[0]]' 'the leg script on one entry'
  want_jq race 'map(.part) == [1,2,3]' 'race in three'
  want_jq run '.parts == true' 'the parts job'
  [[ $(got parts-id) =~ ^[0-9a-f]{12}$ ]] || fail "parts-id: want 12 hex, got '$(got parts-id)'"
  run go-lib/plan.sh "${in[@]}" 'PARTS={"journeys":3}' TASK=test
  want_exit 0
  want_jq unit 'map(.part) | . == [1,2,3,null]' 'a task job is split as well'
  want_jq run '.parts == true' 'the parts job, with a task'
}
break_file=go-lib/plan.sh
break_from="  run=\$(jq -c '.parts = true' <<<\"\$run\")"
break_to='  :'
