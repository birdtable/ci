# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The jobs an extra-checks list expands to stay within GitHub's 256 jobs to a matrix.
check() {
  local e
  e=$(jq -nc '[range(0; 26) | {task: "t\(.)", repeat: 10}]')
  run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' "EXTRA_CHECKS=$e"
  want_exit 1
  want_says "go-lib: refused: extra-checks makes more than 256 jobs, which is more than GitHub's matrix holds"
  e=$(jq -nc '[range(0; 25) | {task: "t\(.)", repeat: 10}]')
  run go-lib/settings.sh NIGHTLY=true 'MODULES=["."]' "EXTRA_CHECKS=$e"
  want_exit 0
}
break_file=go-lib/lib.sh
break_from='length <= 256'
break_to='length <= 2560'
