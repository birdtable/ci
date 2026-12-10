# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The workflow rules: go-lib.yml as it is keeps them; a copy with a cache save added, a job's
# loaded-commit print taken out, concurrency added, gate short of a need, a job's if: reading
# another job's key, or a test job without test-counts is red, naming the rule.
mutate() { # $1 text of go-lib.yml, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/.github/workflows/go-lib.yml" >"$work/$3" ||
    fail "mutate: '$1' is not in go-lib.yml"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  mutate '      - name: budget
        if: always()
        env:
          JOB: deps' '      - uses: actions/cache/save@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0
        with:
          path: ~/go/pkg/mod
          key: x
      - name: budget
        if: always()
        env:
          JOB: deps' save.yml
  run go-lib/rules.sh WORKFLOW=save.yml
  want_exit 1
  want_says 'a cache save; the call reads the cache and never writes it'

  mutate '          echo "birdtable/ci at $WORKFLOW_SHA"
          echo "JOB_START=$(date +%s)" >> "$GITHUB_ENV"
      - name: check out the caller
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          repository: ${{ inputs.target-repository || github.repository }}
          ref: ${{ inputs.target-ref || github.event.pull_request.head.sha || github.sha }}
          fetch-depth: ${{ inputs.fetch-depth }}' '          echo "JOB_START=$(date +%s)" >> "$GITHUB_ENV"
      - name: check out the caller
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          repository: ${{ inputs.target-repository || github.repository }}
          ref: ${{ inputs.target-ref || github.event.pull_request.head.sha || github.sha }}
          fetch-depth: ${{ inputs.fetch-depth }}' print.yml
  run go-lib/rules.sh WORKFLOW=print.yml
  want_exit 1
  want_says 'job unit: its first step does not print birdtable/ci at its commit'

  mutate 'permissions:
  contents: read' 'permissions:
  contents: read

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true' concurrency.yml
  run go-lib/rules.sh WORKFLOW=concurrency.yml
  want_exit 1
  want_says 'concurrency: is set; a called workflow sets none'

  mutate 'build-matrix, live, hunt]' 'build-matrix, hunt]' needs.yml
  run go-lib/rules.sh WORKFLOW=needs.yml
  want_exit 1
  want_says 'job gate: needs is not [changes, unit,'

  mutate 'fromJSON(needs.changes.outputs.run).race' 'fromJSON(needs.changes.outputs.run).unit' if.yml
  run go-lib/rules.sh WORKFLOW=if.yml
  want_exit 1
  want_says 'job race: if: is not'

  # The first test-counts step is unit's.
  mutate 'uses: ./../../_temp/birdtable-ci/actions/test-counts #' 'uses: ./../../_temp/birdtable-ci/actions/test-countz #' counts.yml
  run go-lib/rules.sh WORKFLOW=counts.yml
  want_exit 1
  want_says 'job unit: runs test.sh, and not actions/test-counts'
}
break_file=go-lib/rules.sh
break_from='code ~ /(^|[ \t])concurrency:/ { bad'
break_to='code ~ /(^|[ \t])concurrency:/ && 0 { bad'
