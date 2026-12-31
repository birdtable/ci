# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a package of the security archive is taken from it, at deb.debian.org and then at its
# snapshot by its own date, and the record names both dates.
# shellcheck source=tests/release/windows-linux-security-common.sh
. "$suite_dir/windows-linux-security-common.sh"
check() {
  local CI=$CI
  with_security dated
  container
  want_exit 0
  want_says "curl https://deb.debian.org/debian-security/pool/updates/main/m/mingw-w64/mingw-sec_12.0.0-5%2Bdeb13u1_all.deb"
  want_says "held to its sha256, from https://deb.debian.org/debian-security"
  want_not_says "curl https://deb.debian.org/debian/pool/updates/"
  want_out container-id "sha256:feed linux/amd64, Debian's archive of 20260102T030405Z, its security archive of 20260203T040506Z, mingw.txt $(sum_of <"$CI/go-lib/mingw.txt")"

  servers 'the bytes of' '*//deb.debian.org/*'
  container
  want_exit 0
  want_says "from https://snapshot.debian.org/archive/debian-security/20260203T040506Z"
  want_says "from https://snapshot.debian.org/archive/debian/20260102T030405Z"
}
break_file=go-lib/mingw.sh
break_from='pool/updates/*) sites='
break_to='pool/nothing/*) sites='
