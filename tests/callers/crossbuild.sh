# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A cross-build is generic CI. Where its pairs are the build-targets read from it, go-lib's build-matrix
# runs it, and the job is dropped as that; a loop over GOOS alone names no pair, so that job waits for
# the owed cross-build input, and its file stays as it is.
gen() { # gen <dir>: the generator over $work/<dir>, its notes to $work/<dir>.md
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"; return 1; }
}
check() {
  local head=('name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '  cross:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: |')
  put pairs/go.mod 'module example.com/pairs'
  put pairs/.github/workflows/test.yml "${head[@]}" '          for p in darwin/arm64 windows/amd64; do' \
    '            GOOS=${p%/*} GOARCH=${p#*/} go build ./...' '          done'
  gen pairs || return
  grep -qF -- "| \`test.yml\` cross | go-lib's build-matrix, over the build-targets read from it |" "$work/pairs.md" ||
    fail "pairs: the notes do not drop cross as go-lib's build-matrix: $(grep -F 'cross' "$work/pairs.md" | tr '\n' '|')"
  [ ! -e "$work/pairs/Taskfile.yml" ] || fail "pairs: want no task, got $(grep -E '^  [a-z]' "$work/pairs/Taskfile.yml" | tr '\n' ' ')"

  put goos/go.mod 'module example.com/goos'
  put goos/.github/workflows/test.yml "${head[@]}" '          for os in darwin windows; do GOOS=$os go build ./...; done'
  cp "$work/goos/.github/workflows/test.yml" "$work/goos.before.yml"
  gen goos || return
  cmp -s "$work/goos.before.yml" "$work/goos/.github/workflows/test.yml" || fail "goos: test.yml: want it as it was"
  grep -qxF -- '- cross-build on go-lib' "$work/goos.md" || fail "goos: Owed inputs: want cross-build on go-lib"
}
# A cross-build is never read as covered, so each one waits for the owed input.
break_file=tools/callers/generate.mjs
break_from='pairs.length && pairs.every((p) => targets.includes(p))'
break_to='false'
