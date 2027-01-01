# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh, on a tag: a program whose header lacks HIGH_ENTROPY_VA, DYNAMIC_BASE or NX_COMPAT is
# red, and the line names each one that is missing.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI row
  windows_linux
  for row in 00008140:HIGH_ENTROPY_VA 00008120:DYNAMIC_BASE 00008060:NX_COMPAT \
    '00000000:HIGH_ENTROPY_VA DYNAMIC_BASE NX_COMPAT'; do
    shown app.exe 0x26 "${row%%:*}" KERNEL32.dll
    container
    want_exit 1
    want_says "windows/app.exe is linked without ${row#*:}: "
  done
}
break_file=go-lib/mingw.sh
break_from='[ $((bits & ${p%%:*})) != 0 ] ||'
break_to='true ||'
