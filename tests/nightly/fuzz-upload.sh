# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-nightly.yml's fuzz job uploads testdata/fuzz on a red of a private or internal repository's run
# alone, gives fuzz.sh the same visibility, and uploads nothing else but its count of API calls and, in a public
# run of birdtable's own whose fuzz step was red on a target, the one file fuzz-seal.sh made. No other workflow
# uploads a testdata folder.
job() { # prints job fuzz of go-nightly.yml
  awk '/^  fuzz:$/ { on = 1; print; next } on && /^  [^ ]/ { exit } on' "$CI/.github/workflows/go-nightly.yml"
}
want_in_job() { # $1 whole lines of the job, one after another
  case $'\n'$(job)$'\n' in *$'\n'"$1"$'\n'*) ;; *) fail "job fuzz: want the lines '$1'" ;; esac
}
check() {
  local cond="github.event.repository.visibility == 'private' || github.event.repository.visibility == 'internal'"
  want_in_job "      - name: the failing inputs
        if: failure() && ($cond)
        uses: actions/upload-artifact@$(job | sed -n 's/^        uses: actions\/upload-artifact@//p' | head -n 1)
        with:
          name: fuzz-inputs
          path: '**/testdata/fuzz/**'"
  want_in_job "      - name: seal the failing inputs
        id: seal
        if: failure() && steps.fuzz.outputs.failed-targets != '' && github.event.repository.visibility == 'public' && github.repository_owner_id == '342701058'
        env:"
  want_in_job '        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/fuzz-seal.sh"'
  want_in_job "      - name: the sealed inputs
        if: failure() && steps.seal.outcome == 'success'
        uses: actions/upload-artifact@$(job | sed -n 's/^        uses: actions\/upload-artifact@//p' | head -n 1)
        with:"
  want_in_job '          name: fuzz-inputs-sealed-${{ job.check_run_id }}
          path: ${{ runner.temp }}/fuzz-sealed/fuzz-inputs.age
          if-no-files-found: error
          retention-days: 14
          compression-level: 0'
  want_in_job '          VISIBILITY: ${{ github.event.repository.visibility }}
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/fuzz.sh"'
  local n
  n=$(job | grep -c 'upload-artifact@')
  [ "$n" = 3 ] || fail "job fuzz: want 3 uploads, the inputs, the sealed inputs and the API call count, got $n"
  job | grep -qF '          name: api-calls-${{ job.check_run_id }}' || fail "job fuzz: want the API call count's upload"
  n=$(cat "$CI"/.github/workflows/*.yml | grep -cE '^ +path: .*testdata')
  [ "$n" -eq 1 ] || fail "the workflows: want 1 path of a testdata folder, got $n"
}
break_file=.github/workflows/go-nightly.yml
break_from="if: failure() && (github.event.repository.visibility == 'private' || github.event.repository.visibility == 'internal')"
break_to='if: failure()'
