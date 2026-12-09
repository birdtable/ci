# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test job's timeout-minutes is ceil(test-timeout × deadline-scale) + 5, the scale on macOS alone:
# test-timeout 12m with scale 2 is 17 minutes on Linux and 29 on macOS.
check() {
  run go-lib/plan.sh TEST=true DOMAINS='["all"]' RACE_PARTS='[]' OS='["ubuntu-latest","macos-latest"]' \
    TEST_TIMEOUT=12m DEADLINE_SCALE=2
  want_exit 0
  want_jq unit '.[0].minutes == 17' 'the Linux job at 17 minutes (12m + 5)'
  want_jq legs '.[0].runner == "macos-latest" and .[0].minutes == 29' 'the macOS leg at 29 minutes (12m × 2 + 5)'
  want_jq legs '.[0].timeout == "1440s"' 'the macOS leg'"'"'s go test -timeout scaled to 24m'
  want_jq unit '.[0].timeout == "720s"' 'the Linux job'"'"'s go test -timeout unscaled'
}
break_file=go-lib/lib.sh
break_from='  if is_macos "$3"; then secs=$(scaled_secs "$1" "$2"); fi'
break_to='  :'
