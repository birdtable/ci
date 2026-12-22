# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A task on ubuntu-latest and on the runner input's own label is one job, and one job has one timeout: two
# entries that give it two are refused by the task's name. The same two are two jobs, each with its own
# timeout, when the runner input is another.
two='[{"task":"size"},{"task":"link","systems":["ubuntu-latest"],"timeout":5},{"task":"link","systems":["ubuntu-24.04-arm"]}]'
check() {
  run go-lib/settings.sh 'MODULES=["."]' RUNNER=ubuntu-24.04-arm "EXTRA_CHECKS=$two"
  want_exit 1
  want_says 'go-lib: refused: extra-checks gives link two timeouts on ubuntu-24.04-arm: ubuntu-latest in systems is the runner input, so the two entries are one job'
  run go-lib/settings.sh 'MODULES=["."]' "EXTRA_CHECKS=$two"
  want_exit 0
  run go-lib/settings.sh 'MODULES=["."]' RUNNER=ubuntu-24.04-arm "EXTRA_CHECKS=${two/,\"timeout\":5/}"
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='  [ -z "$parted" ] ||'
break_to='  true ||'
