# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a full night at the tag's own commit is judged first, whatever its age: green
# though nine days old, with a newer red one on main; and red, with a newer green one on main.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  listing schedule "$(a_run 5 01 schedule)"
  full 5
  full 6 failure
  green 5
  want_summary "at the tag's commit"
  full 5 failure
  full 6
  red_for "run 5 (schedule) of long-runs.yml at $tag has the job"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='if [ "$from" = main ]; then'
break_to='if true; then'
