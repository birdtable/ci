# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh, on a tag: a program that asks for a DLL of MinGW's own is red unless that DLL lies
# beside it, and so is a DLL that asks for one. In another folder it is not beside.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI dll
  windows_linux
  for dll in libstdc++-6.dll libgcc_s_seh-1.dll libwinpthread-1.dll LIBSTDC++-6.DLL; do
    shown app.exe 0x26 00008160 KERNEL32.dll "$dll"
    container
    want_exit 1
    want_says "windows/app.exe asks for $dll, which no Windows has and which does not lie beside it"
  done

  shown app.exe 0x26 00008160 KERNEL32.dll libstdc++-6.dll
  shown libstdc++-6.dll 0x2022 00000160 KERNEL32.dll
  container ENGINE_COMMAND="$(built windows/app.exe libstdc++-6.dll)"
  want_exit 1
  want_says "windows/app.exe asks for libstdc++-6.dll"
  container ENGINE_COMMAND="$(built windows/app.exe windows/libstdc++-6.dll)"
  want_exit 0

  shown libstdc++-6.dll 0x2022 00000160 KERNEL32.dll libgcc_s_seh-1.dll
  container ENGINE_COMMAND="$(built windows/app.exe windows/libstdc++-6.dll)"
  want_exit 1
  want_says "windows/libstdc++-6.dll asks for libgcc_s_seh-1.dll"
}
break_file=go-lib/mingw.sh
break_from='[ -n "$beside" ] ||'
break_to='true ||'
