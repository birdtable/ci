# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A pin is never moved. A file whose preset call is at a commit keeps that commit, and a file written
# afresh takes the commit the repository's other calls are pinned at, not main. A birdtable/.github
# commit is no birdtable/ci commit, so it is never carried across. The nightly's verdict and nightly-report
# steps keep their own commits too.
check() {
  local pin=abee660d0123456789abcdef0123456789abcdef other=1111111111111111111111111111111111111111
  local judge=2222222222222222222222222222222222222222 report=3333333333333333333333333333333333333333
  put repo/go.mod 'module example.com/pins'
  put repo/.github/workflows/docs.yml 'name: docs' 'on: [pull_request]' 'jobs:' '  docs:' \
    "    uses: birdtable/.github/.github/workflows/docs.yml@$other"
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'jobs:' \
    '  public-text:' "    uses: birdtable/ci/.github/workflows/public-text.yml@$pin"
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '23 3 * * *'" 'jobs:' \
    '  nightly:' "    uses: birdtable/ci/.github/workflows/go-nightly.yml@$pin" \
    '  verdict:' '    needs: nightly' '    runs-on: ubuntu-latest' '    steps:' "      - uses: birdtable/ci/actions/verdict@$judge" \
    '  report:' '    needs: nightly' '    runs-on: ubuntu-latest' '    steps:' "      - uses: birdtable/ci/actions/nightly-report@$report"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows f
  for f in public-text test; do
    local preset=$f; [ "$f" = test ] && preset=go-lib
    grep -qF -- "uses: birdtable/ci/.github/workflows/$preset.yml@$pin # main" "$w/$f.yml" ||
      fail "$f.yml: want $preset.yml at the repository's pin @$pin, got $(grep 'uses:' "$w/$f.yml" | tr '\n' '|')"
  done
  grep -qF -- "actions/verdict@$judge # main" "$w/nightly.yml" || fail "nightly.yml: want the verdict step's own pin kept"
  grep -qF -- "actions/nightly-report@$report # main" "$w/nightly.yml" || fail "nightly.yml: want the nightly-report step's own pin kept"
  ! grep -q "$other" "$w/test.yml" "$w/public-text.yml" || fail "a birdtable/.github commit was carried into a birdtable/ci call"
}
# The pin is replaced by main, as the rulebook caller's was.
break_file=tools/callers/generate.mjs
break_from="    let ref = own ?? repoPin ?? 'main';"
break_to="    let ref = 'main';"
