# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a name given twice is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'jobs names a job twice' '{"workflow": "long-runs.yml", "jobs": ["a", "a"]}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='length != (unique | length)'
break_to='false'
