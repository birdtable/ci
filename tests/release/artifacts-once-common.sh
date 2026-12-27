# shellcheck shell=bash disable=SC2034,SC2154
# The engines of a run whose darwin_arm64 is built once: linux_amd64's two passes in slots 1 and 2,
# darwin_arm64's one build in slot 3, and slot 4 empty. For the cases of what rebuild takes.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
once_rows='[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2},{"pass":"build","target":"darwin_arm64","once":true,"slot":3}]'
made_once() { # makes the three engines in down/, and sets outputs
  local a i=0
  fresh
  outputs='{'
  for a in build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64; do
    i=$((i + 1))
    artifact "down/engine-$a" "engine-$a" "bin/$a" "$a"
    outputs="$outputs\"slot-$i\":\"$digest $none\","
  done
  outputs="$outputs\"slot-4\":\"\"}"
}
rebuild() { # $@ NAME=value
  hold engine PASS=rebuild "ROWS=$once_rows" "OUTPUTS=$outputs" FROM=down "$@"
}
