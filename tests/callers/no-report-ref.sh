# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly caller the generator writes calls nightly-report at a commit and passes no ref: the input is
# deprecated, and a pin moved by hand leaves a repeated ref behind, which was a red report job.
check() {
  put repo/go.mod 'module example.com/noreportref'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" \
    'jobs:' '  nightly:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -q 'actions/nightly-report@[0-9a-f]\{40\}' "$work/repo/.github/workflows/nightly.yml" || { fail "report: no nightly-report call at a commit"; return; }
  ! grep -qE '^ +ref:' "$work/repo/.github/workflows/nightly.yml" || fail "report: the caller passes ref: to nightly-report"
}
break_file=tools/callers/generate.mjs
break_from='with:\n` +
    '"'"'          result:'
break_to='with:\n          ref: ${pins.report}\n` +
    '"'"'          result:'
