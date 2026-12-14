# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# go-lib's runner input moves the unit and race legs' Linux runner: split.sh plans the linux key on that
# runner, a label of any name, and no extra leg runs on ubuntu-latest. Unset, it is ubuntu-latest.
check() {
  stub_cmd go '
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m/eng example.com/m/cli ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt 'engine eng/...' 'rest ...'
  put eng/a_test.go 'package eng'
  put cli/a_test.go 'package cli'
  local in=(TEST=true 'DOMAINS=["engine","rest"]' UNIT=true 'SPLIT={"linux":{"by":"packages","parts":2}}')

  run go-lib/split.sh "${in[@]}" 'OS=["ubuntu-latest","windows-latest"]' RUNNER=linux-8core-arm64
  want_exit 0
  want_jq split 'keys == ["linux-8core-arm64"]' 'the linux plan on the runner input'
  want_jq split '.["linux-8core-arm64"].jobs | length == 2' 'two parts'

  run go-lib/split.sh "${in[@]}" 'OS=["windows-latest"]'
  want_exit 0
  want_jq split 'keys == ["ubuntu-latest"]' 'ubuntu-latest when the runner is unset'
}
break_file=go-lib/split.sh
break_from='linux=${RUNNER:-ubuntu-latest}'
break_to='linux=ubuntu-latest'
