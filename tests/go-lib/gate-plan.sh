# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# gate is red on a job among its needs that changes' plan does not name: that job's if: reads null,
# so it skips, and nothing else would judge it.
plan='{"unit":true,"workflow-lint":true}'
check() {
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"unit":{"result":"success"},"workflow-lint":{"result":"success"},"docs":{"result":"skipped"}}'
  want_exit 1
  want_out gate failure
  want_says "gate: docs is among gate's needs, and changes' plan does not name it"
  run go-lib/gate.sh "RUN=$plan" 'NEEDS={"changes":{"result":"success"},"unit":{"result":"success"},"workflow-lint":{"result":"success"}}'
  want_exit 0
  want_out gate success
}
break_file=go-lib/gate.sh
break_from='  [ -n "$job" ] && reds+=("gate: $job is among gate'"'"'s needs, and changes'"'"' plan does not name it")'
break_to='  :'
