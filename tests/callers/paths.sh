# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A moved extra-checks entry runs on no fewer pull requests than its old job did: it names paths, the
# file's own pull_request paths where go-lib's globs read them the same, and every file ("**") where
# they do not (paths-ignore) or where the job had none. A job's own if: is named for a hand look.
gen() { # gen <dir>: the generator over $work/<dir>, its notes to $work/<dir>.md
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return 1; }
}
extra() { # extra <dir>: the caller's extra-checks value as JSON
  "${YQ:-yq}" '.jobs.ci.with["extra-checks"]' "$work/$1/.github/workflows/test.yml"
}
check() {
  local x
  put narrow/go.mod 'module example.com/narrow'
  put narrow/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' "    paths: ['api/**', '**.go', go.mod]" \
    'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' \
    '  api-check:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: make api'
  gen narrow || return
  x=$(extra narrow)
  [ "$(jq -c '[.[] | if type == "object" then {(.task): .paths} else {(.): null} end] | add' <<<"$x")" = '{"check-unit":["api/**","**.go","go.mod"],"check-api-check":["api/**","**.go","go.mod"]}' ] ||
    fail "narrow: want each entry at the file's own paths, got $x"

  put every/go.mod 'module example.com/every'
  put every/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' "    paths-ignore: ['docs/**']" \
    'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...' \
    '  lint-extra:' "    if: github.event.pull_request.draft == false" '    runs-on: ubuntu-latest' \
    '    timeout-minutes: 5' '    steps:' '      - run: make lint-extra' \
    '  gate-lists:' '    runs-on: ubuntu-latest' '    timeout-minutes: 5' '    steps:' '      - run: make gate-lists'
  gen every || return
  x=$(extra every)
  [ "$(jq -c '[.[] | if type == "object" then {(.task): .paths} else {(.): null} end] | add' <<<"$x")" = '{"check-unit":["**"],"check-lint-extra":["**"],"check-gate-lists":["**"]}' ] ||
    fail "every: want each entry on every file, got $x"
  grep -qF "pull_request's paths-ignore has no form in go-lib's globs" "$work/every.md" ||
    fail "every: the notes do not name the paths-ignore the entries do not keep"
  grep -qF 'the job ran only `if: github.event.pull_request.draft == false`' "$work/every.md" ||
    fail "every: the notes do not name lint-extra's if:"
  # go-lib's own rules for the value (go-lib/settings.sh): each paths a non-empty list of globs with no space.
  jq -e 'all(.[]; type == "object" and (.paths | type == "array" and length > 0 and all(.[]; test("\\A[^\\s[:cntrl:]]+\\z"))))' \
    <<<"$x" >/dev/null || fail "every: extra-checks holds an entry go-lib reads as code-only: $x"
}
# No paths: go-lib runs the entries only when a change reaches code, fewer pull requests than before.
break_file=tools/callers/generate.mjs
break_from="      const paths = kind === 'go-lib' ? pathsOf(wf, job, flags) : undefined;"
break_to="      const paths = undefined;"
