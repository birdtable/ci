# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# CI_PRIVATE_MODULES is empty at the default private-modules of '[]': the expression's middle
# operand must be the input, never '', since `a && '' || b` is always b. go-lib.yml as it is says so.
check() {
  local line
  line=$(grep -F 'CI_PRIVATE_MODULES: ' "$CI/.github/workflows/go-lib.yml") || fail "go-lib.yml has no CI_PRIVATE_MODULES"
  [[ $line == *"inputs.private-modules != '[]' && inputs.private-modules || ''"* ]] ||
    fail "CI_PRIVATE_MODULES is not empty at the default: $line"
}
break_file=.github/workflows/go-lib.yml
break_from="inputs.private-modules != '[]' && inputs.private-modules || ''"
break_to="inputs.private-modules == '[]' && '' || inputs.private-modules"
