# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# go test hit its -timeout: one red line naming the job, the label and the packages it stopped. With
# no timeout, nothing: every other rule over the events is actions/test-counts'.
check() {
  put late.json 'a line a task printed' '{"Action":"start","Package":"ex.com/a"}' \
    '{"Action":"output","Package":"ex.com/a","Output":"panic: test timed out after 10m0s\n"}' \
    '{"Action":"fail","Package":"ex.com/a"}'
  put green.json '{"Action":"pass","Package":"ex.com/a","Test":"TestA"}' '{"Action":"skip","Package":"ex.com/b","Test":"TestB"}'
  run go-lib/deadline.sh CI_TEST_JSON=late.json JOB=unit "LABEL=10m × 1 on ubuntu-latest"
  want_exit 1
  want_says 'unit: deadline: unit passed 10m0s (10m × 1 on ubuntu-latest): ex.com/a'
  run go-lib/deadline.sh CI_TEST_JSON=green.json JOB=unit
  want_exit 0
  want_not_says 'unit:'
}
break_file=go-lib/deadline.sh
break_from='if [ -n "$line" ]; then'
break_to='if false; then'
