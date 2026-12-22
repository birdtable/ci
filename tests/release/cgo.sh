# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-cgo.sh: a cgo row's environment (CGO_ENABLED=1, GOFLAGS, CGO_CFLAGS with the checkout's path,
# CGO_LDFLAGS with its OS's flags, SOURCE_DATE_EPOCH) is written to GITHUB_ENV, and a tiny cgo program
# built with it in two folders is the same bytes twice. A row's engine-command that passes its own
# -ldflags loses GOFLAGS' -buildid= (go replaces the flag, never adds to it). The runner a row names
# is the one it must run on, and a target that is not an OS is refused. go-release.yml's own default for
# darwin adds no linker flag, -Wl,-no_uuid above all: macOS starts no program without LC_UUID.
# ENGINE_BUILD_ID, in GOFLAGS by go-release.yml's own default, is 64 hex digits on darwin and empty
# elsewhere: the same in two checkouts of one tree at two times, another for another tree, version, target
# or flag, and refused with no commit to read or no version. go-release.yml gives it guard's version.
default_of() { # $1 an input of go-release.yml -> its default, with its quotes
  INPUT="$1:" awk '/^      [a-z]/ { on = $1 == ENVIRON["INPUT"] } on && $1 == "default:" { sub(/^ *default: */, ""); print }' \
    "$CI/.github/workflows/go-release.yml"
}
commit_in() { # $1 folder, $2 its file's text, $3 the commit's time
  put "$1/f.txt" "$2"
  in_work git -C "$1" init -q
  in_work git -C "$1" add f.txt
  in_work env GIT_AUTHOR_NAME=ci GIT_AUTHOR_EMAIL=ci@example.com GIT_AUTHOR_DATE="$3 +0000" GIT_COMMITTER_NAME=ci \
    GIT_COMMITTER_EMAIL=ci@example.com GIT_COMMITTER_DATE="$3 +0000" git -C "$1" commit -q -m c
}
cgo_env() { # $@ NAME=value -> the file GITHUB_ENV names, written
  rm -f "$work/env"
  run go-lib/release-cgo.sh TARGET=linux_amd64 RUNNER_OS=Linux RUNNER_ARCH=X64 VERSION=1.2.3 WORKSPACE="$work/a" \
    "GOFLAGS_IN=$(default_of cgo-goflags)" 'CFLAGS_IN=-ffile-prefix-map=${WORKSPACE}=.' LDFLAGS_IN= \
    LDFLAGS_DARWIN= LDFLAGS_WINDOWS=-Wl,--no-insert-timestamp EPOCH_IN=1765000000 \
    GITHUB_ENV="$work/env" "$@"
}
mac_env() { cgo_env TARGET=darwin_arm64 RUNNER_OS=macOS RUNNER_ARCH=ARM64 "$@"; }
env_of() { grep "^$1=" "$work/env" | head -n 1 | cut -d= -f2-; }
cgo_build() { # $1 folder, $2... extra go build flags -> the binary's sha256, with the env of cgo_env
  local d=$1 e
  shift
  e=$(env_of CGO_CFLAGS)
  (cd "$work/$d" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" GOCACHE="$work/gocache" GOFLAGS="$(env_of GOFLAGS)" \
    CGO_ENABLED=1 CGO_CFLAGS="${e//"$work/a"/$work/$d}" CGO_LDFLAGS="$(env_of CGO_LDFLAGS)" \
    SOURCE_DATE_EPOCH="$(env_of SOURCE_DATE_EPOCH)" go build "$@" -o bin . >/dev/null 2>&1 && cat bin) | cksum
}
check() {
  stub_cmd getconf 'echo "glibc 2.35"'
  cgo_env
  want_exit 0
  want_says 'cgo: linux_amd64 links against glibc 2.35'
  want_summary 'cgo: linux_amd64 links against glibc 2.35'
  [ "$(env_of CGO_ENABLED)" = 1 ] || fail "CGO_ENABLED: got '$(env_of CGO_ENABLED)'"
  [ "$(env_of GOFLAGS)" = '-trimpath -ldflags=-buildid=' ] || fail "GOFLAGS: got '$(env_of GOFLAGS)'"
  [ "$(env_of CGO_CFLAGS)" = "-ffile-prefix-map=$work/a=." ] || fail "CGO_CFLAGS: got '$(env_of CGO_CFLAGS)'"
  [ -z "$(env_of CGO_LDFLAGS)" ] || fail "CGO_LDFLAGS on linux: got '$(env_of CGO_LDFLAGS)'"
  [ "$(env_of SOURCE_DATE_EPOCH)" = 1765000000 ] || fail "SOURCE_DATE_EPOCH: got '$(env_of SOURCE_DATE_EPOCH)'"
  grep -qx 'ENGINE_BUILD_ID=' "$work/env" || fail "ENGINE_BUILD_ID on linux is not set and empty: got '$(env_of ENGINE_BUILD_ID)'"

  # On darwin the build id is made from the tree, the target and the flags, and GOFLAGS holds it.
  mac_env
  want_exit 1
  want_says 'go-release: cgo: darwin_arm64: no ENGINE_BUILD_ID: the checkout has no commit to read the tree of'
  commit_in a x 1700000000
  commit_in longer/checkout x 1700009999
  commit_in other y 1700000000
  local id
  mac_env
  want_exit 0
  id=$(env_of ENGINE_BUILD_ID)
  [[ $id =~ ^[0-9a-f]{64}$ ]] || fail "ENGINE_BUILD_ID on darwin: got '$id'"
  [ "$(env_of GOFLAGS)" = "-trimpath -ldflags=-buildid=$id" ] || fail "darwin GOFLAGS: got '$(env_of GOFLAGS)'"
  mac_env WORKSPACE="$work/longer/checkout" EPOCH_IN=
  [ "$(env_of ENGINE_BUILD_ID)" = "$id" ] || fail "ENGINE_BUILD_ID: another checkout and time of the same tree changed it"
  local change
  for change in "WORKSPACE=$work/other" VERSION=1.2.3-rc.1 'GOFLAGS_IN=-trimpath' CFLAGS_IN=-O2 LDFLAGS_IN=-v LDFLAGS_DARWIN=-Wl,-dead_strip; do
    mac_env "$change"
    want_exit 0
    [[ $(env_of ENGINE_BUILD_ID) =~ ^[0-9a-f]{64}$ && $(env_of ENGINE_BUILD_ID) != "$id" ]] || fail "ENGINE_BUILD_ID: $change did not change it"
  done
  mac_env VERSION=
  want_exit 1
  want_says 'go-release: cgo: darwin_arm64: no ENGINE_BUILD_ID: no VERSION'
  grep -B 14 'go-lib/release-cgo.sh"$' "$CI/.github/workflows/go-release.yml" | grep -qxF '          VERSION: ${{ needs.guard.outputs.version }}' ||
    fail "go-release.yml does not give release-cgo.sh guard's version"
  mac_env TARGET=darwin_amd64 RUNNER_ARCH=X64
  [ "$(env_of ENGINE_BUILD_ID)" != "$id" ] || fail "ENGINE_BUILD_ID: another target did not change it"

  # A row that builds in engine-image gets the same flags, and the runner's libc is not read: the
  # image's is, by release-container.sh.
  cgo_env 'CONTAINER=buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18'
  want_exit 0
  want_not_says 'glibc'
  [ "$(env_of CGO_ENABLED)" = 1 ] || fail "container row CGO_ENABLED: got '$(env_of CGO_ENABLED)'"
  [ "$(env_of CGO_CFLAGS)" = "-ffile-prefix-map=$work/a=." ] || fail "container row CGO_CFLAGS: got '$(env_of CGO_CFLAGS)'"

  # Each OS's own linker flag, after the caller's: none on darwin by default, and a caller's own there.
  [ "$(default_of cgo-ldflags-darwin)" = "''" ] || fail "go-release.yml's cgo-ldflags-darwin: want the default '', got $(default_of cgo-ldflags-darwin)"
  mac_env
  want_exit 0
  [ -z "$(env_of CGO_LDFLAGS)" ] || fail "darwin CGO_LDFLAGS by default: got '$(env_of CGO_LDFLAGS)'"
  mac_env LDFLAGS_IN=-v LDFLAGS_DARWIN=-Wl,-dead_strip
  want_exit 0
  [ "$(env_of CGO_LDFLAGS)" = '-v -Wl,-dead_strip' ] || fail "darwin CGO_LDFLAGS: got '$(env_of CGO_LDFLAGS)'"
  want_not_says 'glibc'
  cgo_env TARGET=windows_amd64 RUNNER_OS=Windows
  want_exit 0
  [ "$(env_of CGO_LDFLAGS)" = '-Wl,--no-insert-timestamp' ] || fail "windows CGO_LDFLAGS: got '$(env_of CGO_LDFLAGS)'"
  [ "$(env_of GOFLAGS)" = '-trimpath -ldflags=-buildid=' ] || fail "windows GOFLAGS: got '$(env_of GOFLAGS)'"

  # With no source-date-epoch, the checkout's commit time: the tag's, or a dry run's main head.
  cgo_env EPOCH_IN=
  want_exit 0
  [ "$(env_of SOURCE_DATE_EPOCH)" = 1700000000 ] || fail "the commit's time: got '$(env_of SOURCE_DATE_EPOCH)'"

  # Refused: a runner that is not the target's, a target that is no OS, a newline in a flag.
  cgo_env TARGET=windows_amd64
  want_exit 1
  want_says 'go-release: cgo: windows_amd64: its runner is Linux, not Windows: a cgo row builds on the target'
  cgo_env TARGET=linux_arm64
  want_exit 1
  want_says 'its runner is X64, not ARM64: a cgo row builds on the target'"'"'s own architecture'
  cgo_env TARGET=linux_386
  want_exit 1
  want_says "the target's arch is not amd64 or arm64"
  # The MinGW a Windows runner lacks is installed at a pinned version, with its output in the log.
  grep -q 'choco install mingw --version="\$mingw_version" --no-progress -y 2>&1' "$CI/go-lib/release-cgo.sh" ||
    fail "release-cgo.sh does not install MinGW at a pinned version with its output kept"
  cgo_env TARGET=plan9_amd64
  want_exit 1
  want_says "the target's os is not linux, darwin or windows"
  cgo_env "CFLAGS_IN=-O2"$'\n'"-g"
  want_exit 1
  want_says 'CGO_CFLAGS holds a newline'
  cgo_env EPOCH_IN=soon
  want_exit 1
  want_says "SOURCE_DATE_EPOCH 'soon' is not seconds"

  # A real program, built in two folders: the same bytes. Skipped where go or a C compiler is absent.
  if ! { command -v go >/dev/null 2>&1 && command -v cc >/dev/null 2>&1; }; then
    echo "cgo: real build skipped: no go or no cc on this runner"
  else
    local d
    for d in a b; do
      put "$d/go.mod" 'module cgofix' 'go 1.21'
      put "$d/main.go" 'package main' '/*' 'static int add(int a, int b) { return a + b; }' '*/' 'import "C"' \
        'import "fmt"' 'var v = "x"' 'func main() { fmt.Println(C.add(2, 3), v) }'
    done
    stub_cmd getconf 'echo "glibc 2.35"'
    cgo_env TARGET=linux_amd64 RUNNER_OS=Linux LDFLAGS_IN= EPOCH_IN=1765000000
    [ "$(uname -s)" = Linux ] || mac_env
    want_exit 0
    in_work rm -rf a/.git
    local one two
    one=$(cgo_build a)
    two=$(cgo_build b)
    [ "$one" = "$two" ] || fail "the program built in two folders: $one, then $two"
    [ -n "$one" ] && [ "$one" != "4294967295 0" ] || fail "the program did not build"
    # engine-command's own -ldflags replaces GOFLAGS' one, so -buildid= is gone: a build id is back.
    # A Go build id is four 20-character parts of [A-Za-z0-9_-] joined by slashes. On Linux the external
    # linker's GNU note is read back by go tool buildid as raw bytes, which may hold a slash (0x2f) but never
    # this whole shape, so the test matches the whole shape and never a lone slash.
    local goid='^[A-Za-z0-9_-]{20}/[A-Za-z0-9_-]{20}/[A-Za-z0-9_-]{20}/[A-Za-z0-9_-]{20}$'
    id=$(cd "$work/a" && LC_ALL=C GOCACHE="$work/gocache" go tool buildid bin 2>/dev/null | LC_ALL=C tr -d '\0\n')
    ! [[ $id =~ $goid ]] || fail "built with GOFLAGS alone, the binary has a build id"
    cgo_build a -ldflags=-s >/dev/null
    id=$(cd "$work/a" && LC_ALL=C GOCACHE="$work/gocache" go tool buildid bin 2>/dev/null | LC_ALL=C tr -d '\0\n')
    [[ $id =~ $goid ]] ||
      fail "built with its own -ldflags, the binary has no build id: go no longer replaces GOFLAGS' -ldflags"
  fi
}
break_file=go-lib/release-cgo.sh
break_from='[ "${RUNNER_OS:-}" = "$want_runner" ] ||'
break_to='[ "${RUNNER_OS:-}" != "" ] ||'
