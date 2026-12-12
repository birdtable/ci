# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-nightly.yml: the file as it is keeps them; a copy that saves the cache in
# another job than cache-write (but for the parts job's test times, under their own key), a times save
# with no key, or one whose if: drops a condition or joins one by ||, a cache-write that saves nothing,
# gate short of fuzz, or a header pointing elsewhere is red, naming the rule.
wf=.github/workflows/go-nightly.yml
mutate() { # $1 text of the file, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # The first fuzz step after the fuzz run is the upload; a save put there is outside cache-write.
  mutate '      - name: the failing inputs' '      - uses: ./../../_temp/birdtable-ci/actions/setup-go-lib/save
      - name: the failing inputs' save.yml
  rules save.yml
  want_exit 1
  want_says 'a cache save outside cache-write, the one job that writes the cache'

  # The parts job keeps main's test times under their own key; under setup-go-lib's, it would write
  # what the test jobs read.
  mutate '          key: go-lib-times-v1-${{ github.run_id }}-${{ github.run_attempt }}' '          key: ${{ env.SETUP_GO_LIB_KEY }}' timeskey.yml
  rules timeskey.yml
  want_exit 1
  want_says 'job parts: a cache save whose key is not go-lib-times-v1-, the test times'

  # The times save as the last step of the file, with no key line after its uses:.
  mkdir -p "$work"
  perl -0777 -pe 's{(        uses: actions/cache/save\@[^\n]*\n).*}{$1}s' "$CI/$wf" >"$work/timesend.yml"
  rules timesend.yml
  want_exit 1
  want_says 'job parts: a cache save whose key is not go-lib-times-v1-, the test times'

  # The save runs only on a passed check of main's own commit by schedule or dispatch, unit and os-leg not
  # failed, and a time written (the check's output: hashFiles sees nothing in the runner's temp folder).
  local cond=("&& needs.unit.result != 'failure' && needs.os-leg.result != 'failure'|&& needs.os-leg.result != 'failure'"
    "&& github.ref == 'refs/heads/main'||| github.ref == 'refs/heads/main'"
    "&& steps.check.outputs.times == 'true'|&& hashFiles(format('{0}/go-lib-times/times.json', runner.temp)) != ''") c
  for c in "${cond[@]}"; do
    mutate "${c%%|*}" "${c#*|}" timesif.yml
    rules timesif.yml
    want_exit 1
    want_says "job parts: the test times are saved on another run than a passed check of main's own commit by schedule or dispatch, with unit and os-leg not failed and a time written"
  done

  mutate '      - name: write the cache
        uses: ./../../_temp/birdtable-ci/actions/setup-go-lib/save' '      - name: write the cache
        run: "true"' nosave.yml
  rules nosave.yml
  want_exit 1
  want_says 'job cache-write does not write the cache with setup-go-lib/save'

  mutate 'live, extra-check, fuzz, deps, cache-write, parts]' 'live, extra-check, deps, cache-write, parts]' needs.yml
  rules needs.yml
  want_exit 1
  want_says 'job gate: needs is not [changes, unit, os-leg, race, live, extra-check, fuzz, deps, cache-write, parts]'

  mutate 'docs/go-nightly.md' 'docs/go-lib.md' header.yml
  rules header.yml
  want_exit 1
  want_says 'the header does not point to docs/go-nightly.md'
}
break_file=go-lib/rules.sh
break_from='if (profile == "go-nightly" && job == "cache-write") saves = 1'
break_to='if (profile == "go-nightly") saves = 1'
