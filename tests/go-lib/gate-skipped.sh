# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# gate is red when a job the plan ordered was skipped (and says which changes output ordered it), was
# cancelled, or failed; a job not ordered may be skipped.
plan='{"unit":true,"os-leg":false,"workflow-lint":true}'
check() {
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"unit":{"result":"skipped"},"os-leg":{"result":"skipped"},"workflow-lint":{"result":"success"}}'
  want_exit 1
  want_out gate failure
  want_says 'gate: unit was skipped, but changes said test=true'
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"unit":{"result":"success"},"os-leg":{"result":"skipped"},"workflow-lint":{"result":"cancelled"}}'
  want_exit 1
  want_says 'gate: workflow-lint was cancelled'
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"unit":{"result":"success"},"os-leg":{"result":"skipped"},"workflow-lint":{"result":"success"}}'
  want_exit 0
  want_out gate success
}
break_file=go-lib/gate.sh
break_from='    skipped) reds+=("gate: $job was skipped, but changes said $(why "$job")") ;;'
break_to='    skipped) ;;'
