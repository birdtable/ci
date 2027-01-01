# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The hand-over: with no digest from pack it is refused, and nothing is unpacked.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/../release/artifacts-common.sh"
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  artifact down npm-release-npm-archives a.tgz packed
  take ''
  want_exit 1
  want_says 'npm-release-npm-archives: its job gave no digest'
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='[ -n "$2" ]'
break_to='true'
