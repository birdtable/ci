# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-tools.yml's shape, which go-lib/rules.sh holds word for word from permissions: on. The file as it is keeps
# it. Red are copies that run more of the caller's code (a test step, a second job), that go on after an exact
# hit (the stop taken from prepare, from the write), that ask for more than contents: read, that cancel by
# another group or not at all, that set a group at the top, that check out another commit, that write from
# another place, or that end early; and one with a secret or another trigger above permissions:.
break_file=go-lib/rules.sh
break_from='$0 != want[++at] {'
break_to='$0 != want[++at] && 0 {'
wf=.github/workflows/go-tools.yml
red_with() { # $1 text of the file (its first place), $2 what it becomes, $3 what the log says
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/copy.yml" ||
    fail "red_with: '$1' is not in $wf"
  run go-lib/rules.sh WORKFLOW=copy.yml PROFILE=go-tools
  want_exit 1
  want_says "$3"
}
check() {
  local shape='go-tools.yml is not its one shape: want' stop="        if: steps.go.outputs.shared-tools-hit == 'miss'
"
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  red_with '      - name: write the shared tools
' '      - name: test
        run: go test ./...
      - name: write the shared tools
' "$shape \"      - name: write the shared tools\""
  red_with "      - name: prepare
$stop" '      - name: prepare
' "$shape \"${stop%?}\""
  red_with "      - name: write the shared tools
$stop" '      - name: write the shared tools
' "$shape \"${stop%?}\""
  red_with 'run: bash "$PREPARE"' 'run: bash "$PREPARE" && go build ./...' "$shape \"        run: bash \"\$PREPARE\"\""
  red_with 'permissions:
  contents: read
' 'permissions:
  contents: read
  actions: write
' "$shape"
  red_with '    timeout-minutes: 30
' '    timeout-minutes: 30
    permissions:
      contents: write
' "$shape"
  red_with 'group: birdtable-ci-go-tools-${{ github.ref }}' 'group: ${{ github.workflow }}-${{ github.ref }}' "$shape"
  red_with 'cancel-in-progress: true' 'cancel-in-progress: false' "$shape"
  red_with 'defaults:
' 'concurrency: go-tools
defaults:
' "$shape \"defaults:\""
  red_with 'ref: ${{ github.sha }}' 'ref: main' "$shape"
  red_with 'cache: read' 'cache: off' "$shape"
  red_with '/actions/setup-go-lib/save #' '/actions/setup-go-lib/save@main #' "$shape"
  printf '\n  second:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hi\n' | cat "$CI/$wf" - >"$work/copy.yml"
  run go-lib/rules.sh WORKFLOW=copy.yml PROFILE=go-tools
  want_exit 1
  want_says "$shape nothing more"
  red_with "      - name: write the shared tools
$stop        uses: ./../../_temp/birdtable-ci/actions/setup-go-lib/save # zizmor: ignore[self-repository] go-lib's own checkout, at job.workflow_sha
" '' 'go-tools.yml ends before "      - name: write the shared tools"'
  red_with '    inputs:
' '    secrets:
      token:
        required: true
    inputs:
' 'above permissions: go-tools.yml holds more than name: and the inputs of workflow_call'
  red_with 'on:
' 'on:
  workflow_dispatch:
' 'above permissions: go-tools.yml holds more than name: and the inputs of workflow_call'
}
