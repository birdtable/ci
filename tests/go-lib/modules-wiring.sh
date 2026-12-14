# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib.yml, go-nightly.yml and go-release-proof.yml each take modules-from and read the module list
# from the one place that resolves it: inputs.modules is read once, by the settings step, and every other
# job reads that step's or job's output.
break_file=.github/workflows/go-nightly.yml
break_from='          MODULES_FROM: ${{ inputs.modules-from }}'
break_to='          MODULES_FROM: ""'
check() {
  local wf f n
  for wf in go-lib go-nightly go-release-proof; do
    f=$CI/.github/workflows/$wf.yml
    grep -q '^      modules-from:$' "$f" || fail "$wf.yml has no modules-from input"
    grep -q '^          MODULES_FROM: \${{ inputs\.modules-from }}$' "$f" || fail "$wf.yml does not pass modules-from to its settings"
    n=$(grep -c 'inputs\.modules }}' "$f")
    [ "$n" = 1 ] || fail "$wf.yml reads inputs.modules $n times, not once"
  done
}
