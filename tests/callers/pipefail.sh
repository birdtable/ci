# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# GitHub runs an explicit `shell: bash` step as `bash -eo pipefail {0}`, and Task sets errexit but not
# pipefail: the moved step keeps `set -o pipefail`, so a red command before a pipe stays red. A step
# with no shell (`bash -e {0}`) has no pipefail on GitHub, and gets none.
check() {
  local task st
  put repo/go.mod 'module example.com/pipefail'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' \
    '  piped:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - shell: bash' '        run: false | cat' \
    '  plain:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: false | cat'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  for task in piped plain; do
    "${YQ:-yq}" ".tasks[\"check-$task\"].cmds[0]" "$work/repo/Taskfile.yml" >"$work/$task.sh" ||
      { fail "Taskfile.yml: no task check-$task"; return; }
  done
  # task runs each command with errexit on, as GitHub runs a step with bash -e.
  st=0; bash -e "$work/piped.sh" >/dev/null 2>&1 || st=$?
  [ "$st" != 0 ] || fail "check-piped: want red, as GitHub's bash -eo pipefail is, got green: $(tr '\n' '|' <"$work/piped.sh")"
  st=0; bash -e "$work/plain.sh" >/dev/null 2>&1 || st=$?
  [ "$st" = 0 ] || fail "check-plain: want green, as GitHub's bash -e is, got $st: $(tr '\n' '|' <"$work/plain.sh")"
}
# The step loses pipefail, and a red command before the pipe is green as the task.
break_file=tools/callers/generate.mjs
break_from="    if (String(shell ?? '').trim() === 'bash') run"
break_to="    if (false) run"
