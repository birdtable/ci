# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The windows-linux-security cases: the windows-linux ones' copy, with a third package, of the security archive.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
secured=pool/updates/main/m/mingw-w64/mingw-sec_12.0.0-5+deb13u1_all.deb

with_security() { # $1 non-empty: with the security archive's date
  windows_linux
  [ -z "${1-}" ] || echo "security-snapshot 20260203T040506Z" >>"$CI/go-lib/mingw.txt"
  echo "package $(echo "the bytes of ${secured##*/}" | sum_of) $secured" >>"$CI/go-lib/mingw.txt"
}
