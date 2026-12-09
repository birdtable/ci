# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# setup-go-lib reads the Go version from go.mod, from go.work where there is no go.mod, and from a
# file the caller named whatever else is there.
check() {
  put ws/go.work 'go 1.26.0'
  put mod/go.mod 'module m'
  put mod/go.work 'go 1.26.0'
  run actions/setup-go-lib/version-file.sh DIR=ws FILE=go.mod
  want_exit 0
  want_says 'the Go version is read from go.work'
  run actions/setup-go-lib/version-file.sh DIR=mod FILE=go.mod
  want_says 'the Go version is read from go.mod'
  run actions/setup-go-lib/version-file.sh DIR=ws FILE=.go-version
  want_says 'the Go version is read from .go-version'
}
break_file=actions/setup-go-lib/version-file.sh
break_from='  file=go.work'
break_to='  file=go.mod'
