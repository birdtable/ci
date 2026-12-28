# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# tag-push.yml passes its input records-tag to both steps that read it. A step that does not get it
# takes it as empty, and the input would quietly do nothing.
step_of() { # $1 a script: the lines of the workflow's step that runs it
  awk -v s="/$1" '/^      - / { step = "" } { step = step $0 "\n" } index($0, s) { printf "%s", step }' "$CI/.github/workflows/tag-push.yml"
}
check() {
  local script
  for script in tag-push-inputs.sh tag-push-made.sh; do
    grep -qF 'RECORDS_TAG: ${{ inputs.records-tag }}' <<<"$(step_of "$script")" || fail "the step that runs $script is not passed records-tag"
  done
}
break_file=.github/workflows/tag-push.yml
break_from='RECORDS_TAG: ${{ inputs.records-tag }}
          STATE:'
break_to='STATE:'
