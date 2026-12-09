# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A package whose tests ran and none passed (all skipped, or none at all) is red: a green package with
# no passing test proves nothing. On a hunt, which runs one test, it is not.
check() {
  put ev.json '{"Action":"pass","Package":"ex.com/a","Test":"TestA"}' '{"Action":"pass","Package":"ex.com/a"}' '{"Action":"pass","Package":"ex.com/b"}'
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=0
  want_exit 1
  want_says 'unit: ex.com/b: no test passed'
  want_not_says 'unit: ex.com/a:'
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=0 RUN=TestA
  want_exit 0
}
break_file=go-lib/counts.sh
break_from='        elif $hunt == "" and ($tests | any(.Action == "pass") | not) then'
break_to='        elif false then'
