# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A checks job whose steps run on past a red one (if: !cancelled(), always()) moves to a task that does
# the same: every such step runs, a plain step after a red one does not, and the task is red at the end.
check() {
  put repo/go.mod 'module example.com/runall'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' '  checks:' \
    '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - name: first' '        if: ${{ !cancelled() }}' '        run: |' '          echo first >>"$OUT"' '          false' '          echo after-false >>"$OUT"' \
    '      - name: second' '        if: ${{ !cancelled() }}' '        run: echo second >>"$OUT"' \
    '      - name: plain' '        run: echo plain >>"$OUT"' \
    '      - name: last' '        if: always()' '        run: echo last >>"$OUT"'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  ! grep -qF 'runs only `if:' "$work/notes.md" || fail "the notes list an if: the task keeps as a hand port"
  "${YQ:-yq}" '.tasks["check-checks"].cmds[0]' "$work/repo/Taskfile.yml" >"$work/cmd.sh" ||
    { fail "Taskfile.yml: no task check-checks"; return; }
  status=0
  # task runs each command with errexit on, as GitHub runs a step with bash -e.
  OUT="$work/ran" bash -e "$work/cmd.sh" >/dev/null 2>&1 || status=$?
  [ "$status" = 1 ] || fail "the task: want red (1) at the end, got $status"
  [ "$(tr '\n' ' ' <"$work/ran" 2>/dev/null)" = 'first second last ' ] ||
    fail "the task: want first, second and last to run, got '$(tr '\n' ' ' <"$work/ran" 2>/dev/null)'"
}
# The task is a list of commands again, which stops at the first red step.
break_file=tools/callers/generate.mjs
break_from="  if (steps.some((st) => st.coe || st.when !== 'success')) cmds.splice"
break_to="  if (false) cmds.splice"
