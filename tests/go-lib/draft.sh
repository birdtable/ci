# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A draft runs public-text alone (draft: public-text, the default): the call skips changes, and gate is
# green on that. A changes job skipped on a pull request that is no draft is red.
check() {
  run go-lib/gate.sh DRAFT_SKIP=true 'NEEDS={"changes":{"result":"skipped"},"unit":{"result":"skipped"}}'
  want_exit 0
  want_out gate success
  want_says 'gate: a draft runs public-text alone'
  run go-lib/gate.sh DRAFT_SKIP=false 'NEEDS={"changes":{"result":"skipped"},"unit":{"result":"skipped"}}'
  want_exit 1
  want_says 'gate: changes was skipped, and the pull request is not a draft'
}
break_file=go-lib/gate.sh
break_from='[ "${DRAFT_SKIP:-false}" = true ]; then'
break_to='true; then'
