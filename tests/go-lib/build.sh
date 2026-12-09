# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# build-matrix: go vet and go build of the reached packages for one GOOS/GOARCH, cgo off; a target
# that is not GOOS/GOARCH is refused.
check() {
  stub_cmd go 'echo "go $* GOOS=$GOOS GOARCH=$GOARCH CGO_ENABLED=$CGO_ENABLED CI_TARGET=$CI_TARGET"'
  run go-lib/build.sh TARGET=windows/arm64 CI_PKGS=./a
  want_exit 0
  want_says 'go vet ./a GOOS=windows GOARCH=arm64 CGO_ENABLED=0 CI_TARGET=windows/arm64'
  want_says 'go build ./a GOOS=windows GOARCH=arm64 CGO_ENABLED=0'
  run go-lib/build.sh 'TARGET=windows'
  want_exit 1
  want_says "build-matrix: target 'windows' is not GOOS/GOARCH"
}
break_file=go-lib/build.sh
break_from='export GOOS=${TARGET%/*} GOARCH=${TARGET#*/}'
break_to='export GOOS=${TARGET#*/} GOARCH=${TARGET%/*}'
