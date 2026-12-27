# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh engine, in rebuild: for a row built once it takes build's engine, and for each other row
# its own pass's alone. A slot is empty for a declared row only. One target, built once, is taken too.
# shellcheck source=tests/release/artifacts-once-common.sh
. "$suite_dir/artifacts-once-common.sh"
check() {
  made_once
  rebuild
  want_exit 0
  want_says 'artifacts: engine-build-darwin_arm64 has the digest its job gave'
  want_file held/bin/build-darwin_arm64 build-darwin_arm64
  want_file held/bin/rebuild-linux_amd64 rebuild-linux_amd64
  [ ! -e "$work/held/bin/build-linux_amd64" ] || fail "rebuild was given build's engine for linux_amd64, which is built twice"

  # Not declared: the second pass has to be there, with its digest.
  made_once
  rebuild 'ROWS=[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2},{"pass":"build","target":"darwin_arm64","slot":3},{"pass":"rebuild","target":"darwin_arm64","slot":4}]'
  want_exit 1
  want_says 'engine-rebuild-darwin_arm64: its job gave no digest'
  want_none

  # The pattern matches one artifact alone, and its zip is in FROM itself.
  made_once
  cp "$work/down/engine-build-darwin_arm64/engine-build-darwin_arm64.zip" "$work/one.zip"
  fresh
  mkdir -p "$work/down" && mv "$work/one.zip" "$work/down/engine-build-darwin_arm64.zip"
  rebuild 'ROWS=[{"pass":"build","target":"darwin_arm64","once":true,"slot":3}]'
  want_exit 0
  want_file held/bin/build-darwin_arm64 build-darwin_arm64
}
break_file=go-lib/release-artifacts.sh
break_from=' or .once == true then'
break_to=' then'
