# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# build-targets is every GOOS/GOARCH pair the repository's own vet and build loops cover: a Taskfile
# for: list, a for: matrix, a for: var, a GOOS=… GOARCH=… literal, and a `for … in` loop of the pull
# request file's run steps, sorted, each once. A loop over GOOS alone names no pair. A call that set
# build-targets keeps its own list.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --pending go-lib:extra-checks --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
targets() { # $1 the case's folder: the build-targets line of its test.yml
  grep '^      build-targets:' "$work/$1/.github/workflows/test.yml" || printf '<none>'
}
check() {
  local wf=(
    'name: test'
    'on:'
    '  pull_request:'
    'jobs:'
    '  ci:'
    '    uses: birdtable/ci/.github/workflows/go-lib.yml@main'
    '  cross:'
    '    runs-on: ubuntu-latest'
    '    steps:'
    '      - run: |'
    '          for p in darwin/arm64 linux/arm64; do'
    '            GOOS=${p%/*} GOARCH=${p#*/} go build ./...'
    '          done'
  )
  local tf=(
    "version: '3'"
    'vars:'
    '  PORTS: plan9/amd64 linux/arm64'
    'tasks:'
    '  vet:'
    '    cmds:'
    '      - for: [freebsd/amd64, linux/arm64]'
    '        cmd: GOOS={{dir .ITEM}} GOARCH={{base .ITEM}} go vet ./...'
    '      - for: { matrix: { OS: [netbsd], ARCH: [arm64] } }'
    '        cmd: GOOS={{.ITEM.OS}} GOARCH={{.ITEM.ARCH}} go vet ./...'
    '      - for: {var: PORTS}'
    '        cmd: GOOS={{dir .ITEM}} GOARCH={{base .ITEM}} go build ./...'
    '      - cmd: GOOS=linux GOARCH=mips64le go vet ./...'
    '      - for: [openbsd, dragonfly]'
    '        cmd: GOOS={{.ITEM}} go vet ./...'
    '      - for: [solaris/amd64]'
    '        cmd: GOOS={{dir .ITEM}} GOARCH={{base .ITEM}} go test ./...'
  )
  put loops/go.mod 'module example.com/loops'
  put loops/.github/workflows/test.yml "${wf[@]}"
  put loops/Taskfile.yml "${tf[@]}"
  gen loops
  local want='      build-targets: '\''["darwin/arm64", "freebsd/amd64", "linux/arm64", "linux/mips64le", "netbsd/arm64", "plan9/amd64"]'\'''
  [ "$(targets loops)" = "$want" ] || fail "loops: want $want, got $(targets loops)"
  grep -qF -- '- build-targets: 6 GOOS/GOARCH pairs' "$work/loops.md" || fail "loops: the notes name no build-targets line"

  put own/go.mod 'module example.com/own'
  put own/.github/workflows/test.yml "${wf[@]:0:6}" '    with:' "      build-targets: '[\"linux/riscv64\"]'"
  put own/Taskfile.yml "${tf[@]}"
  gen own
  want='      build-targets: '\''["linux/riscv64"]'\'''
  [ "$(targets own)" = "$want" ] || fail "own: want $want, got $(targets own)"

  put none/go.mod 'module example.com/none'
  put none/.github/workflows/test.yml "${wf[@]:0:6}"
  gen none
  [ "$(targets none)" = '<none>' ] || fail "none: want no build-targets, got $(targets none)"
  grep -qF -- 'no GOOS/GOARCH list found' "$work/none.md" || fail "none: the notes do not say no list was found"
}
# A for: list of pairs is read as none.
break_file=tools/callers/generate.mjs
break_from='if (Array.isArray(spec)) return spec.map(String).filter((s) => PAIR.test(s));'
break_to='if (Array.isArray(spec)) return [];'
