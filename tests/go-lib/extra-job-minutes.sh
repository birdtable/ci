# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# An extra-check's timeout is its check's own: the job's limit is longer, for the set-up before the check and
# the cleanup after it, at the least and at the most a setting takes.
job_of() { # $1 the entry's timeout, $2 the job's minutes
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' 'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' \
    'BUILD_TARGETS=["linux/amd64"]' API=true 'MODULES=["."]' "EXTRA_CHECKS=[{\"task\":\"a\",\"timeout\":$1}]"
  want_exit 0
  want_jq extra "map([.minutes, .\"job-minutes\"]) == [[$1, $2]]" "a check of $1 minutes in a job of $2"
}
check() {
  job_of 1 11
  job_of 10 20
  job_of 60 70
}
break_file=go-lib/lib.sh
break_from='then . + 10 else . end'
break_to='then . else . end'
