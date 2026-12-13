# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# golangci-lint for each GOOS is go-lib's lint-goos, an input on main. The systems a job lints, from its
# matrix, are set as lint-goos with linux kept (the runner's own system, which lint-goos empty linted),
# the job is dropped as go-lib's static job, and a line it ran besides the lint is named for a hand
# port. With lint-task set, lint-goos cannot be: that gap is owed, named, and the file stays as it is.
gen() { # gen <dir>: the generator over $work/<dir>, its notes to $work/<dir>.md
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"; return 1; }
}
check() {
  local lint=('  lint-os:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    strategy:' '      matrix:'
    '        goos: [windows, darwin]' '    steps:' '      - run: GOOS=${{ matrix.goos }} go tool golangci-lint run ./...'
    '      - run: go tool task gen-check')
  put set/go.mod 'module example.com/set'
  put set/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' "${lint[@]}"
  gen set || return
  grep -qxF -- "      lint-goos: '[\"darwin\", \"linux\", \"windows\"]'" "$work/set/.github/workflows/test.yml" ||
    fail "set: test.yml: want lint-goos darwin, linux and windows, got $(grep -c 'lint-goos' "$work/set/.github/workflows/test.yml") lines: $(grep 'lint-goos' "$work/set/.github/workflows/test.yml")"
  grep -qF -- "| \`test.yml\` lint-os | go-lib's static job, golangci-lint once for each system of \`lint-goos\` |" "$work/set.md" ||
    fail "set: the notes do not drop lint-os as go-lib's static job"
  grep -qF -- 'lint-os: it also ran `go tool task gen-check`' "$work/set.md" || fail 'set: the notes do not name the line lint-os ran besides the lint'
  [ ! -e "$work/set/Taskfile.yml" ] || fail "set: want no task, got $(grep -E '^  [a-z]' "$work/set/Taskfile.yml" | tr '\n' ' ')"

  put task/go.mod 'module example.com/task'
  put task/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' '    with:' '      lint-task: lint' "${lint[@]}"
  cp "$work/task/.github/workflows/test.yml" "$work/task.before.yml"
  gen task || return
  cmp -s "$work/task.before.yml" "$work/task/.github/workflows/test.yml" || fail 'task: test.yml: want it as it was'
  grep -qxF -- '- lint-goos on go-lib with lint-task: job `lint-os`' "$work/task.md" ||
    fail "task: Owed inputs: want the gap named, got $(sed -n '/^### Owed inputs/,$p' "$work/task.md" | tr '\n' '|')"
}
# lint-goos is never taken as covering the job, so it waits as owed.
break_file=tools/callers/generate.mjs
break_from="generic.input === 'lint-goos' && kind === 'go-lib' && hasInput(kind, 'lint-goos')"
break_to='false'
