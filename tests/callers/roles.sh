# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# One file per role. test.yml left by --leave keeps the pull-request role, so another pull-request file,
# with a schedule or not, is left as it was and no file becomes a second go-lib call: as a nightly it
# would lose its pull_request trigger. A scheduled hunt is no nightly and is left as it was.
check() {
  put repo/go.mod 'module example.com/roles'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/long-runs.yml 'name: long-runs' 'on:' '  pull_request:' '  schedule:' \
    "    - cron: '17 2 * * *'" 'jobs:' '  shuffle:' '    runs-on: ubuntu-latest' '    steps:' \
    '      - run: go test -shuffle=on ./...'
  put repo/.github/workflows/weekly-hunt.yml 'name: weekly-hunt' 'on:' '  schedule:' \
    "    - cron: '0 4 * * 0'" 'jobs:' '  repeat:' '    runs-on: ubuntu-latest' '    steps:' \
    '      - run: go test -count=50 ./...'
  cp -R "$work/repo" "$work/before"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --leave test.yml --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows f
  for f in test.yml long-runs.yml weekly-hunt.yml; do
    cmp -s "$work/before/.github/workflows/$f" "$w/$f" || fail "$f: want it as it was, got it rewritten"
  done
  grep -qF -- '- `long-runs.yml`: a second pull_request file; test.yml is the pull-request caller' "$work/notes.md" ||
    fail "the notes do not say long-runs.yml was left as a second pull-request file"
  ! grep -l 'go-lib.yml@' "$w"/*.yml >/dev/null 2>&1 || fail "want no go-lib call, got one in $(grep -l 'go-lib.yml@' "$w"/*.yml | tr '\n' ' ')"
  grep -qF -- '- `weekly-hunt.yml`: a flake hunt on a schedule: owed go-flake-hunt' "$work/notes.md" ||
    fail "the notes do not say weekly-hunt.yml was left as a hunt"
}
# A second pull-request file keeps the go-lib role it would have had alone.
break_file=tools/callers/generate.mjs
break_from="if (['go-lib', 'content'].includes(kinds[f]) && f !== prRole) {"
break_to="if (false) {"
