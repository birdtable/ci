# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh: a job whose name differs only by its end is not the job named.
# shellcheck source=tests/release/nightly-jobs-common.sh
. "$suite_dir/nightly-jobs-common.sh"
check() {
  good
  jobs_of 7 "$(a_job "$smoke (2)")"
  red_for "has no job named \"nightly / extra-check smoke ubuntu-latest\""
}
break_file=go-lib/release-nightly-jobs.sh
break_from='select(.name == $name)'
break_to='select(.name | startswith($name))'
