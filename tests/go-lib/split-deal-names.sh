# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Only a plain test name is dealt: one with a shell's, a regular expression's or another alphabet's characters, a
# newline, or no test's prefix stays out of the plan, its test goes by the hash, and the rest of the file holds.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  put tests.json "$(jq -n -c '{"macos-latest": {"./kern": {rest: 1, tests: {TestGood: 5, "Test$(touch pwned)": 9, "Test|TestGood": 8,
    "TestA\nTestB": 7, "TestC\n": 6, "Test.*": 5, "TestÜ": 4, BenchmarkX: 3, "": 2}}}}')"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_not_says 'is ignored'
  want_shares ./kern 'odd names'
  want_jq split '[.["macos-latest"].jobs[].shares[].deal[][]] | unique == ["TestGood"]' 'TestGood dealt and no other name'
  want_says '1 tests of 1 shared packages dealt by their time on main, 8 more by the hash'
  [ ! -e "$work/pwned" ] || fail 'a name of the test times file ran'
}
break_file=go-lib/split.sh
break_from='test("\\A(Test|Fuzz|Example)[A-Za-z0-9_]*\\z")'
break_to='test("\\A(Test|Fuzz|Example)")'
