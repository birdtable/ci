# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-modules.sh use, with a real go, offline. The modules job's copy of a private module is put
# into the module cache, and GITHUB_ENV names it GOPRIVATE, GONOPROXY and GONOSUMDB: a build that
# requires the copy's version reads it from the cache, held to go.sum; a build that requires a version
# the copy lacks fails on a git fetch (here a url rewrite to a folder that is not there) and never
# asks the proxy (here a port nothing listens on) or the checksum database. Needs go and zip.
gorun() { # $1 the version app requires; go build in a fresh app with GITHUB_ENV's settings
  rm -rf "$work/app" && mkdir -p "$work/app"
  printf 'module example.com/app\n\ngo 1.21\n\nrequire github.com/birdtable/corelib %s\n' "$1" >"$work/app/go.mod"
  printf 'package main\n\nimport "github.com/birdtable/corelib"\n\nfunc main() { corelib.Hello() }\n' >"$work/app/main.go"
  local envs=()
  while IFS= read -r l; do envs+=("$l"); done <"$work/env"
  status=0
  (cd "$work/app" && env -i PATH="$PATH" HOME="$work" GOENV=off GOTOOLCHAIN=local GOTELEMETRY=off GOWORK=off \
    GOCACHE="$work/gocache" GOMODCACHE="$work/gomod" GOFLAGS='-mod=mod -modcacherw' GOPROXY=http://127.0.0.1:9 \
    GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0=url.file:///nonexistent-birdtable/.insteadOf GIT_CONFIG_VALUE_0=https://github.com/ \
    "${envs[@]}" go build -o /dev/null .) >"$work/go.log" 2>&1 || status=$?
}
check() {
  if ! command -v go >/dev/null || ! command -v zip >/dev/null; then fail "go and zip are not on PATH"; return; fi
  # The copy: what go mod download leaves in cache/download for corelib v1.2.0.
  local v=$work/copy/github.com/birdtable/corelib/@v src=$work/src/github.com/birdtable/corelib@v1.2.0
  rm -rf "$work/copy" "$work/src" "$work/gomod" && mkdir -p "$v" "$src"
  printf 'module github.com/birdtable/corelib\n\ngo 1.21\n' | tee "$src/go.mod" >"$v/v1.2.0.mod"
  printf 'package corelib\n\nfunc Hello() {}\n' >"$src/corelib.go"
  (cd "$work/src" && zip -qrD "$v/v1.2.0.zip" github.com)
  printf '{"Version":"v1.2.0","Time":"2026-01-01T00:00:00Z"}\n' >"$v/v1.2.0.info"
  echo v1.2.0 >"$v/list"

  : >"$work/env"
  run go-lib/release-modules.sh STEP=use 'PRIVATE_MODULES=["corelib"]' OWNER=birdtable "MODULES=$work/copy" \
    "GITHUB_ENV=$work/env" "GOMODCACHE=$work/gomod" GOENV=off
  want_exit 0

  gorun v1.2.0
  [ "$status" = 0 ] || fail "go build of the copy's version: exit $status: $(tr '\n' '|' <"$work/go.log")"
  grep -qF 'github.com/birdtable/corelib v1.2.0 h1:' "$work/app/go.sum" 2>/dev/null || fail "go.sum does not hold the copy's zip"

  gorun v1.3.0
  [ "$status" != 0 ] || fail "go build of a version the copy lacks passed"
  ! grep -qF '127.0.0.1:9' "$work/go.log" || fail "a version the copy lacks was asked of the proxy: $(tr '\n' '|' <"$work/go.log")"
  ! grep -qF 'sum.golang.org' "$work/go.log" || fail "a version the copy lacks was asked of the checksum database"
  grep -qF 'nonexistent-birdtable' "$work/go.log" || fail "a version the copy lacks did not fail on git: $(tr '\n' '|' <"$work/go.log")"
}
break_file=go-lib/release-modules.sh
break_from='for v in GOPRIVATE GONOPROXY GONOSUMDB; do'
break_to='for v in GONOSUMDB; do'
