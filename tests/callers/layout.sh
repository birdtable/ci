# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Code that names a workflow the generator rewrites (a test of the old layout) is listed to port by
# hand; a page, or code naming another file, is not.
check() {
  put repo/go.mod 'module example.com/layout'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/internal/wfcheck/wf_test.go 'package wfcheck' '' \
    'var path = filepath.Join(".github", "workflows", "test.yml")'
  put repo/internal/other/other_test.go 'package other' '' '// workflows: unit-test.yml is another file'
  put repo/README.md 'The workflows: test.yml runs the tests.'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -qF -- '- `internal/wfcheck/wf_test.go` reads the workflows: it names `test.yml`, which this rewrites' "$work/notes.md" ||
    fail "the notes do not list internal/wfcheck/wf_test.go to port by hand"
  ! grep -qF -- 'other_test.go' "$work/notes.md" || fail "the notes list other_test.go, which names another file"
  ! grep -qF -- 'README.md' "$work/notes.md" || fail "the notes list README.md, a page"
}
# Nothing is listed: a test of the old layout breaks on the move with no word in the pull request.
break_file=tools/callers/generate.mjs
break_from='      if (names.length) found.push'
break_to='      if (false) found.push'
