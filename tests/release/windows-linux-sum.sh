# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a package with another sha256 than mingw.txt's is red at once, asks no other server,
# and no container is started.
# shellcheck source=tests/release/windows-linux-common.sh
. "$suite_dir/windows-linux-common.sh"
check() {
  local CI=$CI
  windows_linux
  servers 'other bytes of' none
  container
  want_exit 1
  want_says "https://deb.debian.org/debian gave gcc-mingw_14.2.0-19+27_amd64.deb with the sha256 "
  want_says "which go-lib/mingw.txt holds it to: nothing is installed"
  want_not_says "curl https://snapshot.debian.org"
  want_not_says "docker run"
  want_not_says "dpkg -i"
}
break_file=go-lib/mingw.sh
break_from='[ "$(sha256_of "$file")" = "$sum" ] ||'
break_to='[ -s "$file" ] ||'
