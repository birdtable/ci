# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a named job outside the call to go-nightly, a dry run's start, that was skipped
# in the night is red.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local v
  v="{\"workflow\": \"long-runs.yml\", \"night\": \"newest\", \"jobs\": [\"$smoke\", \"release-dry-run / start\"]}"
  good_night
  jobs_of 6 "$(a_job "nightly / unit all")" "$(a_job "$smoke")" "$(a_job "$gate")" "$(a_job "release-dry-run / start" skipped)"
  red_for "has the job \"release-dry-run / start\" ended skipped" "$v"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='$found[0].conclusion != "success"'
break_to='$found[0].conclusion == "failure"'
