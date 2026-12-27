# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-artifacts.sh engine, in rebuild: a row built once whose engine build did not leave is red, naming
# it, as is one whose engine job gave no digest. Nothing is unpacked.
# shellcheck source=tests/release/artifacts-once-common.sh
. "$suite_dir/artifacts-once-common.sh"
check() {
  made_once
  rm -rf "$work/down/engine-build-darwin_arm64"
  rebuild
  want_exit 1
  want_says 'engine-build-darwin_arm64: not there: the run has no such artifact'
  want_none

  made_once
  rebuild "OUTPUTS=$(jq -c '.["slot-3"] = ""' <<<"$outputs")"
  want_exit 1
  want_says 'engine-build-darwin_arm64: its job gave no digest'
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='.[] | "engine-\(.pass)-\(.target) \(.slot)" + (if'
break_to='.[] | select(.once != true) | "engine-\(.pass)-\(.target) \(.slot)" + (if'
