# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh start: the job start is given the engine of build's pass for its one target, held to the first
# digest of that row's slot. Another digest is red, and so is a target the matrix does not have.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
rows='[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2},{"pass":"build","target":"windows_amd64","slot":3},{"pass":"rebuild","target":"windows_amd64","slot":4}]'
check() {
  local built rebuilt outputs t
  artifact made engine-rebuild-windows_amd64 bin/engine.exe 'the rebuild'
  rebuilt=$digest
  artifact made engine-build-windows_amd64 bin/engine.exe 'the engine'
  built=$digest
  outputs="{\"slot-1\":\"$none $none\",\"slot-2\":\"$none $none\",\"slot-3\":\"$built $none\",\"slot-4\":\"$rebuilt $none\"}"

  mkdir -p "$work/down" && cp "$work/made/engine-build-windows_amd64.zip" "$work/down/"
  hold start "ROWS=$rows" "OUTPUTS=$outputs" TARGET=windows_amd64 FROM=down
  want_exit 0
  want_says 'artifacts: engine-build-windows_amd64 has the digest its job gave'
  want_not_says linux_amd64
  want_file held/bin/engine.exe 'the engine'

  fresh
  mkdir -p "$work/down" && cp "$work/made/engine-rebuild-windows_amd64.zip" "$work/down/engine-build-windows_amd64.zip"
  hold start "ROWS=$rows" "OUTPUTS=$outputs" TARGET=windows_amd64 FROM=down
  want_exit 1
  want_says "engine-build-windows_amd64: the zip downloaded has the digest $rebuilt, not $built"
  want_none

  for t in windows_arm64 ''; do
    hold start "ROWS=$rows" "OUTPUTS=$outputs" "TARGET=$t" FROM=down
    want_exit 1
    want_says 'ROWS names no start artifact'
    want_none
  done
}
break_file=go-lib/release-artifacts.sh
break_from='.pass == "build" and .target == $target'
break_to='.pass == "build"'
