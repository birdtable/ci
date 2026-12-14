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
    want=1
    [ "$wf" = go-release-proof ] && want=2 # its plan step (the both-set refusal) and the step that resolves
    n=$(grep -c 'inputs\.modules }}' "$f")
    [ "$n" = "$want" ] || fail "$wf.yml reads inputs.modules $n times, not $want"
  done
  # go-release-proof reads modules-from in the tag's checkout, so the resolving step is after validate-sha's
  f=$CI/.github/workflows/go-release-proof.yml
  v=$(grep -n "actions/validate-sha #" "$f" | head -n 1 | cut -d: -f1)
  r=$(grep -n "go-lib/resolve-modules.sh" "$f" | head -n 1 | cut -d: -f1)
  { [ -n "$v" ] && [ -n "$r" ] && [ "$r" -gt "$v" ]; } || fail "go-release-proof.yml resolves modules before the tag's checkout (validate-sha line ${v:-none}, resolve-modules line ${r:-none})"
  grep -q "modules: \${{ steps.modules.outputs.modules }}" "$f" || fail "go-release-proof.yml's proof job does not output the resolved modules"
}
