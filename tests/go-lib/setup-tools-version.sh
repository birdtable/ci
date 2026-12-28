# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# setup-go-lib's tools built from source: a build line names a full version. One that can come to mean another
# commit, or that go install would first have to look up, is red before anything is built.
build() { # $1 the version
  : >"$work/calls"
  put tools.lock "mytool build example.com/cmd/mytool@$1"
  run actions/setup-go-lib/tools.sh "LOCK=$work/tools.lock" "BIN=$work/bin" "BUILT=$work/built" \
    "GITHUB_PATH=$work/path" "GITHUB_ENV=$work/env" "CALLS=$work/calls"
}
check() {
  stub_cmd go 'case "$1" in
  env) case "$2" in GOOS) echo linux ;; GOARCH) echo amd64 ;; esac ;;
  install) echo "go install $2" >>"$CALLS"; mkdir -p "$GOBIN"; : >"$GOBIN/mytool"; chmod +x "$GOBIN/mytool" ;;
esac'
  mkdir -p "$work"
  local v
  for v in v1.9.0 v2.0.0+incompatible v1.0.0-rc.1 v0.0.0-20261113113407-e3970619a1a4; do
    build "$v"
    want_exit 0
    [ -s "$work/calls" ] || fail "$v: want it built"
  done
  for v in latest upgrade patch main v1 v1.9 1.9.0 v1.9.0x v01.9.0 '>=v1.9.0' e3970619a1a4; do
    build "$v"
    want_exit 1
    want_says "tools.lock:1: example.com/cmd/mytool@$v has no fixed version"
    [ ! -s "$work/calls" ] || fail "$v: want nothing built, got: $(cat "$work/calls")"
  done
}
break_file=actions/setup-go-lib/tools.sh
break_from='if ! [[ $version =~ $fixed ]]; then red'
break_to='if false; then red'
