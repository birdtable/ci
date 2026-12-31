# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh: a windows_amd64 row builds in the image of mingw.txt alone, and with cgo alone; no
# other target but linux_* has a container.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  container ENGINE_IMAGE="${image%1}2"
  want_exit 1
  want_says "windows_amd64: the image is not $image, the one go-lib/mingw.txt names"
  want_not_says "docker run"
  container CGO=false
  want_exit 1
  want_says "a Windows row builds on Linux with cgo alone"
  want_not_says "docker run"
  container ENGINE_PATH=
  want_exit 1
  want_says "no ENGINE_PATH"
  container TARGET=windows_arm64
  want_exit 1
  want_says "a container builds a linux_* row, or windows_amd64 with cgo"
  want_not_says "docker run"
}
break_file=go-lib/release-container.sh
break_from='[ "$ENGINE_IMAGE" = "$mingw_image" ] ||'
break_to='[ -n "$ENGINE_IMAGE" ] ||'
