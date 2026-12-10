# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# allowed-skips names a package, a test, a system and a reason for each; anything else is refused before any job runs.
check() {
  run go-lib/settings.sh 'ALLOWED_SKIPS=[{"package": "example.com/p", "test": "TestX"}]'
  want_exit 1
  want_says 'go-lib: refused: allowed-skips is not a JSON list of {package, test, system, why} objects, system one of linux, darwin or windows'
  run go-lib/settings.sh 'ALLOWED_SKIPS=[{"package": "example.com/p", "test": "TestX", "system": "macOS", "why": "no cgroups"}]'
  want_exit 1
  want_says 'allowed-skips is not a JSON list'
  run go-lib/settings.sh 'ALLOWED_SKIPS=[{"package": "example.com/p", "test": "TestX", "system": "darwin", "why": "no cgroups"}]'
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='(.system | IN("linux", "darwin", "windows"))'
break_to='true'
