# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The named call takes a whole package only while its packages and -run stay under one call's limit (PART_MAX,
# small here): ./c fits beside the shared ./b, ./a, with a long name, does not and runs with no -run.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":1,"packed":true,"pkgs":"./a ./b ./c","shares":[{"pkg":"./b","k":1,"of":1}]}]'

check() {
  # In bytes, each name with one for its bar or space: ./b takes 14 + 7, ./c 14 + 6, ./a 14 + 41.
  put tests "example.com/a TestLong$(printf '%032d' 0)" 'example.com/b TestB1' 'example.com/c TestC'
  stub_cmd go "$go_stub"
  job 1 PARTS=1 PART_MAX=60
  want_says 'part 1 of 1: 3 of the 3 listed tests'
  want_calls 1 'example.com/a' 'named: example.com/b example.com/c'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 1 jobs over 3 reached packages, 3 tests listed, 3 runs: 3 passed, 0 failed, 0 skipped'
}
break_file=go-lib/part.sh
# The break puts a package beside the named tests, however long the call.
break_from='| long) <= $max))'
break_to='| long) > 0))'
