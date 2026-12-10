# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A repository owns no CI, so no moved task is a ci-* target: a product check becomes check-<job>, and a
# job named ci-<name> becomes check-<name>.
check() {
  put repo/go.mod 'module example.com/taskname'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' \
    '  ci:' '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  ci-gate:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: go test ./gate/...' \
    '  journeys:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: go run ./cmd/journeys'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local tasks
  tasks=$("${YQ:-yq}" '.tasks | keys | .[]' "$work/repo/Taskfile.yml" 2>/dev/null | tr '\n' ' ')
  [ "$tasks" = 'check-gate check-journeys ' ] || fail "Taskfile.yml: want check-gate and check-journeys, got '$tasks'"
  ! grep -q '^  ci-' "$work/repo/Taskfile.yml" || fail "Taskfile.yml: want no ci-* target, got $(grep '^  ci-' "$work/repo/Taskfile.yml" | tr '\n' '|')"
}
# The moved tasks are ci-<job> targets again.
break_file=tools/callers/generate.mjs
break_from='nameTask(acc, `${prefix}-${name.replace(/^ci[-_]/i, '"'')}"'`'
break_to='nameTask(acc, `ci-${name}`'
