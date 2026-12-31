# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a package of the security archive with no security-snapshot is red before anything is
# asked for.
# shellcheck source=tests/release/windows-linux-security-common.sh
. "$suite_dir/windows-linux-security-common.sh"
check() {
  local CI=$CI
  with_security
  container
  want_exit 1
  want_says "names a package of the security archive and no security-snapshot"
  want_not_says "curl "
  want_not_says "docker run"
}
break_file=go-lib/mingw.sh
break_from='[ -n "$mingw_security_snapshot" ] || [['
break_to='true || [['
