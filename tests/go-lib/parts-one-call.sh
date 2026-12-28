# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A packed job whose whole packages and named tests fit in one call makes one go test call: ./a, whole, and
# ./none, with no test file, run beside job 1's share of ./b, their tests named with its own. Each test runs
# once, a TestSame that ./a and ./b both hold too. (go-lib made two calls of it, one after another.)
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b ./none","shares":[{"pkg":"./b","k":1,"of":2}]},
{"runner":"macos-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2}]}]'

check() {
  # By the hash, TestSame and TestB1 of ./b are share 1, TestB2 share 2.
  put tests 'example.com/a TestSame' 'example.com/a TestA' 'example.com/a ExampleA' 'example.com/a FuzzA' \
    'example.com/b TestSame' 'example.com/b TestB1' 'example.com/b TestB2' 'example.com/none -'
  stub_cmd go "$go_stub"
  job 1
  want_says 'part 1 of 2: 6 of the 7 listed tests'
  want_calls 1 'named: example.com/a example.com/b example.com/none'
  job 2
  want_calls 2 'named: example.com/b'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 2 jobs over 3 reached packages, 7 tests listed, 7 runs: 7 passed, 0 failed, 0 skipped'
}
break_file=go-lib/part.sh
# The break puts no whole package beside named tests: two calls again.
break_from='| reduce ($wholes - $unsure)[] as $p (.;'
break_to='| reduce ([])[] as $p (.;'
