# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# xcode-27 is macOS by a label that does not say so, so deadline-scale moves its deadline as it moves
# macos-latest's: test-timeout 12m with scale 2 is 29 minutes there, and 17 on Linux.
check() {
  run go-lib/plan.sh TEST=true DOMAINS='["all"]' RACE_PARTS='[]' OS='["ubuntu-latest","xcode-27"]' \
    TEST_TIMEOUT=12m DEADLINE_SCALE=2
  want_exit 0
  want_jq unit '.[0].minutes == 17' 'the Linux job at 17 minutes (12m + 5)'
  want_jq legs '.[0].runner == "xcode-27" and .[0].minutes == 29' 'the xcode-27 leg at 29 minutes (12m × 2 + 5)'
  want_jq legs '.[0].timeout == "1440s"' 'the xcode-27 leg'"'"'s go test -timeout scaled to 24m'
}
break_file=go-lib/lib.sh
break_from='^(macos|xcode)-'
break_to='^macos-'
