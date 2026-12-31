# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a compiler with another thread model than posix is red before engine-command runs.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  compilers win32 '#define _UCRT'
  container
  want_exit 1
  want_says "x86_64-w64-mingw32ucrt-gcc has not the posix thread model"
  [ ! -e "$work/$runs/.tools" ] || fail "engine-command ran"
}
break_file=go-lib/release-container.sh
break_from='in *"Thread model: posix"*)'
break_to='in *"Thread model: "*)'
