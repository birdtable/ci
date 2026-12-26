# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh install-digest: the digest line of each runner install-digest names is held to the
# digest in its row's slot, and comes out as release-digest.sh compare reads it; a row install-digest does
# not name has no artifact, and none is asked for. One with another digest is red.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
digests() {
  hold install-digest 'ROWS=[{"os":"ubuntu-latest","archive":"a","digest":true,"slot":1},{"os":"windows-latest","archive":"b","digest":false,"slot":0},{"os":"macos-latest","archive":"c","digest":true,"slot":2}]' \
    "OUTPUTS={\"slot-1\":\"$a\",\"slot-2\":\"$b\"}" FROM=down
}
check() {
  local a b
  fresh
  artifact down/install-digest-ubuntu-latest install-digest-ubuntu-latest install-digest.txt sha256:11
  a=$digest
  artifact down/install-digest-macos-latest install-digest-macos-latest install-digest.txt sha256:11
  b=$digest
  digests
  want_exit 0
  want_file held/install-digest-ubuntu-latest/install-digest.txt sha256:11
  run go-lib/release-digest.sh STEP=compare 'INSTALL_DIGEST=["ubuntu-latest","macos-latest"]' DIGESTS=held
  want_exit 0

  rm -rf "$work/held"
  artifact down/install-digest-ubuntu-latest install-digest-ubuntu-latest install-digest.txt sha256:22
  digests
  want_exit 1
  want_says "install-digest-ubuntu-latest: the zip downloaded has the digest $digest, not $a, which its job gave"
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='select(.digest) | '
break_to=''
