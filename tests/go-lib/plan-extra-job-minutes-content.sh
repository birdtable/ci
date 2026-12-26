# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# content.yml's plan hands the job's minutes on in each extra-check row, one with an artifact too.
check() {
  run content/plan.sh SKIP=false LINKS=true SECRETS=true VALIDATE=v \
    'EXTRA_CHECKS=["lint",{"run":"bin/a.sh","timeout":4,"artifact":"dist/out"}]'
  want_exit 0
  want_jq extra 'map([.minutes, ."job-minutes"]) == [[10,20],[4,14]]' "each row with its job's minutes"
}
break_file=content/plan.sh
break_from='minutes, "job-minutes", go'
break_to='minutes, go'
