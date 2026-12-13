# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A dispatch-only hunt file that calls go-flake-hunt with inputs of its own is a caller, though no
# preset's shape fits it: the generator leaves it but for the standard concurrency block, whatever
# reason it gives for leaving it. A file with a job of its own is left byte for byte.
gen() { # $1 the case's folder under work
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" "$1" --notes "$1.md") >"$work/$1.log" 2>&1 || status=$?
  [ "$status" = 0 ] || fail "$1: exit status: want 0, got $status: $(tr '\n' '|' <"$work/$1.log")"
}
check() {
  local hunt=birdtable/ci/.github/workflows/go-flake-hunt.yml@2e0297273e59374bf76f8d15ae58c274c8b42cd6
  put r/go.mod 'module example.com/r'
  put r/.github/workflows/flake-hunt.yml 'name: flake-hunt' 'on:' '  workflow_dispatch:' '    inputs:' '      test:' \
    '        required: true' '      count:' "        default: '20'" \
    'concurrency:' '  group: flake-hunt-${{ github.run_id }}' '  cancel-in-progress: false' 'permissions:' '  contents: read' \
    'jobs:' '  hunt:' "    uses: $hunt" '    with:' '      test: ${{ inputs.test }}' '      count: ${{ inputs.count }}'
  gen r
  local w=$work/r/.github/workflows got std
  got=$("${YQ:-yq}" -o=json -I=0 '.concurrency' "$w/flake-hunt.yml")
  std=$(STEM=flake-hunt "${YQ:-yq}" -o=json -I=0 '.concurrency | .group |= sub("@FILE@"; strenv(STEM))' "$CI/actions/verdict/concurrency.yml")
  [ "$got" = "$std" ] || fail "flake-hunt.yml: want the standard concurrency block, got $got"
  grep -q 'group: flake-hunt-\$' "$w/flake-hunt.yml" && fail "flake-hunt.yml: its own group is still there"
  grep -qF -- "uses: $hunt" "$w/flake-hunt.yml" || fail "flake-hunt.yml: the hunt call changed"
  grep -qF -- '      count: ${{ inputs.count }}' "$w/flake-hunt.yml" || fail "flake-hunt.yml: its with: changed"
}
# A dispatch-only hunt file keeps its own block.
break_file=tools/callers/generate.mjs
break_from="      const own = standardBlockOnly(file, wf);"
break_to="      const own = null;"
