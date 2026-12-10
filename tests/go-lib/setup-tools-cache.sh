# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# setup-go-lib's tools: a tool tools.lock builds from source is built once into the folder the cache keeps,
# and a later run with the same line takes it from there; a new version in the lock is built anew. A download
# whose sha256 is not the lock's is refused, and no tool of it is put on PATH. The cache key holds tools.lock,
# so a changed pin is a new entry.
installs() { grep -c '^go install' "$work/calls" || true; }
check() {
  local env=("LOCK=$work/tools.lock" "BIN=$work/bin" "BUILT=$work/built" "RED_FILE=$work/red" "GITHUB_PATH=$work/path" "GITHUB_ENV=$work/env" "CALLS=$work/calls")
  stub_cmd go 'case "$1" in
  env) case "$2" in GOOS) echo linux ;; GOARCH) echo amd64 ;; esac ;;
  install) echo "go install $2" >>"$CALLS"; n=${2##*/}; n=${n%@*}; mkdir -p "$GOBIN"; : >"$GOBIN/$n"; chmod +x "$GOBIN/$n" ;;
esac'
  stub_cmd curl 'out=; while [ "$#" -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done; echo tool >"$out"'
  put tools.lock 'mytool build example.com/cmd/mytool@v1.0.0'
  : >"$work/calls"
  run actions/setup-go-lib/tools.sh "${env[@]}"
  want_exit 0
  [ "$(installs)" = 1 ] || fail "first run: want one go install, got '$(installs)'"
  [ -x "$work/bin/mytool" ] || fail "first run: want mytool in the tools folder"
  run actions/setup-go-lib/tools.sh "${env[@]}"
  want_exit 0
  want_says 'mytool v1.0.0: from the cache'
  [ "$(installs)" = 1 ] || fail "second run, the lock as it was: want the cached build, got '$(installs)' installs"
  put tools.lock 'mytool build example.com/cmd/mytool@v1.1.0'
  run actions/setup-go-lib/tools.sh "${env[@]}"
  want_exit 0
  [ "$(installs)" = 2 ] || fail "a new version in the lock: want a new build, got '$(installs)' installs"
  put tools.lock "mytool linux amd64 $(printf '0%.0s' {1..64}) https://example.com/mytool"
  run actions/setup-go-lib/tools.sh "${env[@]}" "BIN=$work/bin2"
  want_exit 1
  want_says 'and the lock says 0000000000000000000000000000000000000000000000000000000000000000'
  [ ! -e "$work/bin2/mytool" ] || fail "a refused download: want no tool on PATH"
}
break_file=actions/setup-go-lib/tools.sh
break_from='if [ "$have" != "$want" ]; then red'
break_to='if false; then red'
