# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: what deb.debian.org does not give is taken from snapshot.debian.org at mingw.txt's
# date; with neither, three rounds and it is red, naming the package, with no container started.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI asked
  windows_linux
  servers 'the bytes of' '*//deb.debian.org/*'
  container
  want_exit 0
  want_says "from https://snapshot.debian.org/archive/debian/20260102T030405Z"

  servers 'the bytes of' '*'
  container
  want_exit 1
  want_says "neither deb.debian.org nor snapshot.debian.org gave pool/main/m/mingw-w64/gcc-mingw_14.2.0-19+27_amd64.deb"
  asked=$(grep -c '^curl ' "$out_dir/log") || true
  [ "$asked" = 6 ] || fail "asked $asked times, not 6"
  want_not_says "docker run"
}
break_file=go-lib/mingw.sh
break_from='[ -n "$got" ] ||'
break_to='true ||'
