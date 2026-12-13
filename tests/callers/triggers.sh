# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A test caller runs on skein's triggers and no other (actions/verdict/test-caller.yml): a push to more
# branches than main, a schedule, a dispatch and a pull_request type beyond skein's are each not carried,
# and the notes name each. Its ci job's if: is what decides what runs.
check() {
  put repo/go.mod 'module example.com/triggers'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  push:' "    branches: [main, 'red/**']" \
    '  pull_request:' '    types: [opened, edited]' '  schedule:' "    - cron: '41 4 * * 1'" \
    '  workflow_dispatch:' '    inputs:' '      level:' '        type: string' '        default: full' \
    'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local t=$work/repo/.github/workflows/test.yml shape=$CI/actions/verdict/test-caller.yml got want line
  grep -q 'uses: birdtable/ci/.github/workflows/go-lib.yml@' "$t" || { fail "test.yml: want a go-lib call"; return; }
  got=$("${YQ:-yq}" -o=json -I=0 '.on' "$t")
  want=$("${YQ:-yq}" -o=json -I=0 '.on' "$shape")
  [ "$got" = "$want" ] || fail "test.yml: want skein's on: $want, got $got"
  got=$("${YQ:-yq}" -r '.jobs.ci.if' "$t")
  want=$("${YQ:-yq}" -r '.["ci-if"]' "$shape")
  [ "$got" = "$want" ] || fail "test.yml: want ci's if: to be the test caller's ci-if, got $got"
  got=$("${YQ:-yq}" -r '.jobs.verdict.if' "$t")
  want=$("${YQ:-yq}" -r '.["verdict-if"]' "$shape")
  [ "$got" = "$want" ] || fail "test.yml: want verdict's if: to be the test caller's verdict-if, got $got"
  for line in '`test.yml`: `schedule`, `workflow_dispatch` are not carried' \
    '`test.yml`: its push trigger becomes a push to main, which runs nothing'; do
    grep -qF -- "$line" "$work/notes.md" || fail "the notes do not say '$line': $(tr '\n' '|' <"$work/notes.md")"
  done
}
# The schedule is carried, as it was before skein's shape, so the caller runs on a trigger skein's does not.
break_file=tools/callers/generate.mjs
break_from="    out.text = TEST_ON;"
break_to="    out.text = TEST_ON + emit(2, 'schedule', t.schedule);"
