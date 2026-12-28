# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The table of a job is half the plan's 24576 bytes at most, since a package has two shares or more and each carries
# the whole table: the slowest tests are dealt, the ones past the cap go by the hash, and the log counts them.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  # 1000 names of 40 bytes, 43 in the table with quotes and comma: 285 fit.
  jq -n -c '{"macos-latest": {"./kern": {rest: 1, tests: ([range(1000) | {key: "Test\("x" * 29)\(. + 1000000)", value: (2000 - .)}] | from_entries)}}}' \
    >"$work/tests.json"
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_says '285 tests of 1 shared packages dealt by their time on main, 715 more by the hash'
  want_shares ./kern 'many tests'
  want_jq split '[.["macos-latest"].jobs[] | .shares | map(.deal | tojson | length) | add] | length == 2 and all(.[]; . > 12000 and . <= 12288)' \
    'a table of at most 12288 bytes in each job'
  want_jq split '.["macos-latest"].jobs[0].shares[0].deal | add | sort == [range(285) | "Test\("x" * 29)\(. + 1000000)"]' 'the 285 slowest tests dealt'
}
break_file=go-lib/split.sh
break_from='> $cap then .full = true'
break_to='< 0 then .full = true'
