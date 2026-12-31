# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": an answer on the history that fails, or says neither yes nor no, is red.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local why="whether $other is in the history of $tag could not be read"
  good_night
  answer "repos/o/r/compare/$other...$tag?per_page=1&page=2" 502
  red_for "$why"
  answer "repos/o/r/compare/$other...$tag?per_page=1&page=2" ""
  red_for "$why"
  history "$other" ahead "$tag"
  red_for "$why"
  history "$other" sideways
  red_for "$why"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='else error("no status this script knows") end'
break_to='else "yes" end'
