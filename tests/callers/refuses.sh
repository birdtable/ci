# shellcheck shell=bash disable=SC2034,SC2154
# A Taskfile the moved tasks cannot be added to (tasks not its last key, or a task of the same name)
# is refused before anything is written: exit 1, the reason said, and every workflow and the Taskfile
# byte for byte as they were.
check() {
  local wf=(
    'name: test'
    'on:'
    '  pull_request:'
    'jobs:'
    '  ci:'
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '  checks:'
    '    runs-on: ubuntu-latest'
    '    steps:'
    '      - run: go tool task ci'
  )
  local c
  for c in last-key taken; do
    put "$c/go.mod" "module example.com/$c"
    put "$c/.github/workflows/test.yml" "${wf[@]}"
  done
  put last-key/Taskfile.yml "version: '3'" 'tasks:' '  ci:' '    cmds: [go vet ./...]' 'vars:' '  X: y'
  put taken/Taskfile.yml "version: '3'" 'tasks:' '  ci-checks:' '    cmds: [go vet ./...]'
  for c in last-key taken; do
    cp -R "$work/$c" "$work/$c.before"
    status=0
    (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
      node "$CI/tools/callers/generate.mjs" "$c" --pending go-lib:extra-checks) >"$work/$c.log" 2>&1 || status=$?
    [ "$status" = 1 ] || fail "$c: exit status: want 1, got $status"
    diff -r "$work/$c.before" "$work/$c" >/dev/null || fail "$c: the repository changed though the generator refused: $(diff -r "$work/$c.before" "$work/$c" | head -5 | tr '\n' '|')"
  done
  grep -qF 'tasks is not its last key' "$work/last-key.log" || fail "last-key: the log does not say why: $(tr '\n' '|' <"$work/last-key.log")"
  grep -qF 'already has a task ci-checks' "$work/taken.log" || fail "taken: the log does not say why: $(tr '\n' '|' <"$work/taken.log")"
}
# The workflows are written before the Taskfile is checked, so a refusal leaves them half rewritten.
break_file=tools/callers/generate.mjs
break_from='  const plan = planTasks(dir, tasks);
  for (const [file, text] of Object.entries(written)) writeFileSync(join(wfDir, file), text);'
break_to='  for (const [file, text] of Object.entries(written)) writeFileSync(join(wfDir, file), text);
  const plan = planTasks(dir, tasks);'
