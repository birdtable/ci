# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-release.yml's start job, which starts a Windows program built elsewhere: it is what
# rules.sh holds, word for word. So a copy is red whose start job runs on a tag, on another runner, or past a red
# engine; whose engine is another's or is not held; whose start is gone, is given more, cannot fail the job or
# is not the last act; that uploads anything after it but the API call count; or that checks the caller out. So
# is a job that needs it, and a release without it.
# shellcheck source=tests/release/rules-common.sh
. "$suite_dir/rules-common.sh"
check() {
  local words="job start: is not, word for word, a dry run's job on windows-latest"
  local begin='      - name: the Windows program starts
' run_line='        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/release-start-windows.sh"
' report='      - name: report API calls
' upload='        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
'
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # $1 the copy's name, $2 text of the job, $3 what it becomes.
  start_red() {
    mutate_job start "$2" "$3" "start-$1.yml"
    rules "start-$1.yml"
    want_exit 1
    want_says "$words"
  }
  start_red tag ' && inputs.dry-run' ''
  start_red engine " && needs.engine.result == 'success'" ''
  start_red or '.start }}' '.start || true }}'
  start_red runner 'runs-on: windows-latest' 'runs-on: windows-2022'
  start_red other-engine 'name: engine-build-${{ matrix.target }}' 'name: engine-rebuild-${{ matrix.target }}'
  start_red gone "$begin        env:
          TARGET: \${{ matrix.target }}
          ENGINE: \${{ runner.temp }}/engine
$run_line" ''
  start_red seconds "$run_line" "          START_SECONDS: '9999'
$run_line"
  start_red secret "$run_line" "          TOKEN: \${{ github.token }}
$run_line"
  start_red continue "$begin" "$begin        continue-on-error: true
"
  start_red if "$begin" "$begin        if: always()
"
  start_red shell "$run_line" "        shell: bash {0}
$run_line"
  start_red after "$report" "      - name: one thing more
        run: echo more
$report"
  start_red before "$begin" "      - name: one thing first
        run: echo first
$begin"
  start_red upload "$report" "      - name: what the program left
${upload}        with:
          name: left
          path: \${{ runner.temp }}/engine
$report"
  want_says 'job start: uploads an artifact whose digest is no output of the job'
  start_red caller "$begin" "      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
$begin"
  start_red permissions '    runs-on: windows-latest
' '    runs-on: windows-latest
    permissions:
      contents: write
'

  # Not held to its digest.
  mutate_job start 'release-artifacts.sh" start' 'release-artifacts.sh" one' start-held.yml
  rules start-held.yml
  want_exit 1
  want_says 'job start: the download of engine-build-${{ matrix.target }} is not followed at once by the step that holds it'

  # The first four steps are the engine job's.
  mutate_job start 'run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci"' 'run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci" && env' start-first.yml
  rules start-first.yml
  want_exit 1
  want_says 'job start: its first four steps are not those of job engine'

  # check would wait for it, and a red start would keep the comparison from being read.
  mutate_job check 'needs: [' 'needs: [start, ' check-needs-start.yml
  rules check-needs-start.yml
  want_exit 1
  want_says 'job check: '

  mutate '
  start:
' '
  begin:
' start-renamed.yml
  rules start-renamed.yml
  want_exit 1
  want_says 'the release has twelve jobs'
}
break_file=go-lib/rules.sh
break_from='if (jobhead["start"] laststeps["start"] != startwant())'
break_to='if (jobhead["start"] laststeps["start"] == "")'
