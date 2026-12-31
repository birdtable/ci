# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a quiet night in which a named job outside the call to go-nightly, a dry run's
# start, ended neither success nor skipped is red, with a full green night before it.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local start='release-dry-run / start' v end
  v="{\"workflow\": \"long-runs.yml\", \"night\": \"newest\", \"jobs\": [\"$smoke\", \"$start\"]}"
  good_night
  on_main schedule "$(a_run 8 10 schedule completed 1 "$other")" "$(a_run 6 09 schedule completed 1 "$other")"
  jobs_of 6 "$(a_job 'nightly / unit all')" "$(a_job "$smoke")" "$(a_job "$gate")" "$(a_job "$start")"
  for end in failure cancelled timed_out; do
    jobs_of 8 "$(a_job "$raw" skipped)" "$(a_job "$gate")" "$(a_job "$start" "$end")"
    red_for "run 8 (schedule) of long-runs.yml at $other has the job \"$start\" ended $end. The night read is run 8 at $other" "$v"
  done
}
break_file=go-lib/release-nightly-jobs.sh
break_from='[ -z "$ill" ] ||'
break_to='true ||'
