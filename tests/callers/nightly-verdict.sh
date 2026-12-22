# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A nightly's verdict job is written as nightly-verdict, whatever the file had: verdict is the required check
# of a pull request, which the test caller alone reports, and a skipped job of that name could stand for it.
check() {
  put repo/go.mod 'module example.com/night'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" 'jobs:' \
    '  nightly:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main' \
    '  verdict:' '    needs: nightly' '    runs-on: ubuntu-latest' '    steps:' '      - uses: birdtable/ci/actions/verdict@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local jobs
  jobs=$("${YQ:-yq}" '.jobs | keys | join(" ")' "$work/repo/.github/workflows/nightly.yml")
  [ "$jobs" = 'nightly nightly-verdict report' ] || fail "nightly.yml: want the jobs nightly, nightly-verdict and report, got $jobs"
}
break_file=tools/callers/generate.mjs
break_from='`  nightly-verdict:\n'
break_to='`  verdict:\n'
