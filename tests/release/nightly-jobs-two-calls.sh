# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a run of two jobs that call go-nightly, one with no unit job ended, is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
skipped='other / unit ${{ matrix.domain }}'
check() {
  good
  jobs_of 7 "$(a_job 'nightly / unit all')" "$(a_job "$skipped" skipped)" "$(a_job "$smoke")"
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $tag ran no unit job to its end (\"other\")"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='group_by(.call)'
break_to='group_by(0)'
