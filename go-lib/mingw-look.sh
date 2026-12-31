#!/usr/bin/env bash
# Whether Debian, or the image's tag, has something newer than go-lib/mingw.txt, which alone names what is
# held. .github/workflows/mingw-look.yml runs it each week and by hand. Its page: docs/go-release.md,
# "A Windows row built on Linux".
#
# It asks three things: has Debian 13 (the release, with trixie-updates) a newer version of a package, has
# the security archive one, and does the image's tag have another digest. Each answer that is yes is a red
# line, and so is each that could not be had or read. It changes nothing.
#
# A plain HTTPS answer is enough: nothing is installed by what this reads. A renewal of mingw.txt goes by
# Debian's signature, as that file says. Needs curl, xz, jq and dpkg.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/lib.sh
. "$here/lib.sh"
# shellcheck source=go-lib/mingw.sh
. "$here/mingw.sh"

say() { # a red line, in the log and the summary
  echo "::error title=mingw-look::$*"
  summary "$*"
  failed=1
}
refuse() {
  say "$*"
  exit 1
}

get() { # $1 the file to write, $2 the address, $3... curl's other arguments
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 10 --max-time 120 --retry 2 \
    -o "$1" "${@:3}" "$2"
}

mingw_read
command -v dpkg >/dev/null 2>&1 || refuse "no dpkg, to compare versions with"
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT

names=() pins=() files=()
for entry in "${mingw_packages[@]}"; do
  file=${entry##*/}
  rest=${file#*_}
  names+=("${file%%_*}") pins+=("${rest%_*}") files+=("$file")
done

# An index is read into "<package> <version> <source> <source's version> <file>", for mingw.txt's alone.
index() { # $1 its key, $2 what it is, $3 its address
  if ! get "$tmp/$1.xz" "$3"; then
    say "$2: no answer from $3"
    return 1
  fi
  if ! xz -dc "$tmp/$1.xz" >"$tmp/$1.all" 2>/dev/null; then
    say "$2: the answer of $3 is no xz file, so it cannot be read"
    return 1
  fi
  # trixie-updates is empty between a point release and its first update.
  if ! { [ "$1" = updates ] && [ ! -s "$tmp/$1.all" ]; } && ! grep -q '^Package: ' "$tmp/$1.all"; then
    say "$2: the answer of $3 is no package index, so it cannot be read"
    return 1
  fi
  awk -v want=" ${names[*]} " '
  function end(  s, sv, n) {
    if (p != "" && index(want, " " p " ")) {
      s = src == "" ? p : src
      sv = srcv
      if (sv == "") { sv = v; sub(/\+b[0-9]+$/, "", sv) }
      n = split(f, part, "/")
      print p, (v == "" ? "?" : v), s, (sv == "" ? "?" : sv), (n ? part[n] : "?")
    }
    p = v = src = srcv = f = ""
  }
  /^$/ { end(); next }
  /^Package: / { p = $2 }
  /^Version: / { v = $2 }
  /^Source: / { src = $2; srcv = $3; gsub(/[()]/, "", srcv) }
  /^Filename: / { f = $2 }
  END { end() }
  ' "$tmp/$1.all" >"$tmp/$1.found"
}

newer_than() { # $1 a version, $2 the one held: by Debian's order, never as text
  local status=0
  dpkg --compare-versions "$1" gt "$2" || status=$?
  [ "$status" -le 1 ] || say "dpkg cannot compare $1 with $2"
  [ "$status" = 0 ]
}

# notice prints the Debian security advisory that names a source package at a version, if one does.
notice() { # $1 the source package, $2 its version
  local id
  if [ ! -f "$tmp/dsa" ]; then
    if ! get "$tmp/dsa.part" https://salsa.debian.org/security-tracker-team/security-tracker/raw/master/data/DSA/list ||
      ! grep -q '^\[.*\] DSA-' "$tmp/dsa.part"; then
      echo "Debian's list of advisories could not be read"
      return
    fi
    mv "$tmp/dsa.part" "$tmp/dsa"
  fi
  id=$(awk -v s="$1" -v v="$2" '
    /^\[/ { id = ""; for (i = 1; i <= NF; i++) if ($i ~ /^DSA-/) { id = $i; break } }
    $1 == "[trixie]" && $3 == s && $4 == v && id != "" { print id; exit }
  ' "$tmp/dsa")
  if [ -n "$id" ]; then
    echo "https://security-tracker.debian.org/tracker/$id"
  else
    echo "no Debian advisory names it"
  fi
}

suite() { # $1 its key, $2 what it is, $3 its address
  index "$1" "$2" "$3" || return 0
  local i name version source sourcever file seen
  for i in "${!names[@]}"; do
    seen=
    while read -r name version source sourcever file; do
      [ "$name" = "${names[$i]}" ] || continue
      if ! [[ $version =~ ^([0-9]+:)?[0-9][A-Za-z0-9.+~-]*$ ]]; then
        say "$2: the version of $name, '$version', cannot be read"
        seen=unread
        continue
      fi
      seen="$seen $version"
      # The file held is no news, whatever epoch its version has, which a file's name leaves out.
      [ "$file" != "${files[$i]}" ] || continue
      if newer_than "$version" "${pins[$i]}"; then
        say "newer in $2: $name ${pins[$i]} -> $version ($(notice "$source" "$sourcever"))"
      fi
    done <"$tmp/$1.found"
    [ -n "$seen" ] || [ "$1" != release ] || say "$2: it lists no ${names[$i]}, so whether it has a newer one is not known"
    echo "mingw-look: ${names[$i]}, held at ${pins[$i]}: $2 has${seen:- none}"
  done
}

image() {
  local repo tag held=${mingw_image##*@} token now
  repo=library/${mingw_image%%:*}
  tag=${mingw_image#*:}
  tag=${tag%@*}
  if ! get "$tmp/token" "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$repo:pull" ||
    ! token=$(jq -er .token "$tmp/token") ||
    ! get "$tmp/head" "https://registry-1.docker.io/v2/$repo/manifests/$tag" -I -H "Authorization: Bearer $token" \
      -H 'Accept: application/vnd.oci.image.index.v1+json' \
      -H 'Accept: application/vnd.docker.distribution.manifest.list.v2+json'; then
    say "the image ${mingw_image%@*}: no answer from Docker's registry"
    return
  fi
  now=$(tr -d '\r' <"$tmp/head" | awk 'tolower($1) == "docker-content-digest:" { d = $2 } END { print d }')
  if ! [[ $now =~ ^sha256:[0-9a-f]{64}$ ]]; then
    say "the image ${mingw_image%@*}: the registry's answer has no digest that can be read"
  elif [ "$now" != "$held" ]; then
    say "newer image: ${mingw_image%@*} $held -> $now"
  else
    echo "mingw-look: the image ${mingw_image%@*} is still $held"
  fi
}

suite release "Debian 13's release" https://deb.debian.org/debian/dists/trixie/main/binary-amd64/Packages.xz
suite updates "Debian 13's updates" https://deb.debian.org/debian/dists/trixie-updates/main/binary-amd64/Packages.xz
suite security "Debian 13's security archive" https://security.debian.org/debian-security/dists/trixie-security/main/binary-amd64/Packages.xz
image

[ "$failed" = 0 ] && summary "Nothing newer than go-lib/mingw.txt: its ${#names[@]} packages and its image."
exit "$failed"
