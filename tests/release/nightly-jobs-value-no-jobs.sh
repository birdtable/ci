# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: jobs that is empty, or no list, is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'jobs is not a list of job names, or is empty' '{"workflow": "long-runs.yml", "jobs": []}'
  unusable 'jobs is not a list of job names, or is empty' '{"workflow": "long-runs.yml", "jobs": "a"}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='or length == 0)'
break_to='or false)'
