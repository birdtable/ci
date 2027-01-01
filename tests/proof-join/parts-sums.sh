# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# No sums are red, and so are sums that are not a whole list of plain paths with the run record among them.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  local good bad
  handed
  good=$sums
  for bad in '' '[]' '{}' 'null' "$(jq -c '.[:2]' <<<"$good")" "$(jq -c '.[2:]' <<<"$good")" "$(jq -c '. + .[:1]' <<<"$good")" \
    "$(jq -c '.[0].path = "../race.json"' <<<"$good")" "$(jq -c '.[0].path = "race-1/.."' <<<"$good")" \
    "$(jq -c '.[0].path = "/race.json"' <<<"$good")" "$(jq -c '.[0].sha256 = ""' <<<"$good")"; do
    sums=$bad
    held
    want_exit 1
    want_says 'the job fetch named no files with their sums'
  done
}
break_file=go-lib/proof-join-parts.sh
break_from='[ -n "$list" ] ||'
break_to='true ||'
