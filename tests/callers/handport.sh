# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A repository whose tests import go-testkit's taskfile lint holds Taskfile.yml to no shell, so a run:
# step moved to a task there would break that test: the job is listed to port to Go by hand.
check() {
  local notes
  put repo/go.mod 'module example.com/handport'
  put repo/internal/gates/gates_test.go 'package gates' '' 'import (' '	"testing"' '' \
    '	"github.com/birdtable/go-testkit/taskfile"' ')' '' \
    'func TestTheTaskfileCallsGo(t *testing.T) { taskfile.Check(t, "../..") }'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' \
    '  docs:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - run: make lint'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  notes=$(sed -n '/^### To port by hand/,/^### /p' "$work/notes.md")
  grep -qF -- "tests hold Taskfile.yml to no shell (go-testkit's taskfile lint, in \`internal/gates/gates_test.go\`)" <<<"$notes" ||
    fail "To port by hand: want docs named, as the Taskfile is held to no shell, got $(tr '\n' '|' <<<"$notes")"
}
# The lint is never looked for, and a step a shell-free Taskfile refuses moves with no word.
break_file=tools/callers/generate.mjs
break_from="      if (noShell) flags.push("
break_to="      if (false) flags.push("
