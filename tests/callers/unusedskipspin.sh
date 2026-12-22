# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly caller the generator writes calls nightly-report at main and passes unused-skips, which main's
# action declares: without the input the report job's line is only a warning, and an allowed-skips entry no
# leg saw skip is never named.
check() {
  put repo/go.mod 'module example.com/unusedskipspin'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" \
    'jobs:' '  nightly:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows/nightly.yml
  grep -q 'actions/nightly-report@main$' "$w" || { fail "report: no nightly-report call at main"; return; }
  grep -q '^          unused-skips: ' "$w" || fail "report: the caller passes no unused-skips"
  grep -q '^  unused-skips:' "$CI/actions/nightly-report/action.yml" ||
    fail "report: nightly-report declares no unused-skips input"
}
# The action loses the input.
break_file=actions/nightly-report/action.yml
break_from='  unused-skips:'
break_to='  unused-skip:'
