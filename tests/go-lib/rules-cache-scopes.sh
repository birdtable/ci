# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The cache's scopes in go-lib.yml: a job that reads the cache asks for a scope the plan gives go-nightly.yml's
# cache-write. Red, each naming the job: a job whose scope is gone, one nobody writes, in a plain word or in the
# expression, a new job with none, and a name on go-lib's own list of cold jobs whose scope is written or that is
# gone. The list is go-lib's: live and deps, cold in go-nightly.yml, are not on it.
wf=.github/workflows/go-lib.yml
copy() { # $1 the copy's name in work, $2 a perl program over the whole file, which must change it
  mkdir -p "$work"
  perl -0777 -pe "$2" "$CI/$wf" >"$work/$1"
  ! cmp -s "$CI/$wf" "$work/$1" || fail "copy: $1 is the file as it was"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-lib; }
cold() { printf 'job %s: it reads the cache under the scope %s, which cache-write does not write (it writes unit, os-leg, race), so it starts cold on every run' "$1" "$2"; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # Each job that names a scope, without it: it asks for its own job id, which nobody writes.
  local j
  for j in static gragas deps api build-matrix live extra-check hunt; do
    copy "$j.yml" 's{(\n  '"$j"':\n(?:(?!\n  [a-z][a-z0-9-]*:\n).)*?)\n          scope: [^\n]*\n}{$1\n}s'
    rules "$j.yml"
    want_exit 1
    want_says "$(cold "$j" "$j")"
  done

  # A scope nobody writes: a plain word, and each name of the expression, the last one too.
  copy word.yml 's{(\n  api:\n.*?\n          scope: )unit\n}{$1units\n}s'
  rules word.yml
  want_exit 1
  want_says "$(cold api units)"
  copy either.yml 's{(\n  static:\n.*?\n          scope: [^\n]*)\x27os-leg\x27}{$1\x27os-legs\x27}s'
  rules either.yml
  want_exit 1
  want_says "$(cold static os-legs)"

  # A new job with no scope is on no list.
  copy new.yml 's{\n  gate:\n}{\n  new-job:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: ./../../_temp/birdtable-ci/actions/setup-go-lib\n        with:\n          cache: \${{ inputs.cache }}\n\n  gate:\n}'
  rules new.yml
  want_exit 1
  want_says "$(cold new-job new-job)"

  # A stale name on go-lib's list: each of the two asks for a scope that is written, or is gone.
  for j in changes os-report; do
    copy "stale-$j.yml" 's{(\n  '"$j"':\n.*?\n          shared-tools-key-files: [^\n]*\n)}{$1          scope: unit\n}s'
    rules "stale-$j.yml"
    want_exit 1
    want_says "job $j: cache-write writes the scope unit, so $j is not one of the jobs that start cold: take it off the list in go-lib/rules.sh"
  done
  copy gone.yml 's{\n  os-report:\n}{\n  os-reports:\n}'
  rules gone.yml
  want_exit 1
  want_says 'no job os-report reads the cache: take it off the list of the jobs that start cold in go-lib/rules.sh'
  want_says "$(cold os-reports os-reports)"
}
break_file=go-lib/rules.sh
# The break leaves go-lib.yml out, as before: each job that asks for an entry nobody writes is green.
break_from='if [ "$profile" = go-lib ] || [ "$profile" = go-nightly ]; then'
break_to='if [ "$profile" = go-nightly ]; then'
