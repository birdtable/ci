# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# setup-go-lib's tools built from source: a lock line that builds the same tool at the same version from another
# package is built anew, never taken from the first one's folder in the cache; and the first line still finds its own.
from() { # $1 the package, $2 what the tool on PATH must have been built from, $3 the go installs so far
  put tools.lock "mytool build $1@v1.0.0"
  run actions/setup-go-lib/tools.sh "LOCK=$work/tools.lock" "BIN=$work/bin" "BUILT=$work/built" \
    "GITHUB_PATH=$work/path" "GITHUB_ENV=$work/env" "CALLS=$work/calls"
  want_exit 0
  [ "$(cat "$work/bin/mytool")" = "$2@v1.0.0" ] || fail "$1: the tool on PATH was built from '$(cat "$work/bin/mytool")'"
  [ "$(grep -c '^go install' "$work/calls")" = "$3" ] || fail "$1: want $3 go installs so far, got: $(cat "$work/calls")"
}
check() {
  stub_cmd go 'case "$1" in
  env) case "$2" in GOOS) echo linux ;; GOARCH) echo amd64 ;; esac ;;
  install) echo "go install $2" >>"$CALLS"; mkdir -p "$GOBIN"; printf "%s" "$2" >"$GOBIN/mytool"; chmod +x "$GOBIN/mytool" ;;
esac'
  mkdir -p "$work"
  : >"$work/calls"
  from example.com/first/mytool example.com/first/mytool 1
  from example.com/fork/mytool example.com/fork/mytool 2
  from example.com/first/mytool example.com/first/mytool 2
}
break_file=actions/setup-go-lib/tools.sh
break_from='dir="$built/$name@$version-$(sha256 "$work/package" | cut -c1-16)"'
break_to='dir="$built/$name@$version"'
