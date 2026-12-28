# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A whole package whose tests' names pick a test of another job's share stays out of the named call: ./c holds a
# TestB2, which of the shared ./b falls to job 2, so job 1 runs ./c in a go test of its own, with no -run, and
# ./a and ./none beside its share of ./b. Each test runs once. What is listed still comes from go test -list: a
# test go never ran, in a whole package, is one the parts check finds.
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":2,"packed":true,"pkgs":"./a ./b ./c ./none","shares":[{"pkg":"./b","k":1,"of":2}]},
{"runner":"macos-latest","domain":"size","part":2,"parts":2,"packed":true,"pkgs":"./b","shares":[{"pkg":"./b","k":2,"of":2}]}]'

check() {
  # By the hash, TestSame, TestB1 and TestB3 of ./b are share 1, TestB2 and TestB4 share 2.
  put tests 'example.com/a TestSame' 'example.com/a TestA' 'example.com/b TestSame' 'example.com/b TestB1' \
    'example.com/b TestB2' 'example.com/b TestB3' 'example.com/b TestB4' 'example.com/c TestSame' \
    'example.com/c TestB2' 'example.com/none -'
  stub_cmd go "$go_stub"
  job 1
  want_says 'part 1 of 2: 7 of the 9 listed tests'
  want_calls 1 'example.com/c' 'named: example.com/a example.com/b example.com/none'
  job 2
  want_says 'part 2 of 2: 2 of the 5 listed tests'
  want_calls 2 'named: example.com/b'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 2 jobs over 4 reached packages, 9 tests listed, 9 runs: 9 passed, 0 failed, 0 skipped'

  # go never ran one test of a whole package, though its name ran in two others.
  job 1 'DROP=example.com/c TestSame'
  judge
  want_exit 1
  want_says 'ran in no job (1): example.com/c TestSame'
}
break_file=go-lib/part.sh
# The break lets a call name a test it must not run: job 1 then runs TestB2 of ./b too, which job 2 runs.
break_from=' and (any($mine[]; $b.skip[.]) | not)'
break_to=''
