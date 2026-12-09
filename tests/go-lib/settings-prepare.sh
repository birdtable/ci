# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# prepare and cleanup name a script inside the caller's checkout that exists: an absolute path, one
# that climbs out with .., or a missing file is refused before any job runs.
check() {
  put scripts/prepare.sh 'echo prepared'
  run go-lib/settings.sh PREPARE=scripts/prepare.sh
  want_exit 0
  run go-lib/settings.sh PREPARE=scripts/missing.sh
  want_exit 1
  want_says 'go-lib: refused: prepare script scripts/missing.sh does not exist'
  run go-lib/settings.sh CLEANUP=/etc/passwd
  want_exit 1
  want_says 'cleanup script /etc/passwd is not a path inside the repository'
  run go-lib/settings.sh CLEANUP=../x.sh
  want_exit 1
}
break_file=go-lib/settings.sh
break_from='  [ -f "$p" ] || refuse'
break_to='  true || refuse'
