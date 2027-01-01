# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# The job fetch gives out the sha256 of every file, the run record among them, the commit and the run, and sums the run up.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  handed
  want_out source "$S"
  want_out run-url https://github.com/octo/words/actions/runs/900
  want_jq sums '[.[].path] == ["race-1/race.json", "race-2/race.json", "proof-run.json"]' 'each file by its path'
  [ "$(jq -r '.[2].sha256' <<<"$sums")" = "$(sum_of "$state/proof-run.json")" ] || fail "sums: proof-run.json's is not its sha256"
  want_summary '    run        https://github.com/octo/words/actions/runs/900, attempt 1'
  want_summary '    called     birdtable/ci/.github/workflows/go-lib.yml@main, at 6666666666666666666666666666666666666666'
  want_summary '    green job  race (1, 2)'
  aside "$state/parts/race-2/race.json"
  hand
  want_exit 1
  want_says 'there is no file race-2/race.json to hand on'
  want_out sums '<unset>'
}
break_file=go-lib/proof-join-hand.sh
break_from='add proof-run.json'
break_to=':'
