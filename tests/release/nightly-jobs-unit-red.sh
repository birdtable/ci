# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a full run whose unit jobs ended, one of them red, passes when the job named
# is green: the names decide, not the units.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  jobs_of 7 "$(a_job 'nightly / unit core' failure)" "$(a_job 'nightly / unit rest')" "$(a_job "$smoke")"
  green 7
}
break_file=go-lib/release-nightly-jobs.sh
break_from='all(.[]; .conclusion != "success" and .conclusion != "failure")'
break_to='any(.[]; .conclusion != "success")'
