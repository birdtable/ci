# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The cache's scopes in go-nightly.yml: a job that reads the cache asks for a scope the plan gives
# cache-write. Red, each naming the job: a macOS leg without its scope (its job id is not its source's), a
# new job nobody writes for, a name on the list of cold jobs whose scope is written or that is gone, a scope
# the rule cannot read, a scope in an expression that nobody writes, and a plan that stops writing one.
wf=.github/workflows/go-nightly.yml
copy() { # $1 the copy's name in work, $2 a perl program over the whole file, which must change it
  mkdir -p "$work"
  perl -0777 -pe "$2" "$CI/$wf" >"$work/$1"
  ! cmp -s "$CI/$wf" "$work/$1" || fail "copy: $1 is the file as it was"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly; }
cold() { printf 'job %s: it reads the cache under the scope %s, which cache-write does not write (it writes unit, os-leg, race), so it starts cold on every run' "$1" "$2"; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # A macOS leg without its scope asks for its own job id.
  local j
  for j in os-leg race; do
    copy "$j.yml" 's{(\n  '"$j"'-macos:\n.*?)\n          scope: '"$j"'\n}{$1\n}s'
    rules "$j.yml"
    want_exit 1
    want_says "$(cold "$j-macos" "$j-macos")"
  done

  # A new job with no scope, and one with the scope of a job that starts cold: neither is on the list.
  local new='\n  new-job:\n    runs-on: ubuntu-latest\n    steps:\n      - uses: ./../../_temp/birdtable-ci/actions/setup-go-lib\n        with:\n          cache: \${{ inputs.cache }}\n'
  copy new.yml 's{\n  gate:\n}{'"$new"'\n  gate:\n}'
  rules new.yml
  want_exit 1
  want_says "$(cold new-job new-job)"
  copy borrowed.yml 's{\n  gate:\n}{'"$new"'          scope: fuzz\n\n  gate:\n}'
  rules borrowed.yml
  want_exit 1
  want_says "$(cold new-job fuzz)"

  # A stale name on the list: os-report asks for a scope that is written, or fuzz is gone.
  copy stale.yml 's{(\n  os-report:\n.*?\n          shared-tools-key-files: [^\n]*\n)}{$1          scope: os-leg\n}s'
  rules stale.yml
  want_exit 1
  want_says 'job os-report: cache-write writes the scope os-leg, so os-report is not one of the jobs that start cold: take it off the list in go-lib/rules.sh'
  copy gone.yml 's{\n  fuzz:\n}{\n  fuzzing:\n}'
  rules gone.yml
  want_exit 1
  want_says 'no job fuzz reads the cache: take it off the list of the jobs that start cold in go-lib/rules.sh'
  want_says "$(cold fuzzing fuzzing)"

  # A scope the rule cannot read is red, not passed over; matrix.scope is cache-write's alone.
  local s
  for s in '${{ inputs.runner }}' '${{ matrix.scope }}' '"os-leg"'; do
    S=$s copy unread.yml 's{\n          scope: race\n}{\n          scope: $ENV{S}\n}'
    rules unread.yml
    want_exit 1
    want_says "job race: setup-go-lib's scope is $s, which this rule cannot read"
  done

  # Each name in extra-check's expression is judged, the last one too.
  copy either.yml 's{\x27unit\x27 \|\| \x27os-leg\x27}{\x27unit\x27 || \x27os-legs\x27}'
  rules either.yml
  want_exit 1
  want_says "$(cold extra-check os-legs)"

  # The scopes written are the plan's: one that stops writing race turns race's readers red, and one
  # whose rows the rule cannot find is red rather than judged by nothing.
  local real=$CI CI=$work/ci
  mkdir -p "$CI"
  cp -R "$real/go-lib" "$real/.github" "$real/docs" "$CI/"
  perl -pi -e 's/(cache_entry "\$r") race true/$1 raced true/' "$CI/go-lib/plan.sh"
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 1
  want_says 'job race: it reads the cache under the scope race, which cache-write does not write (it writes unit, os-leg, raced)'
  want_says 'job race-macos: it reads the cache under the scope race, which cache-write does not write'
  perl -pi -e 's/cache_entry/cache_row/g' "$CI/go-lib/plan.sh"
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 1
  want_says 'go-lib/plan.sh names no scope for cache-write in a cache_entry line'
}
break_file=go-lib/rules.sh
# The break takes a job's own id as written, as if each job had a writer: a leg without its scope is green.
break_from='else if (!scopeline) judge(n, job, job)'
break_to='else if (!scopeline) n = 0'
