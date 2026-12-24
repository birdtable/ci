# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# extra-checks: one job per task and system on a run that reaches code, a name on Linux; none on a run
# that reaches no code, nor on a hunt.
list='["shards",{"task":"mounts","systems":["ubuntu-latest","windows-latest"]},{"task":"short","timeout":7}]'
check() {
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "EXTRA_CHECKS=$list"
  want_exit 0
  want_jq extra 'map("\(.task) \(.runner)") == ["shards ubuntu-latest","mounts ubuntu-latest","mounts windows-latest","short ubuntu-latest"]' 'one job each'
  want_jq extra '.[:3] | all(.minutes == 10)' 'ten minutes by default'
  want_jq extra '.[3].minutes == 7' "an entry's own timeout"
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "EXTRA_CHECKS=$list" TEST_TIMEOUT=25m DEADLINE_SCALE=2
  want_jq extra 'map(.minutes) == [10,10,10,7]' 'test-timeout does not move it'
  want_jq run '."extra-check" == true' 'extra-check on in run'
  run go-lib/plan.sh TEST=true UNIT=false RACE=off "EXTRA_CHECKS=$list"
  want_jq extra 'length == 4' 'with no domain, still every check'
  run go-lib/plan.sh TEST=false "EXTRA_CHECKS=$list"
  want_jq extra 'length == 0' 'no code, no check'
  want_jq run '."extra-check" == false' 'off in run'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "EXTRA_CHECKS=$list" RUN=TestX
  want_jq extra 'length == 0' 'a hunt runs its test alone'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]'
  want_jq run '."extra-check" == false' 'none by default'
}
break_file=go-lib/plan.sh
break_from='    | "\(.task)\t\(.runner)\t\(.minutes)\t\(.["job-minutes"])\t\(.rep)"'
break_to='    | empty'
