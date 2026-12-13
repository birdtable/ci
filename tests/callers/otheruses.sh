# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A generic job dropped as go-lib's build-matrix names each uses: step it ran for a hand port, but the
# checkout, Go and cache set-up go-lib does itself: an action that runs a journey is never dropped with
# the build beside it.
check() {
  put act/go.mod 'module example.com/act'
  put act/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  act:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - uses: actions/checkout@v4' \
    '      - uses: actions/setup-go@v5' \
    '      - run: GOOS=linux GOARCH=amd64 go build -o bin/srv ./cmd/srv' \
    '      - uses: ./.github/actions/journey' \
    '        with: {binary: bin/srv}'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" act --notes act.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -qF -- "| \`test.yml\` act | go-lib's build-matrix" "$work/act.md" ||
    fail "act: the notes do not drop act as go-lib's build-matrix"
  local ran
  ran=$(grep -E -- '^- `test.yml` act: it also ran' "$work/act.md")
  grep -qF -- 'uses: ./.github/actions/journey' <<<"$ran" ||
    fail "act: To port by hand: want the journey action named, got '$ran'"
  ! grep -qE -- 'actions/(checkout|setup-go)' <<<"$ran" ||
    fail "act: To port by hand: want no set-up action named, got '$ran'"
}
# Only run: steps are read, so an action beside the build is dropped with it, unnamed.
break_file=tools/callers/generate.mjs
break_from=", ...uses])]"
break_to="])]"
