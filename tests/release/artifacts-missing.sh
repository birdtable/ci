# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-artifacts.sh leaves nothing out: no digest, or what is not one, an artifact that is not there,
# one more than the rows name, a download that is not one zip, a zip that does not unpack, and rows or
# outputs that cannot be read are each red, with a line of their own and nothing unpacked.
# shellcheck source=tests/release/artifacts-common.sh
. "$suite_dir/artifacts-common.sh"
rows='[{"pass":"build","target":"linux_amd64","slot":1},{"pass":"rebuild","target":"linux_amd64","slot":2}]'
engines() { # $1 the job's outputs, $2... NAME=value
  local outputs=$1
  shift
  hold engine PASS=both "ROWS=$rows" "OUTPUTS=$outputs" FROM=down "$@"
}
check() {
  local d a b
  fresh
  artifact down release-build file 'text'
  d=$digest
  hold one NAME=release-build DIGEST= FROM=down
  want_exit 1
  want_says '::error title=go-lib::go-release: artifacts: release-build: its job gave no digest'
  want_none
  for a in "sha256:$d" "${d%?}" "${d}0" "${d%?}G" "$d $d" latest; do
    hold one NAME=release-build "DIGEST=$a" FROM=down
    want_exit 1
    want_says 'release-build: what its job gave is not a digest, 64 characters from [0-9a-f]'
    want_none
  done
  hold one NAME= "DIGEST=$d" FROM=down
  want_exit 1
  want_says 'NAME names no artifact'

  hold one NAME=release-build "DIGEST=$d" FROM=nowhere
  want_exit 1
  want_says 'release-build: not there: the run has no such artifact'
  put down/second.zip 'x'
  hold one NAME=release-build "DIGEST=$d" FROM=down
  want_exit 1
  want_says 'release-build: its download holds 2 files, not one zip'
  want_none
  fresh
  mkdir -p "$work/down/release-build"
  hold one NAME=release-build "DIGEST=$d" FROM=down
  want_exit 1
  want_says 'release-build: its download is not one zip'
  fresh
  put down/release-build.zip 'not a zip'
  hold one NAME=release-build "DIGEST=$(sum_of "$work/down/release-build.zip")" FROM=down
  want_exit 1
  want_says 'release-build: its zip does not unpack: '
  want_none

  # The rows: every one has its digest and its artifact, and no other artifact is there.
  fresh
  artifact down/engine-build-linux_amd64 engine-build-linux_amd64 engine 'built'
  a=$digest
  artifact down/engine-rebuild-linux_amd64 engine-rebuild-linux_amd64 engine 'built again'
  b=$digest
  engines "{\"slot-1\":\"$a $none\"}"
  want_exit 1
  want_says 'engine-rebuild-linux_amd64: its job gave no digest'
  want_none
  engines "{\"slot-1\":\"$a $none\",\"slot-2\":\"$b\"}"
  want_exit 1
  want_says 'engine-rebuild-linux_amd64: what its job gave is not two digests'
  engines "{\"slot-1\":\"$a $none\",\"slot-2\":\" $none\"}"
  want_exit 1
  want_says 'engine-rebuild-linux_amd64: its job gave no digest'
  put down/engine-build-other/engine-build-other.zip 'x'
  engines "{\"slot-1\":\"$a $none\",\"slot-2\":\"$b $none\"}"
  want_exit 1
  want_says 'engine-build-other: one more than the engine artifacts of this run'
  want_none
  # One artifact of two: download-artifact puts a single match in FROM itself.
  fresh
  artifact down engine-build-linux_amd64 engine 'built'
  engines "{\"slot-1\":\"$digest $none\",\"slot-2\":\"$b $none\"}"
  want_exit 1
  want_says 'not there: the run has no such artifact'
  want_none
  # One there in its folder, and the other not.
  fresh
  artifact down/engine-build-linux_amd64 engine-build-linux_amd64 engine 'built'
  engines "{\"slot-1\":\"$digest $none\",\"slot-2\":\"$b $none\"}"
  want_exit 1
  want_says 'engine-rebuild-linux_amd64: not there: the run has no such artifact'
  want_none

  engines '{}' 'ROWS=[]'
  want_exit 1
  want_says 'ROWS names no engine artifact'
  engines '{}' ROWS=
  want_exit 1
  want_says 'ROWS names no engine artifact'
  engines '{}' 'ROWS=[{'
  want_exit 1
  want_says 'ROWS is not the matrix release-settings.sh wrote'
  engines ''
  want_exit 1
  want_says 'OUTPUTS is not the outputs of a job'
  engines '{}' PASS=second
  want_exit 1
  want_says "PASS is build, rebuild or both, not 'second'"
  engines '{}' FROM=
  want_exit 1
  want_says 'FROM and TO each name a folder'
  hold all FROM=down
  want_exit 1
  want_says "release-artifacts.sh takes one, engine, runner-image, start or install-digest, not 'all'"
}
break_file=go-lib/release-artifacts.sh
break_from='[ -n "$known" ] || refuse'
break_to='[ -n "$base" ] || refuse'
