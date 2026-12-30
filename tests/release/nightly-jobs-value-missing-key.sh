# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a key that is missing is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'its keys are not workflow and jobs alone' '{"jobs": ["a"]}'
  unusable 'its keys are not workflow and jobs alone' '{"workflow": "long-runs.yml"}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='if keys != ["jobs", "workflow"]'
break_to='if (keys - ["jobs", "workflow"]) != []'
