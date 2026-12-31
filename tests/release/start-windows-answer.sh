# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start-windows.sh: only an answer of the four forms counts. None, a PowerShell that failed, more lines
# than one or a short code is red, never a start. What the program printed is shown as its own, and decides nothing: an
# answer in it is not read, and a line of it that starts with :: is no workflow command.
# shellcheck source=tests/release/start-windows-common.sh
. "$suite_dir/start-windows-common.sh"
check() {
  local body
  pe engine/engine.exe "$program"
  for body in ':' 'echo "exit 0x00000000"; exit 1' 'echo "exit 0x00000000"; echo "exit 0x00000000"' 'echo "exit 0x0"' \
    'echo "exit 0"' 'echo "a line and exit 0x00000000"' 'echo "refused"' \
    'echo "unsafe"' 'echo "unsafe C:\ is open"; echo "exit 0x00000000"'; do
    system "$body"
    start_windows
    want_exit 1
    want_says 'engine.exe could not be run: release-start-windows.ps1 gave no answer'
    want_not_says 'engine.exe starts'
  done
  system 'echo "the script broke" >&2; exit 1'
  start_windows
  want_exit 1
  want_says '  | the script broke'

  system 'while [ "$#" -gt 0 ]; do [ "$1" != -Log ] || log=$2; shift; done
printf "%s\n" "exit 0x00000000" "::error::planted" >"$log"; printf "one\r::error::planted\n" >>"$log"; echo "exit 0xC0000135"'
  start_windows
  want_exit 1
  want_says '  | exit 0x00000000'
  want_says '  | ::error::planted'
  want_says '  | one::error::planted'
  want_says 'the Windows error code 0xC0000135'
  ! grep -q '^[[:space:]]*::error::planted' "$out_dir/log" || fail 'a line of the program is a workflow command'
}
break_file=go-lib/release-start-windows.sh
break_from='2>"$dir/error") || said="failed: $said"'
break_to='2>"$dir/error") || :'
