# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a key beside workflow and jobs is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  unusable 'its keys are not workflow and jobs alone' '{"workflow": "long-runs.yml", "jobs": ["a"], "job": "b"}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='if keys != ["jobs", "workflow"]'
break_to='if (["jobs", "workflow"] - keys) != []'
