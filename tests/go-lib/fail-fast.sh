# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The fail-fast input stops a matrix at its first red leg at any max-jobs; unset, max-jobs 1 alone does. Every
# matrix of go-lib.yml (eight) and content.yml (two) that ties fail-fast to max-jobs says it through the input.
check() {
  local f n want='fail-fast: ${{ inputs.fail-fast || inputs.max-jobs == 1 }}'
  for f in go-lib:8 content:2; do
    n=$(grep -cF "      $want" "$CI/.github/workflows/${f%:*}.yml" || true)
    [ "$n" = "${f#*:}" ] || fail "${f%:*}.yml: $n matrices take the fail-fast input, not ${f#*:}"
    ! grep -F 'fail-fast: ${{ inputs.max-jobs == 1 }}' "$CI/.github/workflows/${f%:*}.yml" ||
      fail "${f%:*}.yml: a matrix ties fail-fast to max-jobs alone"
  done
  grep -qE '^      fail-fast:$' "$CI/.github/workflows/go-lib.yml" || fail "go-lib.yml has no fail-fast input"
}
break_file=.github/workflows/go-lib.yml
break_from='      fail-fast:
        type: boolean
        default: false
'
break_to=''
