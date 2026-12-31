# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# intel-day: every takes no Intel leg on an unmoved main, since its day comes again the next night. A named day,
# which comes once a week, and intel-now take them.
check() {
  local in=('OS_PR=["ubuntu-latest"]' 'OS_EXTRA=["macos-26-intel"]' EVENT=schedule TODAY=sunday MOVED=false)
  run go-lib/runners.sh "${in[@]}" INTEL_DAY=every
  want_exit 0
  want_out intel false
  want_out os '["ubuntu-latest"]'
  want_summary 'they run on each schedule of a moved main (UTC, intel-day), or with intel-now'

  run go-lib/runners.sh "${in[@]}" INTEL_DAY=sunday
  want_exit 0
  want_out intel true
  run go-lib/runners.sh "${in[@]}" INTEL_DAY=every INTEL_NOW=true
  want_exit 0
  want_out intel true

  [[ $(<"$CI/.github/workflows/go-nightly.yml") == *'          MOVED: ${{ steps.moved.outputs.moved }}
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/runners.sh"'* ]] ||
    fail 'go-nightly.yml: runners.sh is not given moved'
}
break_file=go-lib/runners.sh
break_from='{ [ "$day" = every ] && [ "${MOVED:-true}" = true ]; }'
break_to='[ "$day" = every ]'
