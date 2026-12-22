# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job on a label GitHub does not host and on one it does: the first alone goes to checks-os, where each system is
# a static job for every domain, and the entry names both.
gen() { # $1 the case's folder, $2 the job's runners, a YAML list, $3 a with: line, or nothing -> the caller written
  put "$1/go.mod" "module example.com/$1"
  put "$1/.github/workflows/test.yml" 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' ${3:+'    with:' "$3"} \
    '  link:' '    strategy:' '      matrix:' "        os: $2" '    runs-on: ${{ matrix.os }}' '    timeout-minutes: 5' \
    '    steps:' '      - run: ./link.sh'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
want_os() { # $1 the case's folder, $2 the checks-os value wanted, or nothing
  local got
  got=$(sed -n "s/^      checks-os: '\(.*\)'$/\1/p" "$work/$1/.github/workflows/test.yml")
  [ "$got" = "$2" ] || fail "$1: want checks-os '$2', got '$got'"
}
check() {
  gen beside '[ubuntu-24.04-arm, team-8core, xcode-27]'
  want_os beside '["ubuntu-latest", "team-8core"]'
  grep -qF '"systems":["ubuntu-24.04-arm","team-8core","xcode-27"]' "$work/beside/.github/workflows/test.yml" ||
    fail "beside: want an extra-check on all three, got $(grep 'extra-checks' "$work/beside/.github/workflows/test.yml")"
}
break_file=tools/callers/generate.mjs
break_from='!HOSTED.has(s) && '
break_to=''
