# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a name that is empty, or no string, is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'jobs holds a name that is empty or no string' '{"workflow": "long-runs.yml", "jobs": ["a", ""]}'
  unusable 'jobs holds a name that is empty or no string' '{"workflow": "long-runs.yml", "jobs": [1]}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='type == "string" and length > 0'
break_to='true'
