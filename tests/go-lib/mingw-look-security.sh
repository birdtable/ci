# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: a newer package in the security archive alone is red, with Debian's advisory.
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local CI=$CI
  planted
  packages security 'g++-mingw 14.2.0-9+deb13u1'
  look
  want_exit 1
  want_says "newer in Debian 13's security archive: g++-mingw 14.2.0-9 -> 14.2.0-9+deb13u1"
  # The advisory names the source package at its own version.
  want_says "https://security-tracker.debian.org/tracker/DSA-9999-1"

  rm "$stub/web/dsa"
  look
  want_exit 1
  want_says "14.2.0-9+deb13u1 (Debian's list of advisories could not be read)"
}
break_file=go-lib/mingw-look.sh
break_from='suite security "'
break_to=': "'
