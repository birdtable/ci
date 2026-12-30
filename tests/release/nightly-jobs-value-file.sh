# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a workflow that is not a workflow file name is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local why='workflow is not a workflow file'
  unusable "$why" '{"workflow": "../long-runs.yml", "jobs": ["a"]}'
  unusable "$why" '{"workflow": "long-runs.yml\n", "jobs": ["a"]}'
  unusable "$why" '{"workflow": "long-runs.yml?x=1", "jobs": ["a"]}'
  unusable "$why" '{"workflow": 7, "jobs": ["a"]}'
}
break_file=go-lib/release-nightly-jobs.sh
break_from='(test("\\A[A-Za-z0-9._-]+\\.ya?ml\\z") | not)'
break_to='false'
