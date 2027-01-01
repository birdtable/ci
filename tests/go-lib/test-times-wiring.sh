# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The test times reach split and are written for it: in both workflows the split step reads the file the step before
# it restores, on the terms of the times a package, and go-nightly.yml's parts job writes and saves that file.
has() { # $1 workflow, $2 text it must hold, whole lines
  FROM=$2 perl -0777 -ne 'exit(index($_, "\n$ENV{FROM}\n") < 0 ? 1 : 0)' "$CI/.github/workflows/$1" || fail "$1 lacks '$(tr '\n' '|' <<<"$2")'"
}
check() {
  local f
  for f in go-lib.yml go-nightly.yml; do
    has "$f" "        if: inputs.cache != 'off' && contains(inputs.split, 'time')
        uses: actions/cache/restore@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0
        with:
          path: \${{ runner.temp }}/go-lib-test-times
          key: go-lib-test-times-v1-\${{ github.run_id }}
          restore-keys: go-lib-test-times-v1-
      - name: split"
    has "$f" '          TEST_TIMES: ${{ runner.temp }}/go-lib-test-times/tests.json
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/split.sh"'
  done
  # The parts job restores main's last entries where it then writes, so a runner it does not take keeps its own.
  for f in times test-times; do
    has go-nightly.yml "          path: \${{ runner.temp }}/go-lib-$f
          key: go-lib-$f-v1-\${{ github.run_id }}
          restore-keys: go-lib-$f-v1-"
  done
  [ "$(grep -c "^      - name: main's test times.*, to keep a runner's own\$" "$CI/.github/workflows/go-nightly.yml")" = 2 ] ||
    fail 'go-nightly.yml: the parts job does not restore both entries'
  has go-nightly.yml '          TESTS_OUT: ${{ runner.temp }}/go-lib-test-times/tests.json'
  has go-nightly.yml '          path: ${{ runner.temp }}/go-lib-test-times
          key: go-lib-test-times-v1-${{ github.run_id }}-${{ github.run_attempt }}'
}
break_file=.github/workflows/go-lib.yml
break_from='          TEST_TIMES: ${{ runner.temp }}/go-lib-test-times/tests.json'
break_to='          TEST_TIMES: ${{ runner.temp }}/go-lib-times/tests.json'
