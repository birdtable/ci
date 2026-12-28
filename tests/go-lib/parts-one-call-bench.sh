# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A whole package that lists a benchmark and no test joins the named call: go test -list prints the tests before
# the benchmarks, so it surely has none. (One that lists nothing does not: parts-one-call-unsure.sh.)
# shellcheck source=/dev/null
. "$suite_dir/parts-common.sh"

legs='[{"runner":"macos-latest","domain":"size","part":1,"parts":1,"packed":true,"pkgs":"./a ./b ./bench","shares":[{"pkg":"./b","k":1,"of":1}]}]'

check() {
  put tests 'example.com/a TestA' 'example.com/b TestB1' 'example.com/bench BenchmarkX'
  stub_cmd go "$go_stub"
  job 1 PARTS=1
  want_says 'part 1 of 1: 2 of the 2 listed tests'
  want_calls 1 'named: example.com/a example.com/b example.com/bench'
  judge
  want_exit 0
  want_summary 'os-leg macos-latest: 1 jobs over 3 reached packages, 2 tests listed, 2 runs: 2 passed, 0 failed, 0 skipped'
}
break_file=go-lib/part.sh
# The break takes no benchmark's name for one.
break_from='test("^Benchmark[\\p{L}\\p{N}_]*\r?\n$|'
break_to='test("^Benchmark$|'
