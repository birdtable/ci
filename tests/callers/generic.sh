# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A repository owns no CI. A generic job is never moved to a task: golangci-lint for each GOOS, a lint
# findings summary, a tool warm-up, and a job that runs a .github/ci script each wait for the go-lib input
# owed for it, and the file stays as it is. With those inputs --pending, they are dropped and listed as
# owed, and only the product check becomes a task. Nothing is written under .github/ci.
gen() { # gen <dir> [args...]: the generator over $work/<dir>, its notes to $work/<dir>.md
  local d=$1
  shift
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$d" --notes "$d.md" "$@") >"$work/$d.log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "$d: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$d.log")"; return 1; }
}
check() {
  local wf=(
    'name: test' 'on:' '  pull_request:' 'jobs:'
    '  ci:' '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '  lint-windows:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:'
    '      - run: GOOS=windows go tool golangci-lint run ./...'
    '  lint-summary:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:'
    '      - run: go tool golangci-lint run --output.text.path=stdout ./... >>"$GITHUB_STEP_SUMMARY"'
    '  warm:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: go tool task warm'
    '  contract:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:'
    '      - run: go test -run Contract ./contract/...'
  )
  local own=('  scripts:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: bash .github/ci/checks.sh')
  put left/go.mod 'module example.com/left'
  put left/.github/workflows/test.yml "${wf[@]}" "${own[@]}"
  cp "$work/left/.github/workflows/test.yml" "$work/left.before.yml"
  gen left || return
  cmp -s "$work/left.before.yml" "$work/left/.github/workflows/test.yml" ||
    fail "left: test.yml: want it as it was, got $(grep -c '' "$work/left/.github/workflows/test.yml") lines: $(grep 'extra-checks' "$work/left/.github/workflows/test.yml")"
  [ ! -e "$work/left/Taskfile.yml" ] || fail "left: want no Taskfile written, got $(grep -E '^  [a-z]' "$work/left/Taskfile.yml" | tr '\n' ' ')"
  local j
  for j in 'lint-windows` is golangci-lint for each GOOS' 'lint-summary` is a lint findings summary' \
    'warm` is a tool warm-up' 'scripts` is `.github/ci/checks.sh`, CI of the repository'; do
    grep -qF -- "$j" "$work/left.md" || fail "left: the notes do not say job \`$j"
  done
  for j in 'lint-goos on go-lib' 'lint-summary on go-lib' 'tool-cache on go-lib'; do
    grep -qxF -- "- $j" "$work/left.md" || fail "left: Owed inputs: want $j, got $(sed -n '/^### Owed inputs/,$p' "$work/left.md" | tr '\n' '|')"
  done

  put owed/go.mod 'module example.com/owed'
  put owed/.github/workflows/test.yml "${wf[@]}"
  gen owed --pending go-lib:lint-goos,go-lib:lint-summary,go-lib:tool-cache || return
  local tasks
  tasks=$("${YQ:-yq}" '.tasks | keys | .[]' "$work/owed/Taskfile.yml" 2>/dev/null | tr '\n' ' ')
  [ "$tasks" = 'check-contract ' ] || fail "owed: Taskfile.yml: want the product check alone, check-contract, got '$tasks'"
  grep -qF -- '"task":"check-contract"' "$work/owed/.github/workflows/test.yml" ||
    fail "owed: test.yml: want extra-checks naming check-contract, got $(grep 'extra-checks' "$work/owed/.github/workflows/test.yml")"
  for j in 'lint-goos on go-lib' 'lint-summary on go-lib' 'tool-cache on go-lib'; do
    grep -qxF -- "- $j" "$work/owed.md" || fail "owed: Owed inputs: want $j"
  done
  for j in owed left; do
    [ ! -e "$work/$j/.github/ci" ] || fail "$j: want nothing written under .github/ci, got $(find "$work/$j/.github/ci" -type f | tr '\n' ' ')"
  done
  grep -qxF -- '- a go-lib input for job `scripts`' "$work/left.md" || fail 'left: Owed inputs: want a go-lib input for job `scripts`'
}
# No job is generic, so each is moved to a task and run as an extra check.
break_file=tools/callers/generate.mjs
break_from='function genericOf(name, job) {'
break_to='function genericOf(name, job) { return null;'
