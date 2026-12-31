# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start-windows.sh: the answer "unsafe", for a profile folder another account can change, is red with what
# release-start-windows.ps1 found, says that the program was not started, and reads as no exit code and no refusal of
# Windows. The folder the .ps1 names is shown, and its warning is one; nothing else it writes beside its answer is.
# shellcheck source=tests/release/start-windows-common.sh
. "$suite_dir/start-windows-common.sh"
check() {
  pe engine/engine.exe "$program"
  system 'printf "%s\r\n" "unsafe D:\\ lets S-1-5-11 change it, with the rights 0x1301bf"'
  start_windows
  want_exit 1
  want_says 'engine.exe was not started: its profile folder is not safe from other accounts: D:\ lets S-1-5-11 change it, with the rights 0x1301bf'
  want_not_says 'engine.exe starts'
  want_not_says 'does not start'
  want_not_says 'gave no answer'

  system 'printf "%s\r\n" "profile: C:\\Temp\\release-start.x" "::error::planted" "warning: C:\\Temp\\release-start.x was not removed: held" >&2
echo "exit 0x00000000"'
  start_windows
  want_exit 0
  want_says '  profile: C:\Temp\release-start.x'
  want_says '::warning title=go-lib::go-release: start windows_amd64: C:\Temp\release-start.x was not removed: held'
  want_not_says '::error::planted'
}
break_file=go-lib/release-start-windows.sh
break_from='^unsafe\ ([^[:cntrl:]]+)$'
break_to='^unsound\ ([^[:cntrl:]]+)$'
