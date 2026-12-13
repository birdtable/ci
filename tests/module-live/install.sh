# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# module-live.sh install, with a real go, offline: the proxy is a folder of example.com/livefix v1.0.0,
# in the layout go mod download leaves, and the checksum database is off. Each package of PACKAGES is
# installed at the tag from an empty home and its program is there: cmd/livefix as livefix, and
# cmd/tool/v2, whose last element is a major version, as tool. A tag the proxy lacks is red. Needs go
# and zip.
fixture() { # the proxy folder and its module, in $work/proxy
  local v=$work/proxy/example.com/livefix/@v src=$work/src/example.com/livefix@v1.0.0
  rm -rf "$work/proxy" "$work/src" && mkdir -p "$v" "$src/cmd/livefix" "$src/cmd/tool/v2"
  printf 'module example.com/livefix\n\ngo 1.21\n' | tee "$src/go.mod" >"$v/v1.0.0.mod"
  printf 'package main\n\nfunc main() {}\n' >"$src/cmd/tool/v2/main.go"
  printf 'package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("livefix v1.0.0") }\n' >"$src/cmd/livefix/main.go"
  mkdir -p "$src/cmd/stale" && printf 'package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("stale v1.0.0.1") }\n' >"$src/cmd/stale/main.go"
  (cd "$work/src" && zip -qrD "$v/v1.0.0.zip" example.com)
  printf '{"Version":"v1.0.0","Time":"2026-01-01T00:00:00Z"}\n' >"$v/v1.0.0.info"
  echo v1.0.0 >"$v/list"
}
install() { # $@ NAME=value over the fixture's settings
  run go-lib/module-live.sh STEP=install MODULE=example.com/livefix TAG=v1.0.0 \
    'PACKAGES=["example.com/livefix/cmd/livefix", "example.com/livefix/cmd/tool/v2"]' \
    "MODULE_LIVE_PROXY=file://$work/proxy" MODULE_LIVE_SUMDB=off "$@"
}
check() {
  if ! command -v go >/dev/null || ! command -v zip >/dev/null; then fail "go and zip are not on PATH"; return; fi
  fixture
  install
  want_exit 0
  want_summary 'installed example.com/livefix/cmd/livefix@v1.0.0 from an empty home, with no token'
  want_summary 'installed example.com/livefix/cmd/tool/v2@v1.0.0 from an empty home, with no token'

  install TAG=v1.0.1
  want_exit 1
  want_says 'install: go install example.com/livefix/cmd/livefix@v1.0.1 from an empty home'

  # VERSION_ARGS: a program that names the tag passes, and the tag it does not name is red
  install 'PACKAGES=["example.com/livefix/cmd/livefix"]' VERSION_ARGS=version
  want_exit 0
  want_summary 'livefix version names v1.0.0'
  # a program that says another version (v1.0.0.1 is not v1.0.0) is red at the tag check, not at go install
  install 'PACKAGES=["example.com/livefix/cmd/stale"]' VERSION_ARGS=version
  want_exit 1
  want_says "install: stale version says 'stale v1.0.0.1', which does not name v1.0.0"
}
break_file=go-lib/module-live.sh
break_from='      name=${rest##*/}'
break_to='      name=$name'
