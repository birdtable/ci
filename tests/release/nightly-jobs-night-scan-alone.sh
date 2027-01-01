# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-nightly-jobs.sh, "newest": a dispatch of the scan alone at the tag's commit is passed over, for a full
# night there and, with none, for the newest on main.
# shellcheck source=tests/release/nightly-jobs-night-common.sh
. "$suite_dir/nightly-jobs-night-common.sh"
check() {
  local scan
  scan=$(a_run 7 10 workflow_dispatch)
  good_night
  listing workflow_dispatch "$scan"
  on_main workflow_dispatch "$scan"
  quiet 7
  green 6
  listing schedule "$(a_run 5 01 schedule)"
  full 5
  green 5
}
break_file=go-lib/release-nightly-jobs.sh
break_from=$'    [ "$from" = commit ] ||\n      refuse "no'
break_to=$'    false ||\n      refuse "no'
