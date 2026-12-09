# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# package-line is seconds or an object of seconds; anything else is refused before any job runs.
check() {
  run go-lib/settings.sh PACKAGE_LINE=45s
  want_exit 1
  want_says 'go-lib: refused: package-line is not a number of seconds above 0, or a JSON object of such numbers'
  run go-lib/settings.sh 'PACKAGE_LINE={"default": 0}'
  want_exit 1
  want_says 'package-line is not a number of seconds'
  run go-lib/settings.sh 'PACKAGE_LINE={"default": 45, "macos-latest": 15}'
  want_exit 0
  run go-lib/settings.sh PACKAGE_LINE=45
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='def secs: type == "number" and . > 0;'
break_to='def secs: true;'
