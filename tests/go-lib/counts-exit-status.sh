# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# go test (or the task) exited non-zero with every package green: still red, since the exit status is
# the runner's word too. And a file with no events at all is red: nothing ran.
check() {
  put ev.json '{"Action":"pass","Package":"ex.com/a","Test":"TestA"}' '{"Action":"pass","Package":"ex.com/a"}'
  put none.json
  run go-lib/counts.sh CI_TEST_JSON=ev.json STATUS=2
  want_exit 1
  want_says 'unit: go test exited 2 with every package green'
  run go-lib/counts.sh CI_TEST_JSON=none.json STATUS=0
  want_exit 1
  want_says 'unit: no test ran: CI_TEST_JSON holds no go test -json events'
}
break_file=go-lib/counts.sh
break_from='  elif [ "${STATUS:-0}" != 0 ]; then'
break_to='  elif false; then'
