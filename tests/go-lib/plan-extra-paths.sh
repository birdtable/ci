# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An extra-checks entry with paths runs when changes switched its check on, with or without code
# reached; one without paths runs on code reached, as before.
list='[{"task":"cross","paths":["tools/**"]},"always"]'
off='{"lint": false, "extra-check:cross": false}'
on='{"lint": false, "extra-check:cross": true}'
check() {
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "CHECKS=$off" "EXTRA_CHECKS=$list"
  want_exit 0
  want_jq extra 'map(.task) == ["always"]' 'no matching path: left out'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "CHECKS=$on" "EXTRA_CHECKS=$list"
  want_jq extra 'map(.task) == ["cross","always"]' 'a matching path'
  run go-lib/plan.sh TEST=false "CHECKS=$on" "EXTRA_CHECKS=$list"
  want_jq extra 'map(.task) == ["cross"]' 'a matching path and no code'
  want_jq run '."extra-check" == true' 'on in run'
  run go-lib/plan.sh TEST=false "CHECKS=$off" "EXTRA_CHECKS=$list"
  want_jq run '."extra-check" == false' 'nothing to run, so gate may see it skipped'
  run go-lib/plan.sh TEST=false 'CHECKS={}' "EXTRA_CHECKS=$list"
  want_jq extra 'map(.task) == ["cross"]' 'a check changes does not name runs'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' "CHECKS=$on" "EXTRA_CHECKS=$list" RUN=TestX
  want_jq extra 'length == 0' 'a hunt runs its test alone'
  run go-lib/plan.sh TEST=true 'DOMAINS=["all"]' 'EXTRA_CHECKS=[{"task":"a","timeout":7.0}]'
  want_jq extra '.[0].minutes | tostring == "7"' '7.0 is the number 7 to the job arithmetic'
}
break_file=go-lib/plan.sh
break_from='    | select(if .paths == [] then $test'
break_to='    | select(if true then $test'
