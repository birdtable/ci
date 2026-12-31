# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-container.sh: a package of the security archive with another sha256 is red at once, and no container
# is started.
# shellcheck source=tests/release/windows-linux-security-common.sh
. "$suite_dir/windows-linux-security-common.sh"
check() {
  local CI=$CI
  with_security dated
  stub_cmd curl 'while [ "$#" -gt 1 ]; do [ "$1" != -o ] || to=$2; shift; done
echo "curl $1"
name=${1##*/}
case $1 in */debian-security/*) words="other bytes of" ;; *) words="the bytes of" ;; esac
echo "$words ${name//%2B/+}" >"$to"'
  container
  want_exit 1
  want_says "https://deb.debian.org/debian-security gave mingw-sec_12.0.0-5+deb13u1_all.deb with the sha256 "
  want_not_says "curl https://snapshot.debian.org"
  want_not_says "docker run"
}
break_file=go-lib/mingw.sh
break_from='[ "$(sha256_of "$file")" = "$sum" ] ||'
break_to='[ -s "$file" ] ||'
