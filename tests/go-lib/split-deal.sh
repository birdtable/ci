# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# By time, the tests of a package cut into shares are dealt by their seconds on main: the slowest first, each to the
# share with the least so far, from an even part of the rest. Each share holds the whole table, the same one, and
# weighs its own seconds, so the packages that run whole fill the lighter job. By size nothing is dealt.
# shellcheck source=/dev/null
. "$suite_dir/split-deal-common.sh"

check() {
  repo
  put tests.json '{"macos-latest":{"./kern":{"tests":{"TestC":10,"TestA":90,"TestB":20},"rest":8},"./gate":{"tests":{"TestG":1},"rest":0}}}'
  run go-lib/split.sh "${in[@]}"
  want_exit 0
  want_shares ./kern 'by time'
  want_jq split '[.["macos-latest"].jobs[].shares[].deal] == [[["TestA"],["TestB","TestC"]],[["TestA"],["TestB","TestC"]]]' \
    'TestA in share 1, TestB and TestC in share 2, in both shares'
  # Of 128 s, share 1 has 4 and 90, share 2 has 4, 20 and 10; the four whole packages weigh 1 each.
  want_jq split '.["macos-latest"].jobs | map([.pkgs, .weight]) == [["./kern", 734.38], ["./cli ./eng ./eng/sub ./gate ./kern", 269.63]]' \
    'job 1 with ./kern alone, weight 734.38, and job 2 with the rest, weight 269.63'
  want_says 'split: macos-latest: 3 tests of 1 shared packages dealt by their time on main, 0 more by the hash; the lists take 29 bytes in a job at most, 58 in all'
  want_summary '3 tests of 1 shared packages dealt by their time on main'

  run go-lib/split.sh "${in[@]}" 'SPLIT={"macos":{"by":"size","parts":2}}'
  want_exit 0
  want_shares ./gate 'by size'
  want_jq split "$no_deal" 'no deal by size'
  want_not_says 'dealt by their time on main'
}
break_file=go-lib/split.sh
# The break weighs each share as an even part of its package, whatever it was dealt.
break_from='w: (if $d then $p.w * $d.part[. - 1] else $p.w / $p.of end)'
break_to='w: ($p.w / $p.of)'
