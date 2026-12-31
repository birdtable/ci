# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start-windows.sh: a program that ends with a Windows error code, 0xC0000000 and up, did not start, and a
# DLL that is not there is named; every exit code below counts as started, as a program need not know --version.
# The code is judged whole: 0xC0000135 and 0x00000035 have the same low 8 bits.
# shellcheck source=tests/release/start-windows-common.sh
. "$suite_dir/start-windows-common.sh"
check() {
  local code
  pe engine/bin/engine.exe "$program"
  for code in 00000000 00000001 00000035 000000FF BFFFFFFF; do
    system "echo 'exit 0x$code'"
    start_windows
    want_exit 0
    want_says "go-release: start windows_amd64: bin/engine.exe starts (--version: exit code 0x$code)"
  done
  for code in C0000000 C0000005 C0000135 C0000139 C000007B FFFFFFFF; do
    system "printf 'exit 0x$code\r\n'"
    start_windows
    want_exit 1
    want_says "bin/engine.exe does not start: run with --version, it ended with the Windows error code 0x$code"
  done
  system "echo 'exit 0xC0000135'"
  start_windows
  want_says '0xC0000135: a DLL it needs is not there'

  system "echo 'refused 216'"
  start_windows
  want_exit 1
  want_says 'it was refused by Windows, with error 216'
}
break_file=go-lib/release-start-windows.sh
break_from='code >= 0xC0000000'
break_to='(code & 0xFF) == 0x35'
