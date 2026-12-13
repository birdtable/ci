# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# module-live.sh fetch, with a real go, offline: the proxy is a folder of example.com/livefix v1.0.0
# and pkg.go.dev a folder too. The tag on the proxy whose page answers is green; a tag the proxy lacks,
# and a page that never answers, are each red, naming what failed. Needs go and zip.
fixture() { # the proxy folder and its module, in $work/proxy, and the page, in $work/site
  local v=$work/proxy/example.com/livefix/@v src=$work/src/example.com/livefix@v1.0.0
  rm -rf "$work/proxy" "$work/src" "$work/site" && mkdir -p "$v" "$src" "$work/site/example.com"
  printf 'module example.com/livefix\n\ngo 1.21\n' | tee "$src/go.mod" >"$v/v1.0.0.mod"
  printf 'package livefix\n' >"$src/livefix.go"
  (cd "$work/src" && zip -qrD "$v/v1.0.0.zip" example.com)
  printf '{"Version":"v1.0.0","Time":"2026-01-01T00:00:00Z"}\n' >"$v/v1.0.0.info"
  echo v1.0.0 >"$v/list"
  echo page >"$work/site/example.com/livefix@v1.0.0"
}
fetch() { # $@ NAME=value over the fixture's settings
  run go-lib/module-live.sh STEP=fetch MODULE=example.com/livefix TAG=v1.0.0 \
    "MODULE_LIVE_PROXY=file://$work/proxy" MODULE_LIVE_SUMDB=off "MODULE_LIVE_SITE=file://$work/site" \
    MODULE_LIVE_RETRIES=0 MODULE_LIVE_DELAY=0 "$@"
}
check() {
  if ! command -v go >/dev/null || ! command -v zip >/dev/null; then fail "go and zip are not on PATH"; return; fi
  fixture
  fetch
  want_exit 0
  want_summary "example.com/livefix@v1.0.0 is on file://$work/proxy, held to off"
  want_summary "file://$work/site answers for example.com/livefix@v1.0.0"

  fetch TAG=v1.0.1
  want_exit 1
  want_says 'fetch: go mod download example.com/livefix@v1.0.1 through'
  want_no_summary 'example.com/livefix@v1.0.1'

  rm "$work/site/example.com/livefix@v1.0.0"
  fetch
  want_exit 1
  want_says "fetch: file://$work/site/example.com/livefix@v1.0.0 did not answer after 0 retries"
}
break_file=go-lib/module-live.sh
break_from='"$site/$MODULE@$TAG" ||'
break_to='"$site/$MODULE@$TAG" || true ||'
