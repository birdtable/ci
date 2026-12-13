# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly-report pin the generator writes (the one docs/go-nightly.md names) is a commit whose action
# declares the unused-skips input: at an older commit the report job's line is only a warning, and an
# allowed-skips entry no leg saw skip is never named.
check() {
  put repo/go.mod 'module example.com/unusedskipspin'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" \
    'jobs:' '  nightly:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local pin src
  src=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
  pin=$(grep -o 'nightly-report@[0-9a-f]\{40\}' "$work/repo/.github/workflows/nightly.yml" | head -1 | cut -d@ -f2)
  [ -n "$pin" ] || { fail "report: no nightly-report pin"; return; }
  git -C "$src" cat-file -e "${pin}^{commit}" 2>/dev/null || git -C "$src" fetch -q --depth=1 origin "$pin" 2>/dev/null
  git -C "$src" show "${pin}:actions/nightly-report/action.yml" 2>/dev/null | grep -q '^  unused-skips:' ||
    fail "report: nightly-report at $pin declares no unused-skips input"
}
# The docs' pin from before the input.
break_file=docs/go-nightly.md
break_from='nightly-report@e4c23e22d7999b6abb0f7abe73446f3263454941'
break_to='nightly-report@263a346b2a84742756b03e2d749325d4c9e834b2'
