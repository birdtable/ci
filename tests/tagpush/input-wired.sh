# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# tag-push.yml passes input-artifact and input-sha256 to the step that refuses them, and the checked file to
# the caller's tasks. A step that does not get them takes them as empty, and nothing would be refused.
step_of() { # $1 a text of the step: the lines of the workflow's step that holds it
  awk -v s="$1" '/^      - / { if (index(step, s)) printf "%s", step; step = "" } { step = step $0 "\n" } END { if (index(step, s)) printf "%s", step }' "$CI/.github/workflows/tag-push.yml"
}
check() {
  local v
  for v in 'INPUT_ARTIFACT: ${{ inputs.input-artifact }}' 'INPUT_SHA256: ${{ inputs.input-sha256 }}'; do
    grep -qF "$v" <<<"$(step_of /tag-push-inputs.sh)" || fail "the step that refuses the inputs is not passed $v"
  done
  grep -qF 'CI_INPUT_FILE: ${{ steps.input.outputs.file }}' <<<"$(step_of "name: the caller's tasks")" || fail "the caller's tasks are not given the fetched file"
}
break_file=.github/workflows/tag-push.yml
break_from='INPUT_SHA256: ${{ inputs.input-sha256 }}'
break_to='INPUT_SHA256: ""'
