# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a job there twice is red.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  jobs_of 7 "$(a_job "$smoke")" "$(a_job "$smoke")"
  red_for "has 2 jobs named \"nightly / extra-check smoke ubuntu-latest\""
}
break_file=go-lib/release-nightly-jobs.sh
break_from='($found | length) > 1'
break_to='($found | length) > 2'
