# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# test.sh is red, and says why, when it runs no module: no module has a package to run, or jq does
# not read the module list, whose own message is shown.
check() {
  run go-lib/test.sh 'MODULES=[]' TIMEOUT=600s POLL=0.1
  want_exit 0
  want_out status 1
  want_says 'no module had a package to test'

  stub_cmd jq 'echo "jq: this jq does not run" >&2; exit 2'
  run go-lib/test.sh 'MODULES=["."]' TIMEOUT=600s POLL=0.1
  want_out status 1
  want_says 'jq: this jq does not run'
  want_says 'so no test ran'
}
break_file=go-lib/test.sh
break_from='  if [ "$ran" -eq 0 ]; then'
break_to='  if false; then'
