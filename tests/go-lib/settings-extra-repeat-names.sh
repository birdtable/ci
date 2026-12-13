# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A task on a system is one job or a repeated one, not both, and a repeat that names a job twice is refused.
check() {
  run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' 'EXTRA_CHECKS=["a",{"task":"a","repeat":2}]'
  want_exit 1
  want_says 'go-lib: refused: extra-checks names a task twice on one system'
  run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' 'EXTRA_CHECKS=[{"task":"a","repeat":2},{"task":"a","repeat":3}]'
  want_exit 1
  want_says 'go-lib: refused: extra-checks names a task twice on one system'
  run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' 'EXTRA_CHECKS=[{"task":"a","repeat":2},{"task":"b","repeat":3}]'
  want_exit 0
}
break_file=go-lib/lib.sh
break_from='(map(.rep > 0) | unique | length) == 1'
break_to='true'
