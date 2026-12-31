# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# engine-check.sh TARGET=windows_amd64 CGO=true: the row's build before there is a tag, in go-lib/mingw.txt's image
# whatever ENGINE_IMAGE says, with go-release.yml's own linker flag for Windows and engine-path, and with the
# checks of the program it leaves. With no cgo it is refused. Needs yq.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
engine_check() { # $@ NAME=value
  run go-lib/engine-check.sh GITHUB_WORKSPACE="$work" RUNNER_OS=Linux RUNNER_ARCH=X64 TARGET=windows_amd64 "$@"
}
check() {
  local from=$CI CI=$CI
  windows_linux
  mkdir -p "$CI/.github"
  cp -R "$from/.github/workflows" "$CI/.github/"
  put f.txt x
  commit_work c >/dev/null
  engine_check CGO=true ENGINE_COMMAND="$(built app.exe)" ENGINE_IMAGE="${image%1}2" CGO_LDFLAGS_FOR_TARGET=-of-the-job
  want_exit 0
  want_says "image: $image"
  want_says 'in: CGO_LDFLAGS_FOR_TARGET=-Wl,--no-insert-timestamp'
  want_not_says 'in: CGO_LDFLAGS=-'
  want_says '.tools/engine/app.exe is a Windows x64 program'
  shown app.exe 0x26 00008160 libwinpthread-1.dll
  engine_check CGO=true ENGINE_COMMAND="$(built app.exe)"
  want_exit 1
  want_says 'asks for libwinpthread-1.dll'
  engine_check ENGINE_COMMAND=c
  want_exit 1
  want_says 'engine-check: windows_amd64: only with CGO true is a Windows target built on Linux'
  want_not_says 'docker run'
}
break_file=go-lib/engine-check.sh
break_from='  ENGINE_IMAGE=$mingw_image'
break_to='  :'
