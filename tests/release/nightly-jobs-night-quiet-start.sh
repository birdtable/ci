# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a quiet night in which a named job outside the call to go-nightly, a dry run's
# start, was green or skipped is passed over; so is one with a red job that is not named.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local start='release-dry-run / start' v end
  v="{\"workflow\": \"long-runs.yml\", \"night\": \"newest\", \"jobs\": [\"$smoke\", \"$start\"]}"
  good_night
  on_main schedule "$(a_run 8 10 schedule completed 1 "$other")" "$(a_run 6 09 schedule completed 1 "$other")"
  jobs_of 6 "$(a_job 'nightly / unit all')" "$(a_job "$smoke")" "$(a_job "$gate")" "$(a_job "$start")"
  for end in success skipped; do
    jobs_of 8 "$(a_job "$raw" skipped)" "$(a_job "$gate")" "$(a_job "$start" "$end")" "$(a_job report failure)"
    green 6 "$v"
    want_says "passed over run 8 (schedule)"
  done
}
break_file=go-lib/release-nightly-jobs.sh
break_from='(.name | IN($want[])) and'
break_to='true and'
