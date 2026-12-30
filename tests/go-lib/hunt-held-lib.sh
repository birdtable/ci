# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-lib's own hunt job holds back as go-flake-hunt's do: its test step has the visibility, and its
# test-counts is told it is a hunt.
check() {
  local job
  job=$(awk '/^  [a-z][a-zA-Z0-9_-]*:$/ { on = ($1 == "hunt:") } on' "$CI/.github/workflows/go-lib.yml")
  grep -qxF '          HUNT_VISIBILITY: ${{ github.event.repository.visibility }}' <<<"$job" ||
    fail "go-lib.yml's hunt does not tell its test step the visibility"
  grep -qxF '          hunt: true' <<<"$job" || fail "go-lib.yml's hunt does not tell test-counts it is a hunt"
}
break_file=.github/workflows/go-lib.yml
break_from='          HUNT_VISIBILITY: ${{ github.event.repository.visibility }}'
break_to='          HUNT_OFF: ${{ github.event.repository.visibility }}'
