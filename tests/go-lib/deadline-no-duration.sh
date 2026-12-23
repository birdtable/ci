# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The text with no Go duration after it is no timeout's: a package that failed for another reason, and
# whose test prints a format string, brings no deadline line.
check() {
  put format.json '{"Action":"start","Package":"ex.com/a"}' \
    '{"Action":"output","Package":"ex.com/a","Test":"TestA","Output":"want \"panic: test timed out after %v\"\n"}' \
    '{"Action":"fail","Package":"ex.com/a","Test":"TestA"}' '{"Action":"fail","Package":"ex.com/a"}'
  run go-lib/deadline.sh CI_TEST_JSON=format.json JOB=unit
  want_exit 0
  want_not_says 'unit:'
}
break_file=go-lib/deadline.sh
break_from='(?<d>([0-9.]+(ms|us|µs|ns|h|m|s))+)'
break_to='(?<d>[^ \n]+)'
