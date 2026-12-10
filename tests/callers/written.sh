# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The generator run again over a caller it wrote changes nothing: the comment lines above the
# concurrency block and above a with: entry, an entry's trailing comment, and a value's own quoting
# are all kept as written.
check() {
  local wf=(
    '# .github/workflows/test.yml: the go-lib preset, written by birdtable/ci tools/callers from this file'"'"'s'
    '# earlier jobs. What each job does and every setting: birdtable/ci docs/go-lib.md'
    'name: test'
    'on:'
    '  pull_request:'
    '    types: [opened, synchronize, reopened, ready_for_review, labeled]'
    '  workflow_dispatch:'
    '# One run at a time for each ref.'
    'concurrency:'
    '  group: test-${{ github.ref }}'
    '  cancel-in-progress: true'
    'permissions:'
    '  contents: read'
    'jobs:'
    '  ci:'
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '    with:'
    '      select: "off"'
    '      task: ci # the Taskfile'"'"'s own entry point'
    '      # The whole history: the lint reads issues.new-from-rev, and is red on a shallow clone.'
    '      fetch-depth: 0'
    "      build-targets: '[\"darwin/arm64\", \"windows/amd64\"]'"
    '  verdict:'
    '    if: always()'
    '    needs: [ci]'
    '    runs-on: ubuntu-latest'
    '    timeout-minutes: 5'
    '    steps:'
    "      # A commit of birdtable/ci's main, which Dependabot moves on."
    "      - uses: birdtable/ci/actions/verdict@$(grep -oE 'actions/verdict@[0-9a-f]{40}' "$CI/docs/go-lib.md" | head -1 | cut -d@ -f2) # main"
    '        with:'
    '          needs: ${{ toJSON(needs) }}'
  )
  put again/go.mod 'module example.com/again'
  put again/.github/workflows/test.yml "${wf[@]}"
  cp "$work/again/.github/workflows/test.yml" "$work/was.yml"
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" again --notes again.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  diff "$work/was.yml" "$work/again/.github/workflows/test.yml" >"$work/diff" ||
    fail "again: want test.yml as it was, got $(tr '\n' '|' <"$work/diff")"
}
# A with: entry the move leaves as it was is written afresh, so its quoting and trailing comment go.
break_file=tools/callers/generate.mjs
break_from="if (was && same(was.value, settings[k])) return was.text;"
break_to="if (false) return was.text;"
