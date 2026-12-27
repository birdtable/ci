# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# scan-only that is neither true nor false is red, in settings and in moved.sh.
check() {
  run go-lib/moved.sh EVENT=workflow_dispatch SCAN_ONLY=yes
  want_exit 1
  want_says 'go-lib: refused: scan-only is not true or false'
  run go-lib/settings.sh SCAN_ONLY=yes
  want_exit 1
  want_says 'go-lib: refused: scan-only is not one of true false'
}
break_file=go-lib/moved.sh
break_from='*) red "go-lib: refused: scan-only is not true or false" ;;'
break_to='*) ;;'
