#!/usr/bin/env bash
# content/tools.sh: fetches the tools content.yml runs into <dir>/bin, each refused unless it is the
# pin below. content.yml and standard-test's content job both fetch through this file, so the two
# never run different tools.
#
#   bash content/tools.sh <dir> <tool>...     tools: lychee, gitleaks, hatch
#
# lychee and gitleaks are release archives, refused unless their sha256 is the pinned one. To move
# one, take the linux x86_64 archive's line from the new release's checksums (lychee publishes a
# .sha256 file beside each archive; gitleaks a gitleaks_<version>_checksums.txt). hatch has no
# release binary: it is built from its module at the pinned version with a Go that is itself a
# pinned archive, and refused unless go mod download reports the pinned go.sum hash. hatch v0.19.2
# is newer than the v0.15.0 rulebook's own CI ran: it refuses all that v0.15.0 refuses, and is red
# besides on a range that changes the file --config names, on an [extend] path in the rules, and
# past 1 GiB of patch. Its pass for a config in the tree's root that a --config names never
# applies here: secrets.sh passes the rules from outside the tree. From v0.19.2 it reads a file
# renamed in the range whole, under its new name (a pure rename had shown no line), and no longer
# refuses a path holding gitleaks.toml that a change only deletes or renames away. lychee and gitleaks are Linux
# x86_64 only, as content.yml runs on ubuntu-latest; Go is pinned for linux/amd64 and darwin/arm64,
# so hatch builds on a Mac too, and the content suite tests its refusal there.
set -euo pipefail

LYCHEE_VERSION=0.24.2
LYCHEE_SHA256=1f4e0ef7f6554a6ed33dd7ac144fb2e1bbed98598e7af973042fc5cd43951c9a
GITLEAKS_VERSION=8.30.1
GITLEAKS_SHA256=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
GO_VERSION=1.27.5
GO_SHA256_LINUX_AMD64=174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91
GO_SHA256_DARWIN_ARM64=fc3e42ad253316ca380b8c79650e5949a2070035240bcba14020400eef19d2b0
HATCH_VERSION=v0.19.2
HATCH_SUM=h1:OGoYHW6y0DhCYZwqMhOVkvFLeBMKbuxqxkNX3oh2HMA=

refuse() {
	echo "::error title=content::tools.sh: $1"
	exit 1
}

[ "$#" -ge 2 ] || refuse "usage: tools.sh <dir> <tool>..."
dir=$1
shift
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
	curl -fsSL --retry 3 -o "$3" "$1"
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
