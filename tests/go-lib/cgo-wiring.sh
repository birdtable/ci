# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib.yml declares the cgo input (a boolean, false by default) and every setup-go-lib step passes it
# on, so cgo: true reaches each job that builds or tests: the steps and the cgo lines are as many.
break_file=.github/workflows/go-lib.yml
break_from='      cgo:
        type: boolean'
break_to='      cgo:
        type: string'
check() {
  local f=$CI/.github/workflows/go-lib.yml steps lines
  steps=$(grep -c 'uses: .*actions/setup-go-lib' "$f")
  lines=$(grep -c '^          cgo: \${{ inputs\.cgo }}$' "$f")
  [ "$steps" -gt 0 ] || fail "go-lib.yml has no setup-go-lib step"
  [ "$steps" = "$lines" ] || fail "go-lib.yml has $steps setup-go-lib steps and $lines cgo: inputs.cgo lines"
  perl -0777 -ne 'exit !/\n      cgo:\n        type: boolean\n        default: false\n/' "$f" || fail "the cgo input is not a boolean that is false by default"
}
