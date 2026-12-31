# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a green night on main at an older commit passes, up to two days old to the
# second.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  green 6
  want_summary "at $other, 31 hours ago, in the tag's history"
  on_main schedule "$(a_run 6 08 schedule completed 1 "$other" | sed "s/T03:00:00Z/T10:53:20Z/")"
  green 6
}
break_file=go-lib/release-nightly-jobs.sh
break_from="list_runs ''"
break_to='list_runs "$SHA"'
