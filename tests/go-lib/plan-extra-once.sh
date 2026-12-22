# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# ubuntu-latest in an entry's systems is the runner input. A task on ubuntu-latest and on that runner's own
# label is one job of one name, in one entry or in two, and it keeps the entry's timeout.
plan() { # $1 extra-checks
  run go-lib/settings.sh 'MODULES=["."]' RUNNER=ubuntu-24.04-arm "EXTRA_CHECKS=$1"
  want_exit 0
  run go-lib/plan.sh TEST=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' 'OS=["ubuntu-latest"]' RUNNER=ubuntu-24.04-arm "EXTRA_CHECKS=$1"
  want_exit 0
}
check() {
  plan '[{"task":"link","systems":["ubuntu-latest","ubuntu-24.04-arm","windows-latest"],"timeout":7}]'
  want_jq extra 'map("\(.task) \(.runner) \(.minutes)") == ["link ubuntu-24.04-arm 7","link windows-latest 7"]' 'one job a runner, from one entry'
  plan '[{"task":"link","systems":["ubuntu-24.04-arm"]},{"task":"link","systems":["ubuntu-latest"],"timeout":10},{"task":"size","systems":["ubuntu-latest"]}]'
  want_jq extra 'map("\(.task) \(.runner) \(.minutes)") == ["link ubuntu-24.04-arm 10","size ubuntu-24.04-arm 10"]' 'one job a runner, from two entries of one timeout'
}
break_file=go-lib/plan.sh
break_from='  case $planned in *"$nl$task $r ${rep:-0}$nl"*) continue ;; esac'
break_to='  :'
