# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# --pending counts an input that lands before the callers do: with go-nightly's extra-checks pending, a
# nightly job moves to a task the nightly caller names, and the notes list the input as owed, whether or
# not the preset has the input by now.
check() {
  put repo/go.mod 'module example.com/pending'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '17 2 * * *'" \
    'jobs:' '  explorer:' '    runs-on: ubuntu-latest' '    timeout-minutes: 9' '    steps:' \
    '      - run: go run ./cmd/explorer'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --pending go-nightly:extra-checks --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local n=$work/repo/.github/workflows/nightly.yml
  grep -q 'uses: birdtable/ci/.github/workflows/go-nightly.yml@' "$n" ||
    { fail "nightly.yml: want a go-nightly call, got $(grep -c '' "$n") lines and no call"; return; }
  grep -qF -- 'nightly-explorer' "$n" || fail "nightly.yml: want extra-checks naming nightly-explorer, got $(grep 'extra-checks' "$n")"
  grep -qF -- 'nightly-explorer:' "$work/repo/Taskfile.yml" 2>/dev/null || fail "Taskfile.yml: want the task nightly-explorer"
  grep -qxF -- '- extra-checks on go-nightly' "$work/notes.md" || fail "the notes do not list extra-checks on go-nightly as owed"
}
# --pending is never read for the notes, so the input is not listed as owed.
break_file=tools/callers/generate.mjs
break_from='pending.includes(`${kind}:extra-checks`)'
break_to='false'
