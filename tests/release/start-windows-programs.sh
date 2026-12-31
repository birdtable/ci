# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start-windows.sh: each program of the engine's folder is started, whatever its name, one red one is
# enough, and a DLL, a script and a file that only starts as a program does are none. An engine with no program is a
# warning. A windows_arm64 program is not started on an x64 runner, which the log and the summary say; in a
# windows_amd64 row the same runner starts what is there.
# shellcheck source=tests/release/start-windows-common.sh
. "$suite_dir/start-windows-common.sh"
check() {
  local target
  pe engine/engine.exe "$program"
  pe 'engine/sub folder/second' "$program"
  pe engine/engine.dll "$library"
  put engine/readme.txt 'MZ, and no program'
  put engine/empty.exe
  system 'case "$*" in *second*) echo "exit 0xC0000135" ;; *) echo "exit 0x00000000" ;; esac'
  start_windows
  want_exit 1
  want_says ': engine.exe starts (--version: exit code 0x00000000)'
  want_says ': sub folder/second does not start'
  want_not_says 'engine.dll'
  want_not_says 'readme.txt'
  want_not_says 'empty.exe'

  start_windows TARGET=windows_arm64
  want_exit 0
  want_says 'go-release: start windows_arm64: engine.exe was not started: the runner is X64'
  want_summary 'go-release: start windows_arm64: engine.exe was not started: the runner is X64'
  want_not_says ' starts ('
  start_windows TARGET=windows_arm64 RUNNER_ARCH=ARM64
  want_exit 1
  want_says ': engine.exe starts (--version: exit code 0x00000000)'

  rm "$work/engine/engine.exe" "$work/engine/sub folder/second"
  start_windows
  want_exit 0
  want_says '::warning title=go-lib::go-release: start windows_amd64: the engine holds no Windows program, so nothing was started'

  for target in linux_amd64 'windows_amd64 x' ''; do
    start_windows "TARGET=$target"
    want_exit 1
    want_says 'the target is not a windows_* one'
  done
  start_windows ENGINE=
  want_exit 1
  want_says "the engine's folder '' is not a folder"
}
break_file=go-lib/release-start-windows.sh
break_from='[ $((flags & 0x2000)) = 0 ]'
break_to='[ $((flags & 0x2000)) != 1 ]'
