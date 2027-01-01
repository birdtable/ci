# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With --private the test caller, whose file ran on pull_request, keeps that trigger alone, with no if: on its
# call and always() on its verdict job, and the notes name each trigger and filter it drops. Every other caller
# keeps workflow_dispatch and its inputs alone, and a file with neither pull_request nor schedule takes the
# standard concurrency block and nothing else. own-ci is green on what is written, read as a private repository's. Every preset is called at main, or at --pin's commit where it is given, a call at main moving there as a drop. A --pin that is no
# commit is refused and the repository is left as it was.
check() {
  local pin=abee660d0123456789abcdef0123456789abcdef
  put repo/go.mod 'module example.com/private'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  push:' '    branches: [main]' '  pull_request:' '    types: [opened]' \
    '  schedule:' "    - cron: '7 1 * * *'" '  workflow_dispatch:' '    inputs:' '      level:' \
    '        type: string' 'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'jobs:' \
    '  public-text:' '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '7 1 * * *'" \
    '  workflow_dispatch:' '    inputs:' '      level:' '        type: string' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test -race ./...'
  put repo/.github/workflows/byhand.yml 'name: byhand' 'on: workflow_dispatch' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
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
  [ "$on" = 'pull_request: ' ] || fail "test.yml: want on: pull_request alone, got $on"
  grep -q 'types:' "$w/test.yml" && fail "test.yml: want pull_request with no types:"
  [ "$(grep '^    if:' "$w/test.yml")" = '    if: ${{ always() }}' ] ||
    fail "test.yml: want one if:, the verdict job's \${{ always() }}, got $(grep '^    if:' "$w/test.yml" | tr '\n' '|')"
  grep -qF -- '`test.yml`: `push`, `schedule`, `workflow_dispatch` are not carried' "$work/notes.md" || fail "the notes do not name test.yml's dropped triggers"
  grep -qF -- "\`test.yml\`: pull_request's \`types\` is not carried" "$work/notes.md" || fail "the notes do not name test.yml's dropped types"
  on=$(awk '/^on:/{p=1;next} /^[a-z]/{p=0} p && /^  [a-z_]+:/' "$w/nightly.yml" | tr -d ' ' | tr '\n' ' ')
  [ "$on" = 'workflow_dispatch: ' ] || fail "nightly.yml: want on: workflow_dispatch alone, got $on"
  grep -qxF -- '      level:' "$w/nightly.yml" || fail "nightly.yml: want workflow_dispatch's input level kept"
  [ "$("${YQ:-yq}" -o=json 'del(.concurrency)' "$work/unpinned/.github/workflows/byhand.yml")" = "$("${YQ:-yq}" -o=json '.' "$work/before/.github/workflows/byhand.yml")" ] ||
    fail "byhand.yml: runs on no pull request, and more than its concurrency: was changed"
  mkdir "$work/judged"
  # The copy written without --pin: own-ci asks GitHub about a commit, and this one is made up.
  cp "$work/unpinned/.github/workflows/test.yml" "$work/judged/"
  PRIVATE=true GITHUB_REPOSITORY=example/private WORKFLOWS_DIR="$work/judged" bash "$CI/actions/verdict/own-ci.sh" >"$work/log" 2>&1 ||
    fail "own-ci is red on the private test caller: $(tr '\n' '|' <"$work/log")"
  for f in test:go-lib public-text:public-text; do
    grep -qF -- "uses: birdtable/ci/.github/workflows/${f#*:}.yml@$pin # main" "$w/${f%%:*}.yml" ||
      fail "${f%%:*}.yml: want ${f#*:}.yml at --pin, got $(grep 'uses:' "$w/${f%%:*}.yml" | tr '\n' '|')"
  done
  grep -qF -- 'its pin @main moves to @abee660d: --pin asked for it' "$work/notes.md" || fail "the notes do not list public-text's move from main as a drop"
}
# The private test caller is given the public if:s, which skip its call and its verdict in every run.
break_file=tools/callers/generate.mjs
break_from="(priv ? '' : '    if: '"
break_to="(false ? '' : '    if: '"
