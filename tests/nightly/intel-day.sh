# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A scheduled night takes the Intel legs on one day of the week, intel-day: on any other the Intel runner is out of
# the output os, and the summary says which day they run. With no Intel runner it says nothing of them.
check() {
  local in=('OS_PR=["ubuntu-latest","windows-latest"]' 'OS_EXTRA=["macos-latest","macos-26-intel"]' EVENT=schedule)
  local all='["ubuntu-latest","windows-latest","macos-latest","macos-26-intel"]'
  local rest='["ubuntu-latest","windows-latest","macos-latest"]'
  run go-lib/runners.sh "${in[@]}" TODAY=sunday
  want_exit 0
  want_out intel true
  want_out os "$all"
  want_no_summary 'Intel legs'

  run go-lib/runners.sh "${in[@]}" TODAY=monday
  want_exit 0
  want_out intel false
  want_out os "$rest"
  want_summary "os: the Intel legs of macos-26-intel are left out of this run: they run on sunday's schedule (UTC, intel-day), or with intel-now"

  run go-lib/runners.sh "${in[@]}" INTEL_DAY=monday TODAY=monday
  want_exit 0
  want_out intel true
  run go-lib/runners.sh "${in[@]}" INTEL_DAY=every TODAY=thursday
  want_exit 0
  want_out intel true

  # race: all races the Intel runner too, and that is not a report: the runner stays.
  run go-lib/runners.sh "${in[@]}" TODAY=monday RACE=all
  want_exit 0
  want_out intel false
  want_out os "$all"
  want_summary 'os: the Intel legs of macos-26-intel are left out of this run'
  run go-lib/plan.sh NIGHTLY=true MOVED=true TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    "OS=$all" RACE=all FUZZTIME=off INTEL=false
  want_exit 0
  want_jq report '. == []' 'no report legs'
  want_jq race '[.[].runner] | index("macos-26-intel") != null' 'its race rows stay'

  run go-lib/runners.sh 'OS_PR=["ubuntu-latest"]' 'OS_EXTRA=["macos-latest"]' EVENT=schedule TODAY=monday
  want_exit 0
  want_no_summary 'Intel'

  run go-lib/runners.sh "${in[@]}" INTEL_DAY=Sunday TODAY=sunday
  want_exit 1
  want_says "go-nightly: intel-day is 'Sunday', which is not a day from sunday to saturday, in lower case, or every"

  local wf=$CI/.github/workflows/go-nightly.yml line
  for line in '          INTEL_DAY: ${{ inputs.intel-day }}' '          INTEL_NOW: ${{ inputs.intel-now }}' \
    '          INTEL: ${{ steps.runners.outputs.intel }}' \
    "          EVENT: \${{ inputs.target-repository != '' && 'workflow_dispatch' || github.event_name }}"; do
    grep -qxF -- "$line" "$wf" || fail "go-nightly.yml lacks '$line'"
  done
}
break_file=go-lib/runners.sh
break_from='{ [ "$day" = "$today" ] || { [ "$day" = every ] && [ "${MOVED:-true}" = true ]; }; }'
break_to='true'
