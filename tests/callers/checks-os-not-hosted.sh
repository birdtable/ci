# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job on a label GitHub does not host: go-lib refuses it in extra-checks unless checks-os or runner names it,
# so the generator adds it to checks-os, and says so. One that checks-os or runner names already is not added.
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
  gen unset '[team-8core]'
  want_os unset '["ubuntu-latest", "team-8core"]'
  grep -qF 'checks-os: `team-8core` added' "$work/unset.md" || fail "unset: the notes do not name the label added"
  gen set '[team-8core]' "      checks-os: '[\"windows-latest\"]'"
  want_os set '["windows-latest", "team-8core"]'
  gen named '[team-8core]' "      checks-os: '[\"team-8core\"]'"
  want_os named '["team-8core"]'
  gen runner '[team-8core]' '      runner: team-8core'
  want_os runner ''
}
break_file=tools/callers/generate.mjs
break_from='if (unhosted.length && hasInput'
break_to='if (false && hasInput'
