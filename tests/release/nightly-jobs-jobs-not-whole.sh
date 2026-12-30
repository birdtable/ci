# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a list of jobs that is not whole is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  page 7 1 "{\"total_count\":2,\"jobs\":[$(a_job "$smoke" | jq -c '. + {id: 1}')]}"
  red_for 'the jobs of run 7 of long-runs.yml cannot be judged'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='*) refuse "the jobs of run'
break_to='*) : "the jobs of run'
