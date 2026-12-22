# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An xcode- label is a macOS runner (is_macos), so split's macos key plans its legs, listed as GOOS darwin.
check() {
  stub_cmd go '
echo "$GOOS $*" >>"$GO_LOG"
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m/eng example.com/m/cli ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt 'engine eng/...' 'rest ...'
  put eng/a_test.go 'package eng'
  put cli/a_test.go 'package cli'
  run go-lib/split.sh TEST=true 'DOMAINS=["engine","rest"]' UNIT=true 'SPLIT={"macos":{"by":"packages","parts":2}}' \
    'OS=["ubuntu-latest","xcode-27"]' GO_LOG="$work/go.log"
  want_exit 0
  want_jq split 'keys == ["xcode-27"]' 'the macos plan on xcode-27'
  want_jq split '.["xcode-27"].jobs | length == 2' 'two parts'
  grep -qxF 'darwin list ./...' "$work/go.log" || fail "want the packages listed as GOOS darwin, got $(tr '\n' '|' <"$work/go.log")"
}
break_file=go-lib/split.sh
break_from='elif is_macos "$1"; then'
break_to='elif [[ $1 == macos-* ]]; then'
