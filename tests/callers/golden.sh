# shellcheck shell=bash disable=SC2034,SC2154
# The generator over repo/ writes want/ exactly: the go-lib caller with its build-targets, checks-os and
# extra-checks; the public-text caller; the moved tasks at the Taskfile's end; and the notes, every job
# dropped, moved or listed for a hand port. daily.yml (a hunt, and a job go-nightly has no input to run),
# release-tier.yml (steps go-release-proof has no input for) and flake-hunt.yml are left as they were.
check() {
  local fixture=$root/tests/callers/repo want=$root/tests/callers/want f
  mkdir -p "$work/repo/.github"
  cp -R "$fixture/workflows" "$work/repo/.github/workflows"
  cp "$fixture/Taskfile.yml" "$fixture/go.mod" "$work/repo/"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  for f in "$want"/workflows/*.yml; do
    diff -u "$f" "$work/repo/.github/workflows/$(basename "$f")" >"$work/diff" ||
      fail "$(basename "$f"): not as want/ has it: $(head -12 "$work/diff" | tr '\n' '|')"
  done
  local names_want names_got
  names_want=$(cd "$want/workflows" && printf '%s ' *.yml)
  names_got=$(cd "$work/repo/.github/workflows" && printf '%s ' *.yml)
  [ "$names_got" = "$names_want" ] || fail "the workflows written: want $names_want, got $names_got"
  diff -u "$want/Taskfile.yml" "$work/repo/Taskfile.yml" >"$work/diff" ||
    fail "Taskfile.yml: not as want/ has it: $(head -12 "$work/diff" | tr '\n' '|')"
  diff -u "$want/notes.md" "$work/notes.md" >"$work/diff" ||
    fail "notes.md: not as want/ has it: $(head -12 "$work/diff" | tr '\n' '|')"
}
# go-lib's scope job, which go-lib's select does, becomes an extra check of its own.
break_file=tools/callers/generate.mjs
break_from="    scope: 'go-lib selects what a change reaches (\`select\`)',"
break_to=''
