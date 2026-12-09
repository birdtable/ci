# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The 10-minute budget is reported, never enforced: each job prints its time, one over 10 minutes adds
# "budget: <job> took <d> (budget 10m)" to the summary, and the step is green either way.
check() {
  run go-lib/budget.sh JOB=unit JOB_START=1000 NOW=1725
  want_exit 0
  want_says 'budget: unit took 12m5s'
  want_summary 'budget: unit took 12m5s (budget 10m)'
  run go-lib/budget.sh JOB=unit JOB_START=1000 NOW=1300
  want_exit 0
  want_says 'budget: unit took 5m0s'
  want_no_summary 'budget'
}
break_file=go-lib/budget.sh
break_from='if [ "$took" -gt 600 ]; then'
break_to='if false; then'
