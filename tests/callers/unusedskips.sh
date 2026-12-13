# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly caller's report job passes the nightly's unused-skips output on to nightly-report, as
# docs/go-nightly.md's caller does: a regenerated nightly.yml that left it out would never name an
# allowed-skips entry no leg saw skip, and its repository would not know.
check() {
  put repo/go.mod 'module example.com/unusedskips'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" \
    '  workflow_dispatch:' 'jobs:' '  nightly:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main' \
    '    with:' "      allowed-skips: '[{\"package\":\"example.com/p\",\"test\":\"TestX\",\"system\":\"linux\",\"why\":\"a flaky host\"}]'"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local got
  got=$("${YQ:-yq}" '.jobs.report.steps[0].with.unused-skips' "$work/repo/.github/workflows/nightly.yml")
  [ "$got" = '${{ needs.nightly.outputs.unused-skips }}' ] || fail "report: want unused-skips from needs.nightly.outputs.unused-skips, got $got"
  grep -qF 'allowed-skips:' "$work/repo/.github/workflows/nightly.yml" || fail "nightly: the allowed-skips setting is gone"
}
# The report job without the input.
break_file=tools/callers/generate.mjs
break_from='          unused-skips: ${{ needs.nightly.outputs.unused-skips }}\n'
break_to=''
