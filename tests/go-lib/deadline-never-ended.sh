# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The stream was cut after the timeout's panic, so the package has no end: it did not pass, and the line
# is printed.
check() {
  put cut.json '{"Action":"start","Package":"ex.com/a"}' \
    '{"Action":"output","Package":"ex.com/a","Test":"TestA","Output":"panic: test timed out after 10m0s\n"}'
  run go-lib/deadline.sh CI_TEST_JSON=cut.json JOB=unit "LABEL=10m × 1 on ubuntu-latest"
  want_exit 1
  want_says 'unit: deadline: unit passed 10m0s (10m × 1 on ubuntu-latest): ex.com/a'
}
break_file=go-lib/deadline.sh
break_from='| .late + [.open[]]'
break_to='| .late'
