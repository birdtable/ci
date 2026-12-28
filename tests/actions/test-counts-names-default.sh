# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The names input is false unless a workflow sets it, and the step hands it to run.sh.
check() {
  local block
  block=$(sed -n '/^  names:$/,/^$/p' "$CI/actions/test-counts/action.yml")
  grep -qxF "    default: 'false'" <<<"$block" || fail "action.yml: the default of names is not 'false'"
  grep -qxF '        NAMES: ${{ inputs.names }}' "$CI/actions/test-counts/action.yml" || fail "action.yml: the step has no NAMES from the input"
}
break_file=actions/test-counts/action.yml
break_from="default: 'false'"
break_to="default: 'true'"
