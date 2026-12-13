# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A go-lib caller is written with `proof-from-label: true`, and a release-tier caller with `label` among
# its `proof-sources`, so a release after a change to workflows alone, which the push run skips, is proved
# by the pull request's ci:full run. A file that already names proof-sources keeps its entries and gains label.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
repo() { # $1 the case's folder, $2 the release-tier's own proof-sources line, or nothing
  put "$1/go.mod" "module example.com/$1"
  put "$1/.github/workflows/test.yml" \
    "# .github/workflows/test.yml: the go-lib preset, written by birdtable/ci tools/callers from this file's" \
    '# earlier jobs. What each job does and every setting: birdtable/ci docs/go-lib.md' \
    'name: test' 'on:' '  pull_request:' 'permissions:' '  contents: read' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  verdict:' '    if: always()' '    needs: [ci]' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - uses: birdtable/ci/actions/verdict@0123456789abcdef0123456789abcdef01234567 # main' \
    '        with:' '          needs: ${{ toJSON(needs) }}' '          proof: true'
  put "$1/.github/workflows/release-tier.yml" \
    'name: release-tier' 'on:' '  workflow_dispatch:' '    inputs:' '      sha:' '        type: string' \
    'permissions:' '  contents: read' '  actions: read' 'jobs:' '  proof:' \
    '    uses: birdtable/ci/.github/workflows/go-release-proof.yml@main' '    with:' \
    '      workflow-paths: '"'"'[".github/workflows/test.yml"]'"'"'' ${2:+"$2"}
}
check() {
  repo fresh
  gen fresh
  grep -qx '      proof-from-label: true' "$work/fresh/.github/workflows/test.yml" || fail "fresh: test.yml has no proof-from-label: true"
  grep -qxE "      proof-sources: '?batch,push,nightly,merge_group,label'?" "$work/fresh/.github/workflows/release-tier.yml" || fail "fresh: release-tier.yml's proof-sources has no label"
  repo own '      proof-sources: batch,nightly'
  gen own
  grep -qxE "      proof-sources: '?batch,nightly,label'?" "$work/own/.github/workflows/release-tier.yml" || fail "own: proof-sources is not its own entries and label"
  return 0
}
# test.yml is written without proof-from-label.
break_file=tools/callers/generate.mjs
break_from="settings['proof-from-label'] = true;"
break_to=";"
