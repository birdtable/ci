#!/usr/bin/env bash
# content/tools.sh: fetches the tools content.yml runs into <dir>/bin, each refused unless it is the
# pin below. content.yml and standard-test's content job both fetch through this file, so the two
# never run different tools.
#
#   bash content/tools.sh <dir> <tool>...     tools: lychee, gitleaks, hatch
#
# gitleaks also writes <dir>/gitleaks-base.toml, the rules content/secrets.sh scans with: gitleaks's
# own config/gitleaks.toml at the pinned tag, refused unless its sha256 is GITLEAKS_RULES_SHA256,
# less every allowance by path, and with one of ours for a whole Go checksum line in a Go checksum file
# (gitleaks-base.awk, gosum-allowance.toml). It is fetched, not kept here, as the file holds
# lines a scan of this repository's text would take for a home folder and a key. Moving the gitleaks
# pin moves this one: take the new tag's config/gitleaks.toml's sha256. It moves tools/gitleaks.mod and
# tools/gitleaks.sum too, the module pin hatch leak builds its gitleaks from at a push of this repository:
# take both from the hatch release that pins the new version. The content suite is red when they differ.
#
# lychee and gitleaks are release archives, refused unless their sha256 is the pinned one. To move
# one, take the linux x86_64 archive's line from the new release's checksums (lychee publishes a
# .sha256 file beside each archive; gitleaks a gitleaks_<version>_checksums.txt). hatch has no
# release binary: it is built from its module at the pinned version with a Go that is itself a
# pinned archive, and refused unless go mod download reports the pinned go.sum hash. hatch
# v0.28.1's secrets --range reads what each commit of the range adds to files, a file renamed in it
# whole, and each commit's own text: its message, its author and its other headers. It is red on a
# path holding gitleaks.toml that the range adds or changes, on an [extend] path in the rules, on a
# commit that holds a NUL byte, and when gitleaks did not read every commit's text. Two things it lets by
# are held by secrets.sh: a file past its size cap, for which the cap is set to none, and a root
# .gitleaks.toml in the range when --config names the rules, as secrets.sh always does. To move hatch, read
# its changelog for both kinds: what is newly red, and what is no longer. lychee and gitleaks are Linux
# x86_64 only, as content.yml runs on ubuntu-latest; Go is pinned for linux/amd64 and darwin/arm64,
# so hatch builds on a Mac too, and the content suite tests its refusal there.
set -euo pipefail

LYCHEE_VERSION=0.24.2
LYCHEE_SHA256=1f4e0ef7f6554a6ed33dd7ac144fb2e1bbed98598e7af973042fc5cd43951c9a
GITLEAKS_VERSION=8.30.1
GITLEAKS_SHA256=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
GITLEAKS_RULES_SHA256=e163e53b9e7e8a8511e77271e2b323ed057759542a6d988258afe3a1fa329caf
GO_VERSION=1.27.5
GO_SHA256_LINUX_AMD64=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
GO_SHA256_DARWIN_ARM64=fc3e42ad253316ca380b8c79650e5949a2070035240bcba14020400eef19d2b0
HATCH_VERSION=v0.28.1
HATCH_SUM=h1:E1ohzY1O8SHKTkIBVc2YFugL6AhJtVdXdeqRyjJABd4=

refuse() {
	echo "::error title=content::tools.sh: $1"
	exit 1
}

[ "$#" -ge 2 ] || refuse "usage: tools.sh <dir> <tool>..."
dir=$1
shift
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$dir/bin"
dir=$(cd "$dir" && pwd)
cd "$dir"

# sha256 <file>: its sha256, by sha256sum on Linux and shasum on macOS.
sha256() {
	if command -v sha256sum >/dev/null; then sha256sum -- "$1"; else shasum -a 256 -- "$1"; fi | awk '{ print $1 }'
}

# fetch <url> <sha256> <file>: the download, refused unless its sha256 is the pin.
fetch() {
	local got
	curl -fsSL --retry 3 --retry-all-errors -o "$3" "$1"
	got=$(sha256 "$3")
	[ "$got" = "$2" ] || refuse "$3 is sha256 $got, not the pinned $2"
	echo "$3: sha256 $got, the pin"
}

for tool in "$@"; do
	case $tool in
	lychee)
		fetch "https://github.com/lycheeverse/lychee/releases/download/lychee-v${LYCHEE_VERSION}/lychee-x86_64-unknown-linux-gnu.tar.gz" \
			"$LYCHEE_SHA256" lychee.tar.gz
		tar -xzf lychee.tar.gz --strip-components=1 -C bin lychee-x86_64-unknown-linux-gnu/lychee
		bin/lychee --version
		;;
	gitleaks)
		fetch "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz" \
			"$GITLEAKS_SHA256" gitleaks.tar.gz
		tar -xzf gitleaks.tar.gz -C bin gitleaks
		bin/gitleaks version
		fetch "https://raw.githubusercontent.com/gitleaks/gitleaks/v${GITLEAKS_VERSION}/config/gitleaks.toml" \
			"$GITLEAKS_RULES_SHA256" gitleaks-default.toml
		awk -f "$here/gitleaks-base.awk" "$here/gosum-allowance.toml" gitleaks-default.toml >gitleaks-base.toml ||
			refuse "gitleaks-base.toml could not be written from gitleaks's own config: the reason is above"
		# The rules are all there, and no paths list is left outside a comment but the checksum line's, by its exact text.
		[ "$(grep -c '^\[\[rules\]\]$' gitleaks-base.toml)" = "$(grep -c '^\[\[rules\]\]$' gitleaks-default.toml)" ] ||
			refuse "gitleaks-base.toml lost rules gitleaks's own config holds"
		awk -f "$here/gitleaks-base-check.awk" "$here/gosum-allowance.toml" gitleaks-base.toml ||
			refuse "gitleaks-base.toml does not hold the checksum line's allowance by path and no other: the reason is above"
		echo "gitleaks-base.toml: gitleaks v$GITLEAKS_VERSION's own rules, less every allowance by path, with one for a whole Go checksum line in a Go checksum file"
		;;
	hatch)
		case $(uname -s)/$(uname -m) in
		Linux/x86_64) go_os=linux-amd64 go_sum=$GO_SHA256_LINUX_AMD64 ;;
		Darwin/arm64) go_os=darwin-arm64 go_sum=$GO_SHA256_DARWIN_ARM64 ;;
		*) refuse "no Go is pinned for $(uname -s)/$(uname -m): linux/amd64 and darwin/arm64 are" ;;
		esac
		fetch "https://go.dev/dl/go${GO_VERSION}.${go_os}.tar.gz" "$go_sum" go.tar.gz
		tar -xzf go.tar.gz
		mkdir -p mod
		got=$(cd mod && GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOWORK=off "$dir/go/bin/go" mod download -json "github.com/birdtable/hatch@$HATCH_VERSION" | jq -r .Sum)
		[ "$got" = "$HATCH_SUM" ] || refuse "hatch $HATCH_VERSION downloads as $got, not the pinned $HATCH_SUM"
		(cd mod && GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOWORK=off GOBIN="$dir/bin" CGO_ENABLED=0 \
			"$dir/go/bin/go" install "github.com/birdtable/hatch/cmd/hatch@$HATCH_VERSION")
		# hatch has no version command, so it is held to having been built; the secrets step runs it.
		[ -x bin/hatch ] || refuse "hatch was not built"
		echo "hatch $HATCH_VERSION ($HATCH_SUM)"
		;;
	*) refuse "no tool named '$tool': lychee, gitleaks or hatch" ;;
	esac
done
