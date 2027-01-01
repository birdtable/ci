# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a package of the main archive is never asked for in the security archive, when its own
# servers do not answer too.
# shellcheck source=tests/release/windows-linux-security-common.sh
. "$suite_dir/windows-linux-security-common.sh"
check() {
  local CI=$CI
  with_security dated
  servers 'the bytes of' '*'
  container
  want_exit 1
  want_says "curl https://snapshot.debian.org/archive/debian/20260102T030405Z/pool/main/"
  want_not_says "debian-security"
}
break_file=go-lib/mingw.sh
break_from='*) sites=(https://deb.debian.org/debian '
break_to='*) sites=(https://deb.debian.org/debian-security https://deb.debian.org/debian '
