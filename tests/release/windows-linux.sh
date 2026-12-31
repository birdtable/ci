# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh, for a windows_amd64 row: the packages mingw.txt names are fetched, held to their sha256
# and installed with dpkg, engine-command has the compilers and the linker flags for Windows by their own
# names, a program it left is read, and the record names the archive's date and the sha256 of mingw.txt.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  container CGO_ENABLED=1 CGO_LDFLAGS=-v CGO_LDFLAGS_FOR_TARGET="-v -Wl,--no-insert-timestamp" \
    ENGINE_COMMAND='echo "command: $CC_FOR_TARGET $CXX_FOR_TARGET [$CGO_LDFLAGS] [$CGO_LDFLAGS_FOR_TARGET] CC=${CC-unset} GOOS=${GOOS-unset}"; '"$(built windows/app.exe)"
  want_exit 0
  want_says "curl https://deb.debian.org/debian/pool/main/m/mingw-w64/gcc-mingw_14.2.0-19%2B27_amd64.deb"
  want_says "mingw: mingw-common_12.0.0-5_all.deb, held to its sha256, from https://deb.debian.org/debian"
  want_says "dpkg -i "
  want_says "/gcc-mingw_14.2.0-19+27_amd64.deb "
  want_says "image: $image"
  want_says "cgo: MinGW 14.2.0"
  want_says "command: x86_64-w64-mingw32ucrt-gcc x86_64-w64-mingw32ucrt-g++ [-v] [-v -Wl,--no-insert-timestamp] CC=unset GOOS=unset"
  want_not_says "glibc"
  want_says "windows/app.exe is a Windows x64 program, with HIGH_ENTROPY_VA, DYNAMIC_BASE and NX_COMPAT"
  want_out container-id "sha256:feed linux/amd64, Debian's archive of 20260102T030405Z, mingw.txt $(sum_of <"$CI/go-lib/mingw.txt")"

  # What engine-command exits is what the script exits, and no program is read after a red one.
  container ENGINE_COMMAND='exit 7'
  want_exit 7
  want_not_says "Windows x64 program"
}
break_file=go-lib/release-container.sh
break_from=', mingw.txt $mingw_sum'
break_to=''
