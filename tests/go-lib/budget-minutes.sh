# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Every job's time goes to the summary as "minutes: <job> <d>", under budget or over it, and never as a
# budget line, which the weekly sweep lists.
check() {
  run go-lib/budget.sh JOB='unit ubuntu-latest' JOB_START=1000 NOW=1300
  want_exit 0
  want_summary 'minutes: unit ubuntu-latest 5m0s'
  want_no_summary 'budget'
  run go-lib/budget.sh JOB=race JOB_START=1000 NOW=1725
  want_exit 0
  want_summary 'minutes: race 12m5s'
}
break_file=go-lib/budget.sh
break_from='summary "minutes: ${JOB:-job} $d"'
break_to=':'
