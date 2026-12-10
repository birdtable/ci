# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# With YQ unset, the generator reads YAML with the yq tools/callers/yq.lock pins for this system, kept
# in the user's cache: other bytes at that path are refused, never run; the pinned bytes are used with
# no fetch; and a yq on PATH is not looked at. The pinned bytes here are $YQ's, which must be the yq
# yq.lock pins for this system (standard-test's is; so is the Mac's, at the same version).
gen() { # $1 the cache folder; runs the generator over $work/repo with YQ unset and a yq on PATH that fails
  status=0
  (cd "$work" && env -i PATH="$work/onpath:$PATH" HOME="$work/home" XDG_CACHE_HOME="$1" \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
}
check() {
  local sum row version asset bin
  put repo/go.mod 'module example.com/yq'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' 'jobs:' '  unit:' \
    '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  put onpath/yq '#!/bin/sh' 'echo "a yq on PATH ran" >&2' 'exit 3'
  chmod +x "$work/onpath/yq"
  sum=$( (sha256sum "$YQ" 2>/dev/null || shasum -a 256 "$YQ") | awk '{ print $1 }')
  row=$(awk -v s="$sum" '$3 == s { print $1, $2 }' "$CI/tools/callers/yq.lock")
  [ -n "$row" ] || { fail "YQ ($YQ) is not a yq yq.lock pins: sha256 $sum"; return; }
  read -r version asset <<<"$row"
  bin=birdtable-ci/yq-$version/$asset

  put "bad/$bin" 'not yq'
  chmod +x "$work/bad/$bin"
  gen "$work/bad"
  [ "$status" = 1 ] || { fail "other bytes in the cache: exit status: want 1, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -q "generate: refused: $work/bad/$bin is not the yq yq.lock pins" "$work/log" ||
    fail "other bytes in the cache: want them refused, got: $(tr '\n' '|' <"$work/log")"

  mkdir -p "$work/good/$(dirname "$bin")"
  cp "$YQ" "$work/good/$bin"
  gen "$work/good"
  [ "$status" = 0 ] || { fail "the pinned yq in the cache: exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  grep -q 'fetched' "$work/log" && fail "the pinned yq in the cache: want it used, not fetched again"
  grep -q 'a yq on PATH ran' "$work/log" && fail "a yq on PATH ran"
  [ -f "$work/repo/Taskfile.yml" ] || fail "the pinned yq in the cache: no Taskfile written"
}
# The cache is trusted as it is: other bytes at the pinned path run as yq.
break_file=tools/callers/generate.mjs
break_from='    if (got !== sum) throw new Error(`generate: refused: ${bin} is not'
break_to='    if (false) throw new Error(`generate: refused: ${bin} is not'
