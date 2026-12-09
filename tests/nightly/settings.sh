# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly's own settings refuse a wrong value before any job runs: fuzztime that is neither off
# nor a duration, or is zero; only-if-moved that is not true or false; os-extra that is not a JSON
# list. The defaults pass.
check() {
  run go-lib/settings.sh FUZZTIME=1min
  want_exit 1
  want_says 'go-lib: refused: fuzztime is not off or a Go duration of h, m and s, such as 1m'
  run go-lib/settings.sh FUZZTIME=0s
  want_exit 1
  want_says 'go-lib: refused: fuzztime is not off'
  run go-lib/settings.sh ONLY_IF_MOVED=yes
  want_exit 1
  want_says 'go-lib: refused: only-if-moved is not one of true false'
  run go-lib/settings.sh 'OS_EXTRA=macos-latest'
  want_exit 1
  want_says 'go-lib: refused: os-extra is not a JSON list of strings'
  run go-lib/settings.sh FUZZTIME=off ONLY_IF_MOVED=false 'OS_EXTRA=["macos-latest"]'
  want_exit 0
  run go-lib/settings.sh FUZZTIME=1m30s
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='    refuse "fuzztime is not off'
break_to='    true "fuzztime is not off'
