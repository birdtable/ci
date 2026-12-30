# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a job skipped, failed, cancelled or not completed is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  local c
  for c in skipped failure cancelled; do
    good
    jobs_of 7 "$(a_job "$smoke" "$c")"
    red_for "has the job \"nightly / extra-check smoke ubuntu-latest\" ended $c"
  done
  good
  jobs_of 7 "$(a_job "$smoke" success in_progress)"
  red_for "has the job \"nightly / extra-check smoke ubuntu-latest\" not completed: in_progress"
}
break_file=go-lib/release-nightly-jobs.sh
break_from='$found[0].conclusion != "success"'
break_to='$found[0].conclusion == "failure"'
