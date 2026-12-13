# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# At the tag's commit, a prepare or cleanup script the tree does not hold is refused before the check runs.
check() {
  put scripts/prepare.sh 'echo prepared'
  run go-lib/release-scripts.sh PREPARE=scripts/prepare.sh
  want_exit 0
  run go-lib/release-scripts.sh
  want_exit 0
  run go-lib/release-scripts.sh PREPARE=scripts/missing.sh
  want_exit 1
  want_says 'go-release-proof: refused: prepare script scripts/missing.sh does not exist'
  run go-lib/release-scripts.sh CLEANUP=scripts/gone.sh
  want_exit 1
  want_says 'cleanup script scripts/gone.sh does not exist'
}
break_file=go-lib/release-scripts.sh
break_from='  [ -f "$p" ] || red'
break_to='  true || red'
