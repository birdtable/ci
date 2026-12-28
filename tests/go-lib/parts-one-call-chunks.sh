# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A shared package's tests over one call's limit (PART_MAX, small here) run in two calls, and a whole package
# goes in neither when its names pick a test the other call runs: ./q holds a TestZ, which of ./b is in the
# second call, so ./q goes there and not in the first, which has room for it too. Each test runs once.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":1,"packed":true,"pkgs":"./b ./q","shares":[{"pkg":"./b","k":1,"of":1}]}]'

check() {
  local long
  long=$(printf '%032d' 0)
  put tests "example.com/b TestLong1_$long" "example.com/b TestLong2_$long" 'example.com/b TestZ' 'example.com/q TestZ'
  stub_cmd go "$go_stub"
  # In bytes, each name with one for its bar or space: the first call is 14 + 43, the second 14 + 43 + 6, and ./q
  # adds 14 + 6 to the first or 14 to the second.
  job 1 PARTS=1 PART_MAX=80
  want_says 'part 1 of 1: 4 of the 4 listed tests'
  want_calls 1 'named: example.com/b' 'named: example.com/b example.com/q'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 1 jobs over 2 reached packages, 4 tests listed, 4 runs: 4 passed, 0 failed, 0 skipped'
}
break_file=go-lib/part.sh
# The break keeps a call from the tests of another job alone, not from those of the package's other call.
break_from='skip: ($g | map(.test) - $c | set), n: length'
break_to='skip: ($rest | set), n: length'
