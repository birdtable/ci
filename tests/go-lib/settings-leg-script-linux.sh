# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# With the runner input set, ubuntu-latest in os is that Linux runner, which runs no os leg: leg-script
# refuses it and the runner's own label alike, so no script waits on a leg that never runs.
check() {
  put scripts/rosetta.sh 'echo rosetta'
  run go-lib/settings.sh RUNNER=linux-8core-arm64 'LEG_SCRIPT={"ubuntu-latest":"scripts/rosetta.sh"}'
  want_exit 1
  want_says 'leg-script names ubuntu-latest, which has no os leg that gate reads'
  run go-lib/settings.sh RUNNER=linux-8core-arm64 'LEG_SCRIPT={"linux-8core-arm64":"scripts/rosetta.sh"}'
  want_exit 1
  want_says 'leg-script names linux-8core-arm64, which has no os leg that gate reads'
  run go-lib/settings.sh RUNNER=linux-8core-arm64 'LEG_SCRIPT={"macos-latest":"scripts/rosetta.sh"}'
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='|| [ "$r" = ubuntu-latest ] || is_intel_macos'
break_to='|| is_intel_macos'
