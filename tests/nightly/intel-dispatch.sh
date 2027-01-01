# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Only a schedule reads the day: a dispatch, a canary's call and any other event take no Intel leg unless
# intel-now asks, which takes them whatever the event and the day.
check() {
  local in=('OS_PR=["ubuntu-latest"]' 'OS_EXTRA=["macos-26-intel"]' TODAY=sunday)
  local event
  for event in workflow_dispatch push; do
    run go-lib/runners.sh "${in[@]}" "EVENT=$event" INTEL_DAY=every
    want_exit 0
    want_out intel false
    want_out os '["ubuntu-latest"]'
    run go-lib/runners.sh "${in[@]}" "EVENT=$event" INTEL_NOW=true INTEL_DAY=monday
    want_exit 0
    want_out intel true
    want_out os '["ubuntu-latest","macos-26-intel"]'
  done
}
break_file=go-lib/runners.sh
break_from='elif [ "${EVENT:-}" = schedule ] && '
break_to='elif '
