# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A govulncheck job over systems becomes vuln-goos: a matrix's goos values on the pull-request caller,
# and the runners' systems on the nightly, Linux always among them. A module it scanned with -C that
# `modules` leaves out is a hand port, not a silent drop.
check() {
  put repo/go.mod 'module example.com/vuln'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  govulncheck:' \
    '    runs-on: ubuntu-latest' '    strategy:' '      matrix:' '        include:' \
    '          - {goos: darwin, goarch: arm64}' '          - {goos: windows, goarch: amd64}' '    steps:' \
    '      - env:' '          TARGET_GOOS: ${{ matrix.goos }}' \
    '        run: GOOS=$TARGET_GOOS govulncheck ./... && GOOS=$TARGET_GOOS govulncheck -C contain ./...'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '17 3 * * *'" \
    'jobs:' '  govulncheck:' '    strategy:' '      matrix:' '        os: [ubuntu-latest, macos-latest]' \
    '    runs-on: ${{ matrix.os }}' '    steps:' '      - run: govulncheck ./...'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows
  grep -qF -- "vuln-goos: '[\"darwin\", \"linux\", \"windows\"]'" "$w/test.yml" ||
    fail "test.yml: want vuln-goos darwin, linux, windows, got $(grep 'vuln-goos' "$w/test.yml")"
  grep -qF -- "vuln-goos: '[\"darwin\", \"linux\"]'" "$w/nightly.yml" ||
    fail "nightly.yml: want vuln-goos darwin, linux, got $(grep 'vuln-goos' "$w/nightly.yml")"
  ! grep -q 'govulncheck' "$work/repo/Taskfile.yml" 2>/dev/null || fail "Taskfile.yml: want no govulncheck task"
  grep -qF -- 'govulncheck also ran in `contain`, which `modules` does not list' "$work/notes.md" ||
    fail "the notes do not name contain, the module modules leaves out"
}
# The systems are never read, so each govulncheck job is moved to a task as before.
break_file=tools/callers/generate.mjs
break_from='if (goos) {'
break_to='if (false) {'
