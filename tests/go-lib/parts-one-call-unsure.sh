# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A whole package go test -list did not surely give all the tests of runs with no -run, so that a test it did
# not list still runs and the parts check says so: ./d prints a word before its test's name, or lists nothing
# though it has a test file. Named by what was listed, the test would run nowhere and the check stay green.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b ./d","shares":[{"pkg":"./b","k":1,"of":2}]},
{"runner":"macos-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2}]}]'

unsure() { # $1 the line ./d's TestHidden is listed as
  job 1 'HIDE=example.com/d TestHidden' "SHOWN=$1"
  want_calls 1 'example.com/d' 'named: example.com/a example.com/b'
  job 2
  judge
  want_exit 1
  want_says 'ran and was not listed (1): example.com/d TestHidden'
}

check() {
  # By the hash, TestB1 of ./b is share 1, TestB2 share 2.
  put tests 'example.com/a TestA' 'example.com/b TestB1' 'example.com/b TestB2' 'example.com/d TestD' 'example.com/d TestHidden'
  stub_cmd go "$go_stub"
  unsure 'readyTestHidden'
  put tests 'example.com/a TestA' 'example.com/b TestB1' 'example.com/b TestB2' 'example.com/d TestHidden'
  unsure 'ok  \texample.com/d\t0.1s'
}
break_file=go-lib/part.sh
# The break names a package's tests by its list whatever the list held.
break_from='($wholes - $unsure)[] as $p'
break_to='$wholes[] as $p'
