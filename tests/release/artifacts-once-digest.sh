# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-artifacts.sh engine, in rebuild: build's engine for a row built once is held to the digest build's
# engine job gave. With another digest it is red, naming it, and it is not unpacked.
# shellcheck source=tests/release/artifacts-once-common.sh
. "$suite_dir/artifacts-once-common.sh"
check() {
  made_once
  artifact down/engine-build-darwin_arm64 engine-build-darwin_arm64 bin/build-darwin_arm64 'another engine'
  rebuild
  want_exit 1
  want_says "engine-build-darwin_arm64: the zip downloaded has the digest $digest, not "
  [ ! -e "$work/held/bin/build-darwin_arm64" ] || fail "an engine with another digest was unpacked"
}
break_file=go-lib/release-artifacts.sh
break_from='[ "$got" = "$3" ] || refuse'
break_to='true || refuse'
