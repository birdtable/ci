# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# canary's verdict lets engine-darwin alone be skipped, and only on mac-units' word: the list it gives is
# never empty, since the verdict reads an empty one as no changes job. Both verdicts need mac-units, so
# its red is theirs.
check() {
  local w=$CI/.github/workflows f got
  got=$("${YQ:-yq}" -o=json -I=0 '.jobs.canary.steps[-1].with | [.["may-skip"], .skip]' "$w/canary.yml")
  [ "$(jq -r '.[0]' <<<"$got")" = '["engine-darwin"]' ] || fail "canary.yml: want may-skip to be engine-darwin alone, got $got"
  [ "$(jq -r '.[1]' <<<"$got")" = "\${{ needs.mac-units.outputs.skip || '[]' }}" ] ||
    fail "canary.yml: want skip to be mac-units' or an empty list, got $got"
  for f in canary:canary standard-test:verdict; do
    [ "$(J=${f#*:} "${YQ:-yq}" '.jobs[strenv(J)].needs[] | select(. == "mac-units")' "$w/${f%%:*}.yml")" = mac-units ] ||
      fail "${f%%:*}.yml: ${f#*:} does not need mac-units"
  done
}
break_file=.github/workflows/canary.yml
break_from="skip: \${{ needs.mac-units.outputs.skip || '[]' }}"
break_to='skip: ${{ needs.mac-units.outputs.skip }}'
