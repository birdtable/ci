# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh: a newer package in the release or its updates is red, with both versions, by Debian's order
# and never as text: 14.2.0-19 is newer than 14.2.0-9.
# shellcheck source=tests/go-lib/mingw-look-common.sh
. "$suite_dir/mingw-look-common.sh"
check() {
  local CI=$CI
  planted
  packages release 'alpha 1.0-1' 'gcc-mingw 14.2.0-19' 'g++-mingw 14.2.0-9'
  packages updates 'alpha 1:0.1-1'
  look
  want_exit 1
  want_says "newer in Debian 13's release: gcc-mingw 14.2.0-9+b1 -> 14.2.0-19 (no Debian advisory names it)"
  want_says "newer in Debian 13's updates: alpha 1.0-1 -> 1:0.1-1"
  want_summary "newer in Debian 13's release: gcc-mingw"
  want_not_says "g++-mingw 14.2.0-9 ->"

  # A release that lists a package no more does not say that nothing is newer.
  packages release 'alpha 1.0-1' 'gcc-mingw 14.2.0-9+b1'
  held updates
  look
  want_exit 1
  want_says "it lists no g++-mingw"
}
break_file=go-lib/mingw-look.sh
break_from='dpkg --compare-versions "$1" gt "$2" || status=$?'
break_to='[[ $1 > $2 ]] || status=$?'
