# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh runner-image: a row built once has the build pass's runner image alone, held to its
# slot's second digest. An image of a rebuild it did not have is one more than the rows name, and red.
# shellcheck source=tests/release/artifacts-once-common.sh
. "$suite_dir/artifacts-once-common.sh"
images() {
  local a i=0
  fresh
  outputs='{'
  for a in build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64; do
    i=$((i + 1))
    artifact "down/runner-image-$a" "runner-image-$a" image "os=$a"
    outputs="$outputs\"slot-$i\":\"$none $digest\","
  done
  outputs="$outputs\"slot-4\":\"\"}"
}
check() {
  images
  hold runner-image "ROWS=$once_rows" "OUTPUTS=$outputs" FROM=down
  want_exit 0
  want_file held/runner-image-build-darwin_arm64/image 'os=build-darwin_arm64'
  want_file held/runner-image-rebuild-linux_amd64/image 'os=rebuild-linux_amd64'
  [ ! -e "$work/held/runner-image-rebuild-darwin_arm64" ] || fail "a rebuild's runner image for darwin_arm64, which is built once"

  images
  artifact down/runner-image-rebuild-darwin_arm64 runner-image-rebuild-darwin_arm64 image 'os=rebuild-darwin_arm64'
  hold runner-image "ROWS=$once_rows" "OUTPUTS=$outputs" FROM=down
  want_exit 1
  want_says 'runner-image-rebuild-darwin_arm64: one more than the runner-image artifacts of this run'
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='[ -n "$known" ] || refuse'
break_to='true || refuse'
