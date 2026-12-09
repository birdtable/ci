# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A failed test is red by name; a package that failed with no test failed (a build error, a panic
# outside a test, TestMain) is red with its own line.
check() {
  put ev.json '{"Action":"fail","Package":"ex.com/a","Test":"TestA"}' '{"Action":"fail","Package":"ex.com/a"}' '{"Action":"fail","Package":"ex.com/b"}'
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=1
  want_exit 1
  want_says 'unit: ex.com/a: TestA failed'
  want_not_says 'unit: ex.com/a: failed with no test failed'
  want_says 'unit: ex.com/b: failed with no test failed'
}
break_file=go-lib/counts.sh
break_from='  + [$e[] | select(.Test != null and .Action == "fail") | "unit: \(.Package): \(.Test) failed"]'
break_to=''
