# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a compiler for another C library than the UCRT is red before engine-command runs.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  compilers posix '#define __MSVCRT__ 1'
  container
  want_exit 1
  want_says "x86_64-w64-mingw32ucrt-gcc does not build for the UCRT"
  [ ! -e "$work/$runs/.tools" ] || fail "engine-command ran"
}
break_file=go-lib/release-container.sh
break_from='in *"#define _UCRT"*)'
break_to='in *"#define "*)'
