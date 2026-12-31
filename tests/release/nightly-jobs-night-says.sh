# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a refusal says which night was read, its commit, its age and what to do.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local about="The night read is run 6 at $other, created 2026-12-09T03:00:00Z, 31 hours ago. "
  good_night
  full 6 failure
  red_for "${about}Run its jobs that did not pass again"
  want_summary "$about"
  history "$other" diverged
  red_for "${about}Release a commit that has $other in its history"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='${about:+. $about}'
break_to=''
