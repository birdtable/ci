# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A night's leg-script may name a runner of os-extra, since the night runs a leg on each: a pull
# request's call never reaches os-extra, so there it is still refused. An Intel macOS runner of os-extra
# is report-only, and refused as in go-lib.yml.
check() {
  put scripts/duckdb.sh 'echo duckdb'
  run go-lib/settings.sh 'LEG_SCRIPT={"ubuntu-24.04-arm":"scripts/duckdb.sh"}' NIGHTLY=true 'OS_EXTRA=["macos-latest","ubuntu-24.04-arm"]'
  want_exit 0
  # The same call outside a night: os-extra is not read, so no leg of the call runs on it.
  run go-lib/settings.sh 'LEG_SCRIPT={"ubuntu-24.04-arm":"scripts/duckdb.sh"}' 'OS_EXTRA=["macos-latest","ubuntu-24.04-arm"]'
  want_exit 1
  want_says 'leg-script names ubuntu-24.04-arm, which no os leg of this call runs on'
  # A runner of neither os-pr nor os-extra.
  run go-lib/settings.sh 'LEG_SCRIPT={"windows-11-arm":"scripts/duckdb.sh"}' NIGHTLY=true 'OS_EXTRA=["macos-latest"]'
  want_exit 1
  want_says 'leg-script names windows-11-arm, which no os leg of this call runs on'
  # macOS only through os-extra: macos: never and a label list without it leave os-extra its one leg.
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-26":"scripts/duckdb.sh"}' NIGHTLY=true MACOS=never 'OS_LABEL=["windows-latest"]' 'OS_EXTRA=["macos-26"]'
  want_exit 0
  run go-lib/settings.sh 'LEG_SCRIPT={"macos-15-intel":"scripts/duckdb.sh"}' NIGHTLY=true 'OS_EXTRA=["macos-15-intel"]'
  want_exit 1
  want_says 'leg-script names macos-15-intel, which has no os leg that gate reads'
}
break_file=go-lib/settings.sh
break_from='    if [ "${NIGHTLY:-false}" = true ]; then json_lines "${OS_EXTRA:-[]}"; fi'
break_to='    :'
