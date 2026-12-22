# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A job on another system becomes an extra-check there, and its system is that entry's alone: checks-os,
# where each system is a static job for every domain, stays as the caller set it, set or not.
gen() { # $1 the case's folder, $2 its checks-os line, or nothing -> the caller written
  put "$1/go.mod" "module example.com/$1"
  put "$1/.github/workflows/test.yml" 'name: test' 'on:' '  pull_request:' 'jobs:' '  ci:' \
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main' ${2:+'    with:' "$2"} \
    '  link:' '    runs-on: ubuntu-24.04-arm' '    timeout-minutes: 5' '    steps:' '      - run: ./link.sh'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
  grep -E '^ +extra-checks: .*"systems":\["ubuntu-24.04-arm"\]' "$work/$1/.github/workflows/test.yml" >/dev/null ||
    fail "$1: want an extra-check on ubuntu-24.04-arm, got $(grep 'extra-checks' "$work/$1/.github/workflows/test.yml")"
}
check() {
  local got
  gen unset
  got=$(grep 'checks-os:' "$work/unset/.github/workflows/test.yml")
  [ -z "$got" ] || fail "unset: want no checks-os, got $got"
  gen set "      checks-os: '[\"ubuntu-latest\", \"windows-latest\"]'"
  got=$(grep 'checks-os:' "$work/set/.github/workflows/test.yml")
  [ "$got" = "      checks-os: '[\"ubuntu-latest\", \"windows-latest\"]'" ] || fail "set: want checks-os as it was, got $got"
}
# The old union: each entry's systems are added to checks-os.
break_file=tools/callers/generate.mjs
break_from="      // a static job for every domain.
      if (entries.length) settings['extra-checks'] = extraChecksValue(entries);"
break_to="      if (entries.length) {
        const os = new Set(JSON.parse(settings['checks-os'] ?? '[\"ubuntu-latest\"]'));
        for (const e of entries) e.systems.forEach((s) => os.add(s));
        if (os.size > 1 || !os.has('ubuntu-latest')) settings['checks-os'] = JSON.stringify([...os]).replace(/\",\"/g, '\", \"');
        settings['extra-checks'] = extraChecksValue(entries);
      }"
