# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# An extra-checks job has at most 10 minutes. A job that needs longer is not cut short in a task: its
# file is left as it was and the notes say to split it.
check() {
  put repo/go.mod 'module example.com/minutes'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' '  e2e:' \
    '    runs-on: ubuntu-latest' '    timeout-minutes: 30' '    steps:' '      - run: make e2e'
  cp -R "$work/repo" "$work/before"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  cmp -s "$work/before/.github/workflows/test.yml" "$work/repo/.github/workflows/test.yml" ||
    fail "test.yml: want it as it was, got $(grep -F 'extra-checks' "$work/repo/.github/workflows/test.yml")"
  grep -qF -- 'job `e2e` has timeout-minutes 30, over the 10 an extra-checks job has' "$work/notes.md" ||
    fail "the notes do not say e2e's 30 minutes are over extra-checks' 10"
  ! grep -q 'e2e' "$work/repo/Taskfile.yml" 2>/dev/null || fail "Taskfile.yml: want no task for e2e"
}
# The timeout is never read, so e2e moves to a job that is refused, or cut short at 10 minutes.
break_file=tools/callers/generate.mjs
break_from='      if (Number(minutes) > EXTRA_MINUTES) {'
break_to='      if (false) {'
