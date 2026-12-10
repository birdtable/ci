# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A generic job that an input on main takes is dropped, and every command it ran besides its generic
# work is named for a hand port: a command chained after the build on one line, one after a cd, and
# one inside a loop's body are each named, never dropped with the line that holds the build.
gen() { # gen <dir>: the generator over $work/<dir>, its notes to $work/<dir>.md
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"; return 1; }
}
check() {
  put mixed/go.mod 'module example.com/mixed'
  put mixed/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  e2e:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - run: GOOS=linux GOARCH=amd64 go build -o bin/srv ./cmd/srv && ./bin/srv --selftest' \
    '      - run: cd e2e && go test ./...' \
    '  smoke:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - run: for p in linux/amd64; do GOOS=${p%/*} GOARCH=${p#*/} go build -o srv ./cmd/srv; ./srv --smoke; done' \
    '  lint-os:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - run: GOOS=windows go tool golangci-lint run ./... && go test -run Lint ./lint/...'
  gen mixed || return
  local j
  for j in e2e smoke lint-os; do
    grep -qF -- "| \`test.yml\` $j | go-lib's" "$work/mixed.md" || fail "mixed: the notes do not drop $j as go-lib's work"
  done
  for j in 'e2e:./bin/srv --selftest' 'e2e:go test ./...' 'smoke:./srv --smoke' 'lint-os:go test -run Lint ./lint/...'; do
    grep -E -- "^- \`test.yml\` ${j%%:*}: it also ran" "$work/mixed.md" | grep -qF -- "\`${j#*:}\`" ||
      fail "mixed: To port by hand: want \`${j#*:}\` named for ${j%%:*}, got $(grep -E "^- \`test.yml\` ${j%%:*}:" "$work/mixed.md" | tr '\n' '|')"
  done
  ! grep -E -- '^- `test.yml` [a-z-]+: it also ran' "$work/mixed.md" | grep -qE -- '`(cd e2e|done|for p in [^`]*|GOOS=[^`]*go build[^`]*)`' ||
    fail "mixed: To port by hand: want no shell nor build named, got $(grep -E 'it also ran' "$work/mixed.md" | tr '\n' '|')"
}
# A line is one command, so a command chained after the build goes with it, unnamed.
break_file=tools/callers/generate.mjs
break_from="String(s.run ?? '').split(/\n|&&|\|\||;|\|/)"
break_to="String(s.run ?? '').split('\n')"
