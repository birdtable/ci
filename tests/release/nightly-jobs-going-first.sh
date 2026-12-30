# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh passes over a run in its first attempt that has not completed.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  listing workflow_dispatch "$(a_run 7 09 workflow_dispatch in_progress)"
  green 6
}
break_file=go-lib/release-nightly-jobs.sh
break_from='.run_attempt > 1'
break_to='.run_attempt >= 1'
