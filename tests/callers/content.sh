# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A content caller with a push to main: an old verdict job, named gate here, is written again, not
# moved to a task that content has no input to run (which would keep the file as it is); the file takes
# the standard concurrency block, under which a run on main keeps a group of its own, so the next push
# never cancels it while it waits (tests/callers/standard.sh); a sha pin keeps its `# main`.
check() {
  local sha=abee660db6d86480e63d2519a4b0cd3f7f4935eb
  put repo/.github/workflows/ci.yml 'name: ci' 'on:' '  pull_request:' '  push:' '    branches: [main]' \
    'permissions:' '  contents: read' 'jobs:' '  ci:' \
    "    uses: birdtable/ci/.github/workflows/content.yml@$sha # main" '    with:' \
    '      prepare: .github/ci/prepare.sh' '  gate:' '    if: always()' '    needs: [ci]' \
    '    runs-on: ubuntu-latest' '    steps:' \
    "      - uses: birdtable/ci/actions/verdict@$sha" '        with:' '          needs: ${{ toJSON(needs) }}'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows/ci.yml
  ! grep -q 'check-gate' "$work/repo/Taskfile.yml" 2>/dev/null || fail "Taskfile.yml: want no task for the gate job, got check-gate"
  grep -qF -- '| `ci.yml` gate | written again: the verdict action at a commit |' "$work/notes.md" ||
    fail "the notes do not say the gate job was written again"
  [ "$("${YQ:-yq}" -o=json -I=0 '.concurrency' "$w")" = "$("${YQ:-yq}" -o=json -I=0 '.concurrency | .group |= sub("@FILE@"; "ci")' "$CI/actions/verdict/concurrency.yml")" ] ||
    fail "ci.yml: want the standard concurrency block named for ci, whose group for a run on main is its own, got $(grep -A3 '^concurrency:' "$w" | tr '\n' '|')"
  grep -qF -- "content.yml@$sha # main" "$w" || fail "ci.yml: want the pin to keep # main, got $(grep 'content.yml@' "$w")"
}
# The gate job, by a name the presets do not know, is moved to a task like any other.
break_file=tools/callers/generate.mjs
break_from='verdict|nightly-report)@/.exec'
break_to='verdict|nightly-report)@NEVER/.exec'
