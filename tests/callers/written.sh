# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The generator run again over a caller it wrote changes nothing: the standard concurrency block and
# its comment, the comment lines above a with: entry, an entry's trailing comment, and a value's own
# quoting are all kept as written, and the notes name no block replaced.
check() {
  local wf=(
    '# .github/workflows/test.yml: the go-lib preset, written by birdtable/ci tools/callers from this file'"'"'s'
    '# earlier jobs. What each job does and every setting: birdtable/ci docs/go-lib.md'
    'name: test'
    "on:"
    "  pull_request:"
    "    types: [labeled, ready_for_review, synchronize]"
    "  merge_group:"
    "  push:"
    "    branches: [main]"
    "# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of"
    "# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each"
    "# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md"
    "concurrency:"
    "  group: >-"
    "    \${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('test-release-{0}', github.ref_name)"
    "    || github.event_name != 'pull_request' && format('test-{0}', github.run_id)"
    "    || github.event.action == 'labeled' && !contains(fromJSON('[\"ci:full\",\"ci:os\",\"ci:race-all\"]'), github.event.label.name) && format('test-label-{0}', github.run_id)"
    "    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('test-unread-{0}', github.run_id)"
    "    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('test-{0}', github.ref)"
    "    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('test-ci-full-{0}', github.ref)"
    "    || format('test-{0}', github.run_id) }}"
    "  cancel-in-progress: \${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}"
    'permissions:'
    '  contents: read'
    'jobs:'
    '  ci:'
    "    if: \${{ !github.event.repository.private && (github.event_name == 'merge_group' || github.event_name == 'pull_request' && !(github.event.action == 'labeled' && !contains(fromJSON('[\"ci:full\",\"ci:os\",\"ci:race-all\"]'), github.event.label.name)) && (contains(github.event.pull_request.labels.*.name, 'ci:full') || startsWith(github.head_ref, 'drain-') && github.event.pull_request.draft != true && github.event.action != 'synchronize')) }}"
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '    with:'
    '      select: "off"'
    '      task: ci # the Taskfile'"'"'s own entry point'
    '      # The whole history: the lint reads issues.new-from-rev, and is red on a shallow clone.'
    '      fetch-depth: 0'
    "      build-targets: '[\"darwin/arm64\", \"windows/amd64\"]'"
    '      proof-from-label: true'
    '  verdict:'
    "    name: \${{ github.event_name == 'pull_request' && github.event.action == 'labeled' && !contains(fromJSON('[\"ci:full\",\"ci:os\",\"ci:race-all\"]'), github.event.label.name) && 'verdict-label' || 'verdict' }}"
    "    if: \${{ !github.event.repository.private && always() && github.event_name != 'push' }}"
    '    needs: [ci]'
    '    runs-on: ubuntu-latest'
    '    timeout-minutes: 5'
    '    steps:'
    "      - uses: birdtable/ci/actions/verdict@main"
    '        with:'
    '          needs: ${{ toJSON(needs) }}'
    "          other-label: \${{ github.event_name == 'pull_request' && github.event.action == 'labeled' && !contains(fromJSON('[\"ci:full\",\"ci:os\",\"ci:race-all\"]'), github.event.label.name) }}"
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
  ! grep -q '^- concurrency:' "$work/again.md" || fail "again: the notes name the standard block as replaced"
}
# A with: entry the move leaves as it was is written afresh, so its quoting and trailing comment go.
break_file=tools/callers/generate.mjs
break_from="if (was && same(was.value, settings[k])) return was.text;"
break_to="if (false) return was.text;"
