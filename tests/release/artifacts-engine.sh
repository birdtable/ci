# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh engine: each engine is held to the first digest of its own row's slot. build is given
# its own pass's, a single one too, and rebuild both passes', of which it uses its own: each has them merged in
# one folder. check takes both passes', each in a folder of its name. An engine with another digest than its
# slot's is red, one rebuild does not use too.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
rows='[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2},{"pass":"build","target":"darwin_arm64","slot":3},{"pass":"rebuild","target":"darwin_arm64","slot":4}]'
engines() { # $1 pass, $2... NAME=value
  local pass=$1
  shift
  hold engine "PASS=$pass" "ROWS=$rows" "OUTPUTS=$outputs" FROM=down "$@"
}
# down puts the artifacts named in down/, each in its folder. A second zip of the same file holds another
# time, so each is made once, in made/, and copied.
down() {
  local a
  fresh
  for a; do mkdir -p "$work/down/engine-$a" && cp "$work/made/engine-$a.zip" "$work/down/engine-$a/"; done
}
check() {
  local a i=0
  outputs='{'
  for a in build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64 rebuild-darwin_arm64; do
    i=$((i + 1))
    artifact made "engine-$a" "bin/$a" "$a"
    outputs="$outputs\"slot-$i\":\"$digest $none\","
  done
  outputs="$outputs\"slot-5\":\"\"}"

  down build-linux_amd64 build-darwin_arm64
  engines build
  want_exit 0
  want_says 'artifacts: engine-build-linux_amd64 has the digest its job gave'
  want_says 'artifacts: engine-build-darwin_arm64 has the digest its job gave'
  want_file held/bin/build-linux_amd64 build-linux_amd64
  want_file held/bin/build-darwin_arm64 build-darwin_arm64

  down build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64 rebuild-darwin_arm64
  engines rebuild
  want_exit 0
  want_file held/bin/rebuild-linux_amd64 rebuild-linux_amd64
  want_file held/bin/rebuild-darwin_arm64 rebuild-darwin_arm64
  for a in build-linux_amd64 build-darwin_arm64; do
    [ ! -e "$work/held/bin/$a" ] || fail "rebuild was given engine-$a, which is build's"
  done
  down build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64 rebuild-darwin_arm64
  cp "$work/made/engine-rebuild-linux_amd64.zip" "$work/down/engine-build-linux_amd64/engine-build-linux_amd64.zip"
  engines rebuild
  want_exit 1
  want_says 'engine-build-linux_amd64: the zip downloaded has the digest'

  down build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64 rebuild-darwin_arm64
  engines both
  want_exit 0
  want_file held/engine-build-linux_amd64/bin/build-linux_amd64 build-linux_amd64
  want_file held/engine-rebuild-darwin_arm64/bin/rebuild-darwin_arm64 rebuild-darwin_arm64

  # One target: the pattern matches one artifact, and its zip is in FROM itself.
  fresh
  mkdir -p "$work/down" && cp "$work/made/engine-build-linux_amd64.zip" "$work/down/"
  engines build 'ROWS=[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2}]'
  want_exit 0
  want_file held/bin/build-linux_amd64 build-linux_amd64

  # One engine with another digest.
  down build-linux_amd64 build-darwin_arm64
  artifact down/engine-build-darwin_arm64 engine-build-darwin_arm64 bin/build-darwin_arm64 'another engine'
  engines build
  want_exit 1
  want_says "engine-build-darwin_arm64: the zip downloaded has the digest $digest, not "

  # Each engine is held to its own row's slot.
  down build-linux_amd64 rebuild-linux_amd64 build-darwin_arm64 rebuild-darwin_arm64
  cp "$work/made/engine-rebuild-linux_amd64.zip" "$work/down/engine-build-linux_amd64/engine-build-linux_amd64.zip"
  cp "$work/made/engine-build-linux_amd64.zip" "$work/down/engine-rebuild-linux_amd64/engine-rebuild-linux_amd64.zip"
  engines both
  want_exit 1
  want_says 'engine-build-linux_amd64: the zip downloaded has the digest'
  want_none
}
break_file=go-lib/release-artifacts.sh
break_from='select(.pass == $pass)'
break_to='select(.pass != $pass)'
