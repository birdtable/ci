# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# os-proof.sh reads a night's jobs past the first page: a system whose one job is on page 2 is green, or
# red, as if it were on page 1.
# shellcheck source=tests/release-proof/common.sh
. "$suite_dir/common.sh"
check() {
  night success
  proof require
  want_exit 0
  want_out os-proof '{"ubuntu-latest":"green","macos-latest":"green"}'

  night failure
  proof require
  want_exit 1
  want_says '::error title=os-proof::os-proof: macos-latest: red in https://github.com/birdtable/go-proc/actions/runs/40'
  want_out os-proof '{"ubuntu-latest":"green","macos-latest":"red"}'
}
# The first page alone is read.
break_file=go-lib/run-jobs.sh
break_from='    [ $((page * 30)) -lt "$total" ] || break'
break_to='    break'
