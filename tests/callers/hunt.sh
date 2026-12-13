# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A workflow the generator leaves for a go-flake-hunt call (a scheduled hunt, or a go-lib caller with a
# hunt job) is a caller already, so it takes the standard concurrency block and nothing else of it
# changes. A file with a job of its own, or one that already has the block, is left byte for byte.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
check() {
  local hunt=birdtable/ci/.github/workflows/go-flake-hunt.yml@2e0297273e59374bf76f8d15ae58c274c8b42cd6
  put r/go.mod 'module example.com/r'
  put r/.github/workflows/flake-hunt.yml 'name: flake-hunt' 'on:' '  schedule:' "    - cron: '0 3 * * *'" \
    'concurrency:' '  group: hunt' '  cancel-in-progress: false' 'permissions:' '  contents: read' \
    'jobs:' '  hunt:' "    uses: $hunt" '    with:' '      test: .'
  put r/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'concurrency:' '  group: test-${{ github.ref }}' \
    '  cancel-in-progress: true' 'permissions:' '  contents: read' 'jobs:' '  hunt:' "    uses: $hunt" '    with:' '      test: .'
  gen r
  local w=$work/r/.github/workflows f
  for f in flake-hunt test; do
    got=$("${YQ:-yq}" -o=json -I=0 '.concurrency' "$w/$f.yml")
    std=$(STEM=$f "${YQ:-yq}" -o=json -I=0 '.concurrency | .group |= sub("@FILE@"; strenv(STEM))' "$CI/actions/verdict/concurrency.yml")
    [ "$got" = "$std" ] || fail "$f.yml: want the standard concurrency block, got $got"
    grep -q 'group: hunt\|group: test-' "$w/$f.yml" && fail "$f.yml: its own group is still there"
    grep -qF -- "uses: $hunt" "$w/$f.yml" || fail "$f.yml: the hunt call changed"
  done
  grep -qx '      test: \.' "$w/flake-hunt.yml" || fail "flake-hunt.yml: its with: changed"

  # A file with a job of its own is left as it was.
  put s/go.mod 'module example.com/s'
  put s/.github/workflows/flake-hunt.yml 'name: flake-hunt' 'on:' '  schedule:' "    - cron: '0 3 * * *'" \
    'concurrency:' '  group: hunt' 'permissions:' '  contents: read' 'jobs:' '  mine:' '    runs-on: ubuntu-latest' \
    '    steps:' '      - run: echo hunt' '  hunt:' "    uses: $hunt"
  cp "$work/s/.github/workflows/flake-hunt.yml" "$work/s.before"
  gen s
  cmp -s "$work/s.before" "$work/s/.github/workflows/flake-hunt.yml" || fail "s: a file with a job of its own was changed"
}
# A hunt caller keeps its own block.
break_file=tools/callers/generate.mjs
break_from="  if (!thin ||"
break_to="  if (true ||"
