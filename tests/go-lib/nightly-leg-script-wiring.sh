# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# go-nightly.yml takes leg-script, hands it to the settings step and to plan (plan.sh puts the script on
# the first leg of its runner), and runs it in both os-leg jobs, the macOS chain's too, after the suite:
# a script no step runs, or one plan never sees, is a night that passes without it.
check() {
  local wf=$CI/.github/workflows/go-nightly.yml n
  n=$(grep -c '^      leg-script:$' "$wf") || true
  [ "$n" = 1 ] || fail "go-nightly.yml takes leg-script $n times, want 1"
  n=$(grep -c '^          LEG_SCRIPT: ${{ inputs.leg-script }}$' "$wf") || true
  [ "$n" = 2 ] || fail "go-nightly.yml hands leg-script to $n steps, want 2 (settings and plan)"
  n=$(grep -c '^      - name: leg script$' "$wf") || true
  [ "$n" = 2 ] || fail "go-nightly.yml runs the leg script in $n jobs, want 2 (os-leg and os-leg-macos)"
  n=$(grep -c '^        run: bash "$LEG_SCRIPT"$' "$wf") || true
  [ "$n" = 2 ] || fail "go-nightly.yml has $n leg script commands, want 2"
}
break_file=.github/workflows/go-nightly.yml
break_from=$'          LEG_SCRIPT: ${{ inputs.leg-script }}\n          TASK: ${{ inputs.task }}'
break_to=$'          TASK: ${{ inputs.task }}'
