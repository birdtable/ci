# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A package that ended pass did not time out, so a test of it that quotes the text turns nothing red. Its
# own run decides: the same package failing in a later run, for another reason, brings no line either.
check() {
  local quoted='{"Action":"output","Package":"ex.com/a","Test":"TestQuotes","Output":"got \"panic: test timed out after 10m0s\"\n"}'
  put quoted.json '{"Action":"start","Package":"ex.com/a"}' "$quoted" '{"Action":"pass","Package":"ex.com/a","Test":"TestQuotes"}' \
    '{"Action":"pass","Package":"ex.com/a"}'
  run go-lib/deadline.sh CI_TEST_JSON=quoted.json JOB=unit
  want_exit 0
  want_not_says 'unit:'
  put twice.json '{"Action":"start","Package":"ex.com/a"}' "$quoted" '{"Action":"pass","Package":"ex.com/a"}' \
    '{"Action":"start","Package":"ex.com/a"}' '{"Action":"fail","Package":"ex.com/a","Test":"TestOther"}' \
    '{"Action":"fail","Package":"ex.com/a"}'
  run go-lib/deadline.sh CI_TEST_JSON=twice.json JOB=unit
  want_exit 0
  want_not_says 'unit:'
}
break_file=go-lib/deadline.sh
break_from='IN("start", "fail")'
break_to='IN("start", "fail", "pass")'
