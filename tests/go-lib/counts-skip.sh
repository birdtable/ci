# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A skipped test is red, by name: a test that skips on CI is a test CI never ran.
check() {
  put ev.json '{"Action":"pass","Package":"ex.com/a","Test":"TestA"}' '{"Action":"skip","Package":"ex.com/a","Test":"TestB"}' '{"Action":"pass","Package":"ex.com/a"}'
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=0
  want_exit 1
  want_says 'unit: ex.com/a: TestB was skipped'
  want_summary 'tests: 1 passed, 0 failed, 1 skipped (race off)'
}
break_file=go-lib/counts.sh
break_from='  + [$e[] | select(.Test != null and .Action == "skip") | "unit: \(.Package): \(.Test) was skipped"]'
break_to=''
