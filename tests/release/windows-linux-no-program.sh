# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh, on a tag: a windows_amd64 row whose engine-command left no Windows x64 program is red.
# A Linux program, a DLL and a 32-bit program are none.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  container ENGINE_COMMAND='mkdir -p .tools/engine; printf "\177ELF" >.tools/engine/app'
  want_exit 1
  want_says "windows_amd64: engine-path holds no Windows x64 program"

  shown lib.dll 0x2022 00000160 KERNEL32.dll
  container ENGINE_COMMAND="$(built lib.dll)"
  want_exit 1
  want_says "engine-path holds no Windows x64 program"

  format=pei-i386 shown app32.exe 0x122 00000140 KERNEL32.dll
  container ENGINE_COMMAND="$(built app32.exe)"
  want_exit 1
  want_says "app32.exe is no Windows x64 file"
  want_says "engine-path holds no Windows x64 program"

  container ENGINE_COMMAND=:
  want_exit 1
  want_says "is not a folder: engine-command left no Windows program"
}
break_file=go-lib/mingw.sh
break_from='[ "$programs" -gt 0 ] ||'
break_to='[ "$programs" -ge 0 ] ||'
