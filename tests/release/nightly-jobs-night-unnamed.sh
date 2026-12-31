# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a run that names no commit, or no time it was created at, is red.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  good_night
  on_main schedule "$(a_run 6 09 schedule completed 1 main)"
  red_for "run 6 (schedule) of long-runs.yml names no commit"
  on_main schedule "$(a_run 6 xx schedule completed 1 "$other")"
  red_for "run 6 (schedule) of long-runs.yml at $other was created at a time that cannot be read"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[[ $commit =~ ^[0-9a-f]{40}$ ]] ||'
break_to='true ||'
