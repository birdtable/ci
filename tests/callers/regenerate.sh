# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A caller the generator wrote is written again as it was: the verdict keeps `own-ci: true` where it
# had it (and has none where it had none), and build-targets is not read from the Taskfile's loops a
# second time, which would add a cross-build the repository's own caller never named. The verdict's pin is
# the one it had: a pin is never moved.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
caller() { # $1 the case's folder, $2 the verdict's own-ci line, or nothing
  put "$1/go.mod" "module example.com/$1"
  put "$1/.github/workflows/test.yml" \
    "# .github/workflows/test.yml: the go-lib preset, written by birdtable/ci tools/callers from this file's" \
    '# earlier jobs. What each job does and every setting: birdtable/ci docs/go-lib.md' \
    'name: test' 'on:' '  pull_request:' 'permissions:' '  contents: read' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  verdict:' '    if: always()' '    needs: [ci]' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - uses: birdtable/ci/actions/verdict@0123456789abcdef0123456789abcdef01234567 # main' \
    '        with:' '          needs: ${{ toJSON(needs) }}' '          proof: true' ${2:+"$2"}
  put "$1/Taskfile.yml" "version: '3'" 'tasks:' '  vet:' '    cmds:' \
    '      - GOOS=linux GOARCH=386 go vet ./...'
}
check() {
  caller owned '          own-ci: true'
  gen owned
  grep -qx '          own-ci: true' "$work/owned/.github/workflows/test.yml" || fail "owned: the verdict lost own-ci: true"
  grep -q 'build-targets' "$work/owned/.github/workflows/test.yml" && fail "owned: build-targets was added from the Taskfile"
  grep -q "verdict@0123456789abcdef0123456789abcdef01234567 # main" "$work/owned/.github/workflows/test.yml" || fail "owned: the verdict pin was moved"
  caller plain
  gen plain
  grep -q 'own-ci: true' "$work/plain/.github/workflows/test.yml" && fail "plain: own-ci: true was added"
  return 0
}
# The verdict is written without the own-ci line.
break_file=tools/callers/generate.mjs
break_from="(ownCi ? '          own-ci: true\\n' : '')"
break_to="''"
