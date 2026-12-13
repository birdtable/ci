# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib.yml and go-nightly.yml each declare the cgo input (a boolean, false by default) and every
# setup-go-lib step passes it on, so cgo: true reaches each job that builds or tests: the steps and the
# cgo lines are as many (setup-go-lib/save steps aside).
break_file=.github/workflows/go-nightly.yml
break_from='      cgo:
        type: boolean'
break_to='      cgo:
        type: string'
check() {
  local wf f steps lines
  for wf in go-lib go-nightly; do
    f=$CI/.github/workflows/$wf.yml
    steps=$(grep -c 'uses: .*actions/setup-go-lib #' "$f")
    lines=$(grep -c '^          cgo: \${{ inputs\.cgo }}$' "$f")
    [ "$steps" -gt 0 ] || fail "$wf.yml has no setup-go-lib step"
    [ "$steps" = "$lines" ] || fail "$wf.yml has $steps setup-go-lib steps and $lines cgo: inputs.cgo lines"
    perl -0777 -ne 'exit !/\n      cgo:\n        type: boolean\n        default: false\n/' "$f" || fail "$wf.yml: the cgo input is not a boolean that is false by default"
  done
}
