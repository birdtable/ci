# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib.yml's plan and the nightly's hand the job's minutes on in each extra-check row, and in the rows split
# by system: a row without them would give its job an empty limit.
list='["shards",{"task":"mounts","systems":["macos-latest","windows-latest"],"timeout":7}]'
check() {
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "EXTRA_CHECKS=$list" TEST_TIMEOUT=25m DEADLINE_SCALE=2
  want_exit 0
  want_jq extra 'map([.minutes, ."job-minutes"]) == [[10,20],[7,17],[7,17]]' "each row with its job's minutes"
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' 'OS=["ubuntu-latest"]' \
    FUZZTIME=off DEPS=false 'EXTRA_CHECKS=[{"task":"heavy","timeout":60,"systems":["ubuntu-latest","macos-latest"],"repeat":2}]'
  want_exit 0
  want_jq extra-by-os '[.macos, .other | map([.minutes, ."job-minutes", .rep])] == [[[60,70,1],[60,70,2]],[[60,70,1],[60,70,2]]]' \
    "each half's rows with their job's minutes"
}
break_file=go-lib/plan.sh
break_from='minutes: $minutes, "job-minutes": $job, rep: $rep}'
break_to='minutes: $minutes, rep: $rep}'
