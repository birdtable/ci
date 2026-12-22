# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A private repository's workflow runs only when a person starts it: with --private a caller keeps
# workflow_dispatch and its inputs and no push, pull_request or schedule, and every preset is called at
# main, or at --pin's commit where it is given, a call at main moving there as a drop. A --pin that is no
# commit is refused and the repository is left as it was.
check() {
  local pin=abee660d0123456789abcdef0123456789abcdef
  put repo/go.mod 'module example.com/private'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  push:' '    branches: [main]' '  pull_request:' \
    '  schedule:' "    - cron: '7 1 * * *'" '  workflow_dispatch:' '    inputs:' '      level:' \
    '        type: string' 'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'jobs:' \
    '  public-text:' '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  cp -R "$work/repo" "$work/before"
  cp -R "$work/repo" "$work/unpinned"
  local bad
  # The empty one is an unset variable of the caller's shell.
  for bad in my-branch ''; do
    status=0
    (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
      node "$CI/tools/callers/generate.mjs" repo --private --notes notes.md --pin "$bad") >"$work/log" 2>&1 || status=$?
    [ "$status" = 1 ] || fail "--pin '$bad': want exit status 1, got $status"
    diff -r "$work/before" "$work/repo" >/dev/null || fail "--pin '$bad': the repository changed though it was refused"
  done
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --private --pin) >"$work/log" 2>&1 || status=$?
  [ "$status" = 1 ] || fail "--pin with no value: want exit status 1, got $status"
  diff -r "$work/before" "$work/repo" >/dev/null || fail "--pin with no value: the repository changed though it was refused"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" unpinned --private --notes unpinned.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "--private without --pin: want exit status 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -qxF -- '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' "$work/unpinned/.github/workflows/test.yml" ||
    fail "--private without --pin: want go-lib.yml at main, got $(grep 'uses:' "$work/unpinned/.github/workflows/test.yml" | tr '\n' '|')"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --private --pin "$pin" --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows on
  on=$(awk '/^on:/{p=1;next} /^[a-z]/{p=0} p && /^  [a-z_]+:/' "$w/test.yml" | tr -d ' ' | tr '\n' ' ')
  [ "$on" = 'workflow_dispatch: ' ] || fail "test.yml: want on: workflow_dispatch alone, got $on"
  grep -qxF -- '      level:' "$w/test.yml" || fail "test.yml: want workflow_dispatch's input level kept"
  for f in test:go-lib public-text:public-text; do
    grep -qF -- "uses: birdtable/ci/.github/workflows/${f#*:}.yml@$pin # main" "$w/${f%%:*}.yml" ||
      fail "${f%%:*}.yml: want ${f#*:}.yml at --pin, got $(grep 'uses:' "$w/${f%%:*}.yml" | tr '\n' '|')"
  done
  grep -qF -- 'its pin @main moves to @abee660d: --pin asked for it' "$work/notes.md" || fail "the notes do not list public-text's move from main as a drop"
}
# A private caller is given the public triggers: every push and pull request starts an Actions job.
break_file=tools/callers/generate.mjs
break_from='  if (priv) {'
break_to='  if (false) {'
