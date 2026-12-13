# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# echo, export and set are bare shell only when they run nothing: one that holds a $( … ) or a
# backtick runs a command, and is named for a hand port when its job is dropped as go-lib's work.
check() {
  put sub/go.mod 'module example.com/sub'
  put sub/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' \
    '  sub:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' \
    '      - run: |' \
    '          GOOS=linux GOARCH=amd64 go build -o bin/srv ./cmd/srv' \
    '          echo "version $(./bin/srv --check-config)"' \
    '          export X=`./bin/srv --check`' \
    '          echo built'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" sub --notes sub.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -qF -- "| \`test.yml\` sub | go-lib's build-matrix" "$work/sub.md" ||
    fail "sub: the notes do not drop sub as go-lib's build-matrix"
  local ran c
  ran=$(grep -E -- '^- `test.yml` sub: it also ran' "$work/sub.md")
  for c in './bin/srv --check-config' './bin/srv --check`'; do
    grep -qF -- "$c" <<<"$ran" || fail "sub: To port by hand: want the command holding '$c' named, got '$ran'"
  done
  ! grep -qF -- 'echo built' <<<"$ran" || fail "sub: To port by hand: want a bare echo left out, got '$ran'"
}
# A line that starts with echo or export is bare whatever it holds, so the command inside goes unnamed.
break_file=tools/callers/generate.mjs
break_from="(runs(c) || !shell.test(c))"
break_to="(!shell.test(c))"
