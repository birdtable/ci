# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh runner-image: each engine pass's runner image is held to the second digest of its
# row's slot, never the engine's, and comes out as release-check.sh reads it. One with another digest is red.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
images() {
  hold runner-image 'ROWS=[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2}]' \
    "OUTPUTS={\"slot-1\":\"$none $a\",\"slot-2\":\"$none $b\"}" FROM=down
}
check() {
  local a b
  fresh
  artifact down/runner-image-build-linux_amd64 runner-image-build-linux_amd64 image 'os=ubuntu24'
  a=$digest
  artifact down/runner-image-rebuild-linux_amd64 runner-image-rebuild-linux_amd64 image 'os=ubuntu24, the second'
  b=$digest
  images
  want_exit 0
  want_file held/runner-image-build-linux_amd64/image 'os=ubuntu24'
  want_file held/runner-image-rebuild-linux_amd64/image 'os=ubuntu24, the second'

  rm -rf "$work/held"
  artifact down/runner-image-build-linux_amd64 runner-image-build-linux_amd64 image 'os=other'
  images
  want_exit 1
  want_says "runner-image-build-linux_amd64: the zip downloaded has the digest $digest, not $a, which its job gave"
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='runner-image) field=2'
break_to='runner-image) field=1'
