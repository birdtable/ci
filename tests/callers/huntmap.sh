# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A dispatch-only file whose one job is a hunt becomes a go-flake-hunt caller, its inputs read from the job's
# go test line: the pattern, -count, -race and the systems. A runner go-flake-hunt does not take
# (macos-26-intel) is left out and said so, and a job over go-flake-hunt's 10 minutes becomes shards that
# run 10 minutes at most, keeping the runs in all.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
check() {
  put r/go.mod 'module example.com/r'
  put r/.github/workflows/flake-hunt.yml 'name: flake-hunt' 'on:' '  workflow_dispatch:' \
    'jobs:' '  flake:' '    runs-on: ${{ matrix.os }}' '    timeout-minutes: 25' '    strategy:' '      matrix:' \
    '        os: [ubuntu-latest, macos-26-intel]' '    steps:' \
    '      - run: go test -race -count=100 -run ^TestDial$ ./...'
  gen r
  local w=$work/r/.github/workflows/flake-hunt.yml
  grep -qF -- 'uses: birdtable/ci/.github/workflows/go-flake-hunt.yml@' "$w" || fail "flake-hunt.yml: not a go-flake-hunt call"
  grep -qE -- "^      test: '?\^TestDial\\$'?\$" "$w" || fail "flake-hunt.yml: the test pattern was not read"
  grep -qF -- "      count: '34'" "$w" || fail "flake-hunt.yml: count is not 34, the 100 runs over 3 shards"
  grep -qF -- '      shards: 3' "$w" || fail "flake-hunt.yml: a 25-minute job is not 3 shards"
  grep -qF -- '      race: true' "$w" || fail "flake-hunt.yml: -race was not read"
  grep -qF -- '      systems' "$w" && fail "flake-hunt.yml: systems is set, and macos-26-intel was the only other runner than the default"
  grep -qF -- '`macos-26-intel` isn' "$work/r.md" || fail "r.md: it does not say macos-26-intel is no hunt runner"
  grep -qF -- 'at most 10' "$work/r.md" || fail "r.md: it does not say a hunt job has at most 10 minutes"

  # A pattern that names a shell variable is no pattern the call can carry: the file stays as it is.
  put v/go.mod 'module example.com/v'
  put v/.github/workflows/flake-hunt.yml 'name: flake-hunt' 'on:' '  workflow_dispatch:' \
    'jobs:' '  hunt:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test -count=100 -run "$PATTERN" ./...'
  gen v
  grep -qF -- 'go-flake-hunt.yml@' "$work/v/.github/workflows/flake-hunt.yml" && fail "v flake-hunt.yml: a \$PATTERN became a call"
  grep -qF -- 'which names a variable' "$work/v.md" || fail "v.md: it does not say why the file is left"
}
break_file=tools/callers/generate.mjs
break_from="const HUNT_MINUTES = 10;"
break_to="const HUNT_MINUTES = 100;"
