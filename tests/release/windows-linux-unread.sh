# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-container.sh: a file that starts as a Windows program does and that objdump cannot read, or whose
# header it does not show, is red, beside a good program too.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  container ENGINE_COMMAND="$(built windows/app.exe windows/bent.exe)"
  want_exit 1
  want_says "objdump cannot read "
  want_says "windows/bent.exe, which starts as a Windows program does"

  echo "bent.exe:     file format pei-x86-64" >"$out_dir/shown/bent.exe"
  container ENGINE_COMMAND="$(built windows/app.exe windows/bent.exe)"
  want_exit 1
  want_says "objdump shows no header of "
}
break_file=go-lib/mingw.sh
break_from='|| refuse "objdump cannot read $shown'
break_to='|| continue; : "objdump cannot read $shown'
