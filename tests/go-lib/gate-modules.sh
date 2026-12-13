# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# gate names the private modules' fetch when it fails: changes is then skipped, and the reason is
# modules'. A skipped modules (none named, or a draft) is no red.
plan='{"unit":true}'
check() {
  run go-lib/gate.sh 'RUN=' 'NEEDS={"modules":{"result":"failure"},"changes":{"result":"skipped"},"unit":{"result":"skipped"}}'
  want_exit 1
  want_out gate failure
  want_says 'gate: modules failed: the private modules could not be fetched'
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"modules":{"result":"skipped"},"changes":{"result":"success"},"unit":{"result":"success"}}'
  want_exit 0
  want_out gate success
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"modules":{"result":"success"},"changes":{"result":"success"},"unit":{"result":"success"}}'
  want_exit 0
  want_out gate success
}
break_file=go-lib/gate.sh
break_from='*) reds+=("gate: modules failed: the private modules could not be fetched") ;;'
break_to='*) ;;'
