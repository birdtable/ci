# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-nightly.yml: the file as it is keeps them; a copy that saves the cache in
# another job than cache-write (but for the parts job's test times, under their own key), a times save
# with no key, or one whose if: drops a condition or joins one by ||, a cache-write that saves nothing,
# gate short of fuzz, a capped job whose max-parallel is not the plan's, an os-leg-macos whose steps are not
# os-leg's, no race-macos, or a header pointing elsewhere is red, naming the rule.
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

  # The save runs only on a passed check of main's own commit by schedule or dispatch, unit, os-leg and
  # os-leg-macos not failed, and a time written (the check's output: hashFiles sees nothing in the runner's temp folder).
  local cond=("&& needs.unit.result != 'failure' && needs.os-leg.result != 'failure'|&& needs.os-leg.result != 'failure'"
    "&& github.ref == 'refs/heads/main'||| github.ref == 'refs/heads/main'"
    "&& needs.os-leg-macos.result != 'failure'|"
    "&& steps.check.outputs.times == 'true'|&& hashFiles(format('{0}/go-lib-times/times.json', runner.temp)) != ''") c
  for c in "${cond[@]}"; do
    mutate "${c%%|*}" "${c#*|}" timesif.yml
    rules timesif.yml
    want_exit 1
    want_says "job parts: the test times are saved on another run than a passed check of main's own commit by schedule or dispatch, with unit, os-leg and os-leg-macos not failed and a time written"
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
  want_says 'job gate: needs is not [changes, unit, os-leg, os-leg-macos, race, race-macos, live, extra-check, fuzz, deps, cache-write, parts]'

  # A job whose rows may be on macOS takes the plan's max-parallel under its own id.
  mutate '      max-parallel: ${{ fromJSON(needs.changes.outputs.max-parallel).cache-write }}' '      max-parallel: 256' cap.yml
  rules cap.yml
  want_exit 1
  want_says "job cache-write: strategy.max-parallel is not the plan's max-parallel.cache-write"

  # os-leg-macos runs os-leg's steps word for word: a change to os-leg alone is red.
  mutate '          PART_KIND: os-leg' '          PART_KIND: os-legs' steps.yml
  rules steps.yml
  want_exit 1
  want_says "job os-leg-macos: its steps are not os-leg's, word for word"

  # race's macOS rows have their own job.
  mutate '  race-macos:' '  race-mac:' macjob.yml
  rules macjob.yml
  want_exit 1
  want_says 'no job race-macos: the macOS rows of race run there, at most macos-max-parallel at once'

  mutate 'docs/go-nightly.md' 'docs/go-lib.md' header.yml
  rules header.yml
  want_exit 1
  want_says 'the header does not point to docs/go-nightly.md'
}
break_file=go-lib/rules.sh
break_from='if (profile == "go-nightly" && job == "cache-write") saves = 1'
break_to='if (profile == "go-nightly") saves = 1'
