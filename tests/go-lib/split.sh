# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# split.sh plans a system's jobs from its basis: packages packs every reached package into parts by count,
# size by test bytes, sharing a package heavier than a job's share; folders gives each group its packages
# and the rest to rest; domains groups the listed domains. A system with no key, or no split, has no plan.
check() {
  stub_cmd go '
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m/eng example.com/m/eng/sub example.com/m/cli example.com/m/gate example.com/m/kern ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt 'engine eng/...' 'cli cli/...' 'gate gate/...' 'rest ...'
  put eng/a_test.go 'package eng'
  put eng/sub/a_test.go 'package sub'
  put cli/a_test.go 'package cli'
  put kern/a_test.go 'package kern'
  put gate/a_test.go "$(printf 'package gate // %0400d' 0)"
  local in=(TEST=true 'DOMAINS=["engine","cli","gate","rest"]' 'OS=["ubuntu-latest","macos-latest"]' UNIT=true)

  run go-lib/split.sh "${in[@]}" 'SPLIT={"macos":{"by":"packages","parts":2}}'
  want_exit 0
  want_jq split 'keys == ["macos-latest"]' 'a plan for macOS alone'
  want_jq split '.["macos-latest"].jobs | map(.pkgs | split(" ") | length) | sort == [2,3]' 'five packages in two jobs'
  want_jq split '[.["macos-latest"].jobs[].pkgs | split(" ")[]] | sort == ["./cli","./eng","./eng/sub","./gate","./kern"]' 'each package once'
  want_jq reached '.["macos-latest"] == ["./cli","./eng","./eng/sub","./gate","./kern"]' 'the reached packages'

  run go-lib/split.sh "${in[@]}" 'SPLIT={"macos":{"by":"size","parts":3}}'
  want_exit 0
  want_jq split '[.["macos-latest"].jobs[].shares[] | select(.pkg == "./gate") | .k] | sort == [1,2,3]' './gate in three shares'
  want_jq split '.["macos-latest"].jobs | all(.packed and .parts == 3)' 'three packed jobs'

  run go-lib/split.sh "${in[@]}" 'SPLIT={"*":{"by":"folders","groups":{"e":["eng/..."]}}}'
  want_exit 0
  want_jq split '.["macos-latest"].jobs | map([.domain, .pkgs]) == [["e","./eng ./eng/sub"],["rest","./cli ./gate ./kern"]]' 'e, then rest'

  run go-lib/split.sh "${in[@]}" 'SPLIT={"linux":{"by":"domains","jobs":{"big":["engine","gate"]}}}'
  want_exit 0
  want_jq split '.["ubuntu-latest"].jobs | map(.domain) == ["big","cli","rest"]' 'big, then the domains no job lists'

  run go-lib/split.sh "${in[@]}" 'SPLIT={"windows":{"by":"packages","parts":2}}'
  want_exit 0
  want_out split '{}'
  run go-lib/split.sh "${in[@]}" SPLIT=
  want_exit 0
  want_out split '{}'
}
break_file=go-lib/split.sh
break_from='| [$items[] | if $share and $n > 1 and $total > 0 and .w > $t'
break_to='| [$items[] | if $share and $n > 1 and $total > 0 and .w > $total'
