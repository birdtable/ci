# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Every caller is written with birdtable/ci's standard concurrency block (actions/verdict/concurrency.yml)
# and no other: a file's own block, which here cancels nothing on the go-lib caller and keys
# by ref alone on the public-text one, is replaced, and the notes name each block replaced. A file with
# no block of its own (the nightly) gets the standard one too.
check() {
  put repo/go.mod 'module example.com/concurrency'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' '  push:' '    branches: [main]' \
    'concurrency:' '  group: unit-${{ github.head_ref }}' '  cancel-in-progress: false' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put repo/.github/workflows/public-text.yml 'name: public-text' 'on: [pull_request]' 'concurrency:' \
    '  group: public-text-${{ github.ref }}' '  cancel-in-progress: true' 'jobs:' '  public-text:' \
    '    uses: birdtable/ci/.github/workflows/public-text.yml@main'
  put repo/.github/workflows/nightly.yml 'name: nightly' 'on:' '  schedule:' "    - cron: '0 3 * * *'" \
    'jobs:' '  night:' '    uses: birdtable/ci/.github/workflows/go-nightly.yml@main'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local w=$work/repo/.github/workflows std name got
  for name in test.yml public-text.yml nightly.yml; do
    grep -q 'uses: birdtable/ci/' "$w/$name" || { fail "$name: want a preset call"; continue; }
    [ "$(grep -c '^concurrency:' "$w/$name")" = 1 ] || fail "$name: want one concurrency: block, got $(grep -c '^concurrency:' "$w/$name")"
    got=$("${YQ:-yq}" -o=json -I=0 '.concurrency' "$w/$name")
    std=$(STEM=${name%.yml} "${YQ:-yq}" -o=json -I=0 '.concurrency | .group |= sub("@FILE@"; strenv(STEM))' "$CI/actions/verdict/concurrency.yml")
    [ "$got" = "$std" ] || fail "$name: want the standard concurrency block named for ${name%.yml}, got $got"
  done
  for name in test.yml public-text.yml; do
    grep -qF -- "concurrency: \`$name\`'s own block" "$work/notes.md" ||
      fail "the notes do not name $name's own block as replaced: $(grep -i concurrency "$work/notes.md" | tr '\n' '|')"
  done
  ! grep -qF -- 'concurrency: `nightly.yml`' "$work/notes.md" || fail "the notes name nightly.yml, which had no block to replace"
}
# A block keyed by ref alone, which cancels a push to main too, written in place of the standard one.
break_file=tools/callers/generate.mjs
break_from="STANDARD_TEXT.slice(STANDARD_TEXT.search(/^concurrency:/m)).split('@FILE@').join(stemOf(file));"
break_to="'concurrency:\\n  group: \${{ github.ref }}\\n  cancel-in-progress: true\\n';"
