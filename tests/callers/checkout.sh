# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib checks out the caller alone, so a step that checks out another repository is the job's own: it
# is listed to port by hand. A checkout of github.repository is the caller's, and no hand port.
check() {
  local notes
  put repo/go.mod 'module example.com/checkout'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' \
    '  docs:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - uses: actions/checkout@v4' '        with:' '          repository: ${{ github.repository }}' \
    '      - uses: actions/checkout@v4' '        with:' '          repository: example/site' '          path: site' \
    '      - run: make -C site check'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  notes=$(sed -n '/^### To port by hand/,/^### /p' "$work/notes.md")
  grep -qF -- 'checks out `example/site`' <<<"$notes" ||
    fail "To port by hand: want the checkout of example/site named, got $(tr '\n' '|' <<<"$notes")"
  ! grep -qF -- 'checks out `${{ github.repository }}`' <<<"$notes" ||
    fail "To port by hand: want no line for the checkout of github.repository, the caller's own"
}
# A checkout of another repository passes as the caller's, and the task runs with no site.
break_file=tools/callers/generate.mjs
break_from="      if (other !== undefined && !/^"
break_to="      if (false && !/^"
