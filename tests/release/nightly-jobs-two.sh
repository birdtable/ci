# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: of two jobs named, one red is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local both
  both="{\"workflow\": \"long-runs.yml\", \"jobs\": [\"$smoke\", \"$build\"]}"
  good
  green 7 "$both"
  jobs_of 7 "$(a_job "$smoke")" "$(a_job "$build" failure)"
  red_for 'extra-check build ubuntu-latest" ended failure' "$both"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ $want[] as $name'
break_to='[ $want[0] as $name'
