# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# Both workflows that call proof.sh hand it the two values the macOS rule reads: the run's systems, and
# go-lib.yml the caller's macos input, go-nightly.yml, which has none, always.
step() { # $1 workflow: the proof step's environment
  awk '/^        id: proof$/ { on = 1 } on { print } on && /go-lib\/proof\.sh/ { exit }' "$CI/.github/workflows/$1"
}
has_line() { # $1 workflow, $2 a whole line of its proof step
  step "$1" | grep -qxF -- "          $2" || fail "$1: the proof step lacks '$2'"
}
check() {
  has_line go-lib.yml 'MACOS: ${{ inputs.macos }}'
  has_line go-lib.yml 'OS: ${{ needs.changes.outputs.os }}'
  has_line go-nightly.yml 'MACOS: always'
  has_line go-nightly.yml 'OS: ${{ needs.changes.outputs.os }}'
}
break_file=.github/workflows/go-nightly.yml
break_from='          MACOS: always'
break_to='          MACOS: never'
