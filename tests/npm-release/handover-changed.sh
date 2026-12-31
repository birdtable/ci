# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The hand-over: the archives pack gave are put in place, and changed ones are refused, none unpacked.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/../release/artifacts-common.sh"
# shellcheck source=tests/npm-release/common.sh
. "$suite_dir/common.sh"
check() {
  local gave
  artifact down npm-release-npm-archives a.tgz packed
  gave=$digest
  take "$gave"
  want_exit 0
  want_file held/a.tgz packed
  artifact down2 npm-release-npm-archives a.tgz changed
  take "$gave" down2 held2
  want_exit 1
  want_says "npm-release-npm-archives: the zip downloaded has the digest $digest, not $gave, which its job gave"
  [ ! -e "$work/held2" ] || fail 'changed archives were put in place'
}
break_file=go-lib/release-artifacts.sh
break_from='[ "$got" = "$3" ]'
break_to='true'
