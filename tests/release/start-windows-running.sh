# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start-windows.sh: a program that has not ended after START_SECONDS, 30 when unset, did not start. The
# number reaches PowerShell, and one that is no number of seconds is refused.
# shellcheck source=tests/release/start-windows-common.sh
. "$suite_dir/start-windows-common.sh"
check() {
  local secs
  pe engine/engine.exe "$program"
  system 'echo "$*" >given; echo running'
  start_windows
  want_exit 1
  want_says 'engine.exe does not start: run with --version, it was still running after 30s'
  grep -q -- '-Seconds 30$' "$work/given" || fail "PowerShell was given: $(cat "$work/given")"
  start_windows START_SECONDS=5
  want_exit 1
  want_says 'it was still running after 5s'
  grep -q -- '-Seconds 5$' "$work/given" || fail "PowerShell was given: $(cat "$work/given")"
  for secs in 0 -1 1.5 10000 '5; echo'; do
    start_windows "START_SECONDS=$secs"
    want_exit 1
    want_says "START_SECONDS '$secs' is not a number of seconds from 1 to 9999"
  done
}
break_file=go-lib/release-start-windows.sh
break_from='elif [ "$said" = running ]; then'
break_to='elif [ "$said" = running ]; then code=0; elif [ "$said" = runs ]; then'
