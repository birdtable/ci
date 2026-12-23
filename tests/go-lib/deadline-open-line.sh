# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test left a prompt with no line end, and go test -json joined the timeout's panic to it: the line is
# printed all the same.
check() {
  put open.json '{"Action":"start","Package":"ex.com/a"}' \
    '{"Action":"output","Package":"ex.com/a","Test":"TestPrompt","Output":"> panic: test timed out after 15m0s\n"}' \
    '{"Action":"fail","Package":"ex.com/a"}'
  run go-lib/deadline.sh CI_TEST_JSON=open.json JOB=unit "LABEL=15m × 1 on ubuntu-latest"
  want_exit 1
  want_says 'unit: deadline: unit passed 15m0s (15m × 1 on ubuntu-latest): ex.com/a'
}
break_file=go-lib/deadline.sh
break_from='capture("panic: test'
break_to='capture("^panic: test'
