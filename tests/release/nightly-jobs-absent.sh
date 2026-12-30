# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a run without the job is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  jobs_of 7 "$(a_job "$build")"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag has no job named \"nightly / extra-check smoke ubuntu-latest\""
}
break_file=go-lib/release-nightly-jobs.sh
break_from='then "has no job named \($name | @json)"'
break_to='then empty'
