# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a full night that was cancelled is red, with a green one before it, though the
# job named had passed.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main workflow_dispatch "$(ended "$(a_run 7 10 workflow_dispatch completed 1 "$other")" cancelled)"
  full 7
  red_for "run 7 (workflow_dispatch) of long-runs.yml at $other was cancelled"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ "$ended" != cancelled ] ||'
break_to='true ||'
