# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a page of the jobs that fails is red, though page 1 held the job, passed.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  page 7 1 "{\"total_count\":31,\"jobs\":[$(a_job "$smoke" | jq -c '. + {id: 1}')]}"
  page 7 2 502
  red_for 'reading the jobs of run 7 of long-runs.yml, page 2'
  want_says 'extra-check smoke'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='1) refuse'
break_to='1) :'
