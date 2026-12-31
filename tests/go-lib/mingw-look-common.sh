# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# mingw-look.sh over planted answers: a mingw.txt of three packages, and curl stubbed to serve what a case
# put in $stub/web. An answer that is not there is curl's failure. No case reaches the network.
old=sha256:$(printf '1%.0s' {1..64})
new=sha256:$(printf '2%.0s' {1..64})

planted() { # a copy of go-lib with this mingw.txt, and every answer "nothing newer"
  local sum
  sum=$(printf 'a%.0s' {1..64})
  mkdir -p "$work" "$stub/web"
  cp -R "$CI/go-lib" "$work/go-lib"
  CI=$work
  printf '%s\n' "image buildpack-deps:trixie@$old" 'snapshot 20260102T030405Z' \
    "package $sum pool/main/a/alpha/alpha_1.0-1_all.deb" \
    "package $sum pool/main/g/gcc-mingw/gcc-mingw_14.2.0-9+b1_amd64.deb" \
    "package $sum pool/main/g/gcc-mingw/g++-mingw_14.2.0-9_amd64.deb" >"$work/go-lib/mingw.txt"
  # dpkg is the runner's own: the versions are compared for real.
  stub_cmd curl 'web=$(dirname "$0")/web out=/dev/stdout url=
while [ "$#" -gt 0 ]; do
  case $1 in -o) out=$2; shift ;; https://*) url=$1 ;; esac
  shift
done
case $url in
*auth.docker.io/*) name=token ;;
*registry-1.docker.io/*) name=head ;;
*/trixie-security/*) name=security ;;
*/trixie-updates/*) name=updates ;;
*/dists/trixie/*) name=release ;;
*/DSA/list) name=dsa ;;
*) exit 3 ;;
esac
[ -f "$web/$name" ] || exit 22
cat "$web/$name" >"$out"'
  held release
  held updates
  # An older one in the security archive: not the same file, and no news.
  packages security 'alpha 0.9-1'
  : | xz >"$stub/web/updates"
  echo '{"token":"t"}' >"$stub/web/token"
  digest "$old"
  printf '%s\n' '[30 Dec 2026] DSA-9999-1 gcc-mingw - security update' '	{CVE-2026-1}' \
    '	[trixie] - gcc-mingw 28' >"$stub/web/dsa"
}

packages() { # $1 the index, $2... "<package> <version>"
  local index=$1 p v src
  shift
  for p in "$@"; do
    v=${p#* } p=${p% *} src=
    case $p in *-mingw) src='Source: gcc-mingw (27)' ;; esac
    case $p/$v in *-mingw/*deb13*) src='Source: gcc-mingw (28)' ;; esac
    printf 'Package: %s\n%sVersion: %s\nFilename: pool/x/%s_%s_%s.deb\n\n' \
      "$p" "${src:+$src$'\n'}" "$v" "$p" "${v#*:}" "$([ "$p" = alpha ] && echo all || echo amd64)"
  done | xz >"$stub/web/$index"
}

held() { packages "$1" 'alpha 1.0-1' 'gcc-mingw 14.2.0-9+b1' 'g++-mingw 14.2.0-9'; }

digest() { printf 'HTTP/2 200\r\ndocker-content-digest: %s\r\n\r\n' "$1" >"$stub/web/head"; }

look() { run go-lib/mingw-look.sh; }
