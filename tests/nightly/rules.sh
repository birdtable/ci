# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-nightly.yml: the file as it is keeps them; a copy that saves the cache in
# another job than cache-write (but for the parts job's test times, under their own key), a times save
# with no key, or one whose if: drops a condition or joins one by ||, a cache-write that saves nothing,
# gate short of fuzz, a macOS chain job out of its place, uncapped or missing, an os-leg-macos whose steps or
# name are not os-leg's, a job reading a list with macOS rows whole outside the chain, or a header
# pointing elsewhere is red, naming the rule.
wf=.github/workflows/go-nightly.yml
mutate() { # $1 text of the file, its first match replaced, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # The first fuzz step after the fuzz run is the upload; a save put there is outside cache-write and cache-write-macos.
  mutate '      - name: the failing inputs' '      - uses: ./../../_temp/birdtable-ci/actions/setup-go-lib/save
      - name: the failing inputs' save.yml
  rules save.yml
  want_exit 1
  want_says 'a cache save outside cache-write and cache-write-macos, the jobs that write the cache'

  # The parts job keeps main's test times under their own key; under setup-go-lib's, it would write
  # what the test jobs read.
  mutate '          key: go-lib-times-v1-${{ github.run_id }}-${{ github.run_attempt }}' '          key: ${{ env.SETUP_GO_LIB_KEY }}' timeskey.yml
  rules timeskey.yml
  want_exit 1
  want_says 'job parts: a cache save whose key is neither go-lib-times-v1- nor go-lib-test-times-v1-, the test times'

  # The times save as the last step of the file, with no key line after its uses:.
  mkdir -p "$work"
  perl -0777 -pe 's{(        uses: actions/cache/save\@[^\n]*\n).*}{$1}s' "$CI/$wf" >"$work/timesend.yml"
  rules timesend.yml
  want_exit 1
  want_says 'job parts: a cache save whose key is neither go-lib-times-v1- nor go-lib-test-times-v1-, the test times'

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

  mutate 'extra-check-macos, fuzz, deps-leg,' 'extra-check-macos, deps-leg,' needs.yml
  rules needs.yml
  want_exit 1
  want_says 'job gate: needs is not [changes, unit, os-leg, os-leg-macos, race, race-macos, live, extra-check, extra-check-macos, fuzz, deps-leg, deps-leg-macos, deps, cache-write, cache-write-macos, parts]'

  # The macOS chain: each job capped at the plan's max-parallel (the first match is os-leg-macos's).
  mutate '      max-parallel: ${{ fromJSON(needs.changes.outputs.max-parallel) }}' '      max-parallel: 256' cap.yml
  rules cap.yml
  want_exit 1
  want_says "job os-leg-macos: strategy.max-parallel is not the plan's max-parallel"

  # ... one after another: race-macos waits for os-leg-macos.
  mutate '    needs: [changes, os-leg-macos]' '    needs: changes' chain.yml
  rules chain.yml
  want_exit 1
  want_says 'job race-macos: needs is not [changes, os-leg-macos], its place in the macOS chain'

  # ... and runs when the one before failed, unless the night is cancelled.
  mutate '    if: ${{ !cancelled() && needs.changes.result' '    if: ${{ needs.changes.result' cancelled.yml
  rules cancelled.yml
  want_exit 1
  want_says "job os-leg-macos: if: is not \${{ !cancelled() && needs.changes.result == 'success' && fromJSON(needs.changes.outputs.run).os-leg-macos }}"

  # os-report, the last of the chain, has its own if:, which starts with !cancelled() too.
  mutate "    if: \${{ !cancelled() && needs.changes.result == 'success' && needs.changes.outputs.report" "    if: \${{ needs.changes.result == 'success' && needs.changes.outputs.report" report.yml
  rules report.yml
  want_exit 1
  want_says 'job os-report: its if: does not start with !cancelled(), so a failed or skipped extra-check-macos would skip it'

  # A job outside the chain reads only the other rows: extra-check reading its whole list is red.
  mutate '        include: ${{ fromJSON(needs.changes.outputs.extra-by-os).other }}' '        include: ${{ fromJSON(needs.changes.outputs.extra-job) }}' whole.yml
  rules whole.yml
  want_exit 1
  want_says 'job extra-check: its matrix reads a list whole, macOS rows too, outside the macOS chain'

  # os-leg-macos runs os-leg's steps word for word: a change to os-leg alone is red.
  mutate '          PART_KIND: os-leg' '          PART_KIND: os-legs' steps.yml
  rules steps.yml
  want_exit 1
  want_says "job os-leg-macos: its steps are not os-leg's, word for word"

  # os-leg-macos takes os-leg's name (the check name), runs-on, timeout-minutes and continue-on-error too.
  mutate '    name: os-leg ${{' '    name: os-legs ${{' keys.yml
  rules keys.yml
  want_exit 1
  want_says "job os-leg-macos: its name, runs-on, timeout-minutes and continue-on-error are not os-leg's"

  # deps-leg-macos is in the chain too, and runs deps-leg's steps word for word.
  mutate '    needs: [changes, cache-write-macos]' '    needs: [changes, deps-leg-macos]' legchain.yml
  rules legchain.yml
  want_exit 1
  want_says 'job os-leg-macos: needs is not [changes, cache-write-macos], its place in the macOS chain'
  mutate '          VULN_ONLY: '"'"'true'"'" '          VULN_ONLY: '"'"'false'"'" legsteps.yml
  rules legsteps.yml
  want_exit 1
  want_says "job deps-leg-macos: its steps are not deps-leg's, word for word"

  # deps runs when a leg failed or was skipped, to say so: without the status function it would be skipped.
  mutate "    if: \${{ !cancelled() && needs.changes.result == 'success' && fromJSON(needs.changes.outputs.run).deps }}" "    if: needs.changes.result == 'success' && fromJSON(needs.changes.outputs.run).deps" depsif.yml
  rules depsif.yml
  want_exit 1
  want_says "job deps: if: is not \${{ !cancelled() && needs.changes.result == 'success' && fromJSON(needs.changes.outputs.run).deps }}"

  # race's macOS rows have their own job, in the chain.
  mutate '  race-macos:' '  race-mac:' macjob.yml
  rules macjob.yml
  want_exit 1
  want_says 'no job race-macos: the macOS chain is deps-leg-macos, cache-write-macos, os-leg-macos, race-macos, extra-check-macos, os-report'

  mutate 'docs/go-nightly.md' 'docs/go-lib.md' header.yml
  rules header.yml
  want_exit 1
  want_says 'the header does not point to docs/go-nightly.md'

  # An extra-check job's limit is the plan's, its check's minutes and its set-up's: a fixed one beside it is red.
  mutate 'extra-by-os).other }}
    runs-on: ${{ matrix.runner }}
    timeout-minutes: ${{ matrix.job-minutes }}' 'extra-by-os).other }}
    runs-on: ${{ matrix.runner }}
    timeout-minutes: 90' extra90.yml
  rules extra90.yml
  want_exit 1
  want_says 'job extra-check: its timeout is not matrix.job-minutes'
}
break_file=go-lib/rules.sh
# The break brings back one flag for both jobs: cache-write-macos's save
# counts for cache-write, so the nosave case sees no line for it.
break_from='saves[job] = 1'
break_to='saves["cache-write"] = saves[job] = 1'
