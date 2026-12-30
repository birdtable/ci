# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A prepare step's GITHUB_ENV line cannot switch the holding off: the values are on the steps and in the
# action's inputs, which GITHUB_ENV does not reach, and nothing of go-lib writes such a name there.
check() {
  local step name
  step=$(awk '/^    - name: / { on = 1 } on' "$CI/actions/test-counts/action.yml")
  for name in 'HUNT: ${{ inputs.hunt }}' 'HUNT_TASK: ${{ inputs.task-events }}' \
    'HUNT_VISIBILITY: ${{ github.event.repository.visibility }}'; do
    grep -qxF "        $name" <<<"$step" || fail "test-counts' step does not set $name"
  done
  ! grep -rE 'HUNT[A-Z_]*=.*GITHUB_ENV' "$CI/go-lib" "$CI/actions" "$CI/.github/workflows" ||
    fail "a script writes a hunt's value to GITHUB_ENV"
}
break_file=go-lib/test.sh
break_from='# Shown only when no fuzz target'
break_to='echo "HUNT_VISIBILITY=private" >>"$GITHUB_ENV"
# Shown only when no fuzz target'
