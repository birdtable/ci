# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A test times file over 1 MiB is ignored whole, with a line saying why, and a missing one is no times: either way
# the hash alone deals the tests of the package that time cuts.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  jq -n -c '{"macos-latest": {"./kern": {rest: 1, tests: ([range(50000) | {key: "TestNumber\(. + 1000000)", value: 1}] | from_entries)}}}' \
    >"$work/tests.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_says 'split: the test times file is over 1048576 bytes, so it is ignored and the hash alone deals the tests of a shared package'
  want_shares ./kern 'test times over the cap'
  want_jq split "$no_deal" 'no deal from a file over the cap'

  rm "$work/tests.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_not_says 'is ignored'
  want_shares ./kern 'no test times'
  want_jq split "$no_deal" 'no deal with no file'
  want_says '0 tests of 1 shared packages dealt by their time on main, 0 more by the hash'
}
break_file=go-lib/split.sh
break_from='-gt "$times_cap" ]; then'
break_to='-gt "$((times_cap * 9))" ]; then'
