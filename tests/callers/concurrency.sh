# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A caller keeps its file's concurrency block as it was: the group and cancel-in-progress a run cancels
# by are never replaced, on the go-lib caller or on the public-text one.
check() {
  put repo/go.mod 'module example.com/concurrency'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'concurrency:' \
    '  group: unit-${{ github.head_ref }}' '  cancel-in-progress: false' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'concurrency:' \
    '  group: public-text-${{ github.ref }}' '  cancel-in-progress: true' 'jobs:' '  public-text:' \
    '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-lib:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows f want
  for f in test.yml:unit-'${{ github.head_ref }}':false public-text.yml:public-text-'${{ github.ref }}':true; do
    IFS=: read -r name group cancel <<<"$f"
    grep -q 'uses: birdtable/ci/' "$w/$name" || { fail "$name: want a preset call"; continue; }
    for want in "  group: '$group'" "  cancel-in-progress: $cancel"; do
      grep -qxF -- "$want" "$w/$name" || fail "$name: want '$want', got $(grep -A2 '^concurrency:' "$w/$name" | tr '\n' '|')"
    done
  done
}
# The file's own concurrency is never read, so each caller gets a group of the generator's.
break_file=tools/callers/generate.mjs
break_from="const concurrencyOf = (wf) => (wf?.concurrency === undefined ? '' : emit(0, 'concurrency', wf.concurrency));"
break_to="const concurrencyOf = () => '';"
