# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A join, a job whose steps read other jobs' results, is dropped: the verdict joins the preset's jobs,
# and as a task it would read nothing and fail. A job that only runs after another is still moved.
check() {
  put repo/go.mod 'module example.com/joins'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  docs:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: make docs' '  after:' '    needs: [docs]' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: make after' '  all:' '    needs: [docs, after]' \
    '    runs-on: ubuntu-latest' '    steps:' '      - env:' '          DOCS: ${{ needs.docs.result }}' \
    '        run: test "$DOCS" = success'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local tf=$work/repo/Taskfile.yml
  ! grep -q '^  ci-all:' "$tf" || fail "Taskfile.yml: want no task for the join, got ci-all"
  grep -q '^  ci-after:' "$tf" || fail "Taskfile.yml: want the after job as ci-after"
  grep -qF -- "| \`test.yml\` all | a join of other jobs' results" "$work/notes.md" ||
    fail "the notes do not say the all job was dropped as a join"
}
# A join is moved to a task like any other job.
break_file=tools/callers/generate.mjs
break_from='[\w-]+\.result\b/.test'
break_to='[\w-]+\.resultNEVER\b/.test'
