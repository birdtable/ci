# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# leg-script names only a runner some run of the call gives an os leg: os-pr, os-label, or macos-latest
# unless macos is never. A misspelled runner, or macos-latest beside macos: never with no os-label
# runner of that name, is refused: no leg would ever run its script, and nothing would say so.
check() {
  put scripts/rosetta.sh 'echo rosetta'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-lastest":"scripts/rosetta.sh"}'
  want_exit 1
  want_says 'go-lib: refused: leg-script names macos-lastest, which no os leg of this call runs on'
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-latest":"scripts/rosetta.sh"}' 'MACOS=never' 'OS_LABEL=["windows-latest"]'
  want_exit 1
  want_says 'leg-script names macos-latest, which no os leg of this call runs on'
  # A ci:os pull request still gives macos-latest a leg through os-label's default.
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-latest":"scripts/rosetta.sh"}' 'MACOS=never'
  want_exit 0
  # A runner os-pr lists.
  run go-lib/settings.sh 'LEG_SCRIPT={"windows-11-arm":"scripts/rosetta.sh"}' 'OS_PR=["ubuntu-latest","windows-11-arm"]'
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='grep -qxF -- "$r" <<<"$leg_runners" || refuse'
break_to='true || refuse'
