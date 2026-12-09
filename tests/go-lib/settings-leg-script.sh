# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# leg-script maps a runner with a gating os leg to a script inside the caller's checkout that exists: a
# value that is not such an object, the Linux runner (no leg), an Intel macOS runner (report-only), a
# path out of the repository or a missing file is refused before any job runs.
check() {
  put scripts/rosetta.sh 'echo rosetta'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-latest":"scripts/rosetta.sh"}'
  want_exit 0
  run go-lib/settings.sh 'LEG_SCRIPT=["scripts/rosetta.sh"]'
  want_exit 1
  want_says 'go-lib: refused: leg-script is not a JSON object of runner to script'
  run go-lib/settings.sh 'LEG_SCRIPT={"ubuntu-latest":"scripts/rosetta.sh"}'
  want_exit 1
  want_says 'leg-script names ubuntu-latest, which has no os leg that gate reads'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-13":"scripts/rosetta.sh"}'
  want_exit 1
  want_says 'leg-script names macos-13, which has no os leg that gate reads'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-latest":"../x.sh"}'
  want_exit 1
  want_says 'leg-script script ../x.sh is not a path inside the repository'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-latest":"scripts/missing.sh"}'
  want_exit 1
  want_says 'leg-script script scripts/missing.sh does not exist'
}
break_file=go-lib/settings.sh
break_from='    [ -f "$script" ] || refuse'
break_to='    true || refuse'
