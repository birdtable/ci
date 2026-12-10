# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A cross-build is generic CI, and go-lib's build-targets, an input on main, takes it. Its GOOS/GOARCH
# pairs, from a loop or a literal, are added to build-targets where the caller lacks them, and the job is
# dropped as go-lib's build-matrix. A loop over GOOS alone names no pair: that gap is owed, named, and
# its file stays as it is.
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

  # A caller that sets build-targets itself, and a job that vets one more pair as a literal.
  put lit/go.mod 'module example.com/lit'
  put lit/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' '    with:' "      build-targets: '[\"linux/arm64\"]'" \
    '  cross:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: GOOS=windows GOARCH=arm64 go vet ./...'
  gen lit || return
  grep -qxF -- "      build-targets: '[\"linux/arm64\", \"windows/arm64\"]'" "$work/lit/.github/workflows/test.yml" ||
    fail "lit: test.yml: want build-targets linux/arm64 and windows/arm64, got $(grep 'build-targets' "$work/lit/.github/workflows/test.yml")"
  grep -qF -- "| \`test.yml\` cross | go-lib's build-matrix" "$work/lit.md" || fail 'lit: the notes do not drop cross as the build-matrix'

  put goos/go.mod 'module example.com/goos'
  put goos/.github/workflows/test.yml "${head[@]}" '          for os in darwin windows; do GOOS=$os go build ./...; done'
  cp "$work/goos/.github/workflows/test.yml" "$work/goos.before.yml"
  gen goos || return
  cmp -s "$work/goos.before.yml" "$work/goos/.github/workflows/test.yml" || fail "goos: test.yml: want it as it was"
  grep -qxF -- '- cross-build on go-lib: job `cross` names no GOARCH' "$work/goos.md" ||
    fail "goos: Owed inputs: want the gap named, got $(sed -n '/^### Owed inputs/,$p' "$work/goos.md" | tr '\n' '|')"
}
# A cross-build's pairs are never taken into build-targets, so each one waits as a gap.
break_file=tools/callers/generate.mjs
break_from='          if (pairs.length) {'
break_to='          if (false) {'
