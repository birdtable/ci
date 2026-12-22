# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The nightly's plan of the scan's legs: with cgo: true and vuln-goos, one row for each system on its
# own runner, darwin's apart for the macOS chain, moved or not; a caller without cgo, or with no
# vuln-goos, plans no leg.
legs() { # $1 MOVED, $2.. settings
  run go-lib/plan.sh NIGHTLY=true "MOVED=$1" TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest"]' FUZZTIME=off "${@:2}"
  want_exit 0
}
check() {
  local moved
  for moved in true false; do
    legs "$moved" VULN_CGO=true 'VULN_GOOS=["linux","darwin","windows"]'
    want_jq run '.["deps-leg"] and .["deps-leg-macos"] and .deps' 'both leg jobs and deps'
    want_jq vuln-by-os '. == {macos: [{goos: "darwin", runner: "macos-latest"}], other: [{goos: "linux", runner: "ubuntu-latest"}, {goos: "windows", runner: "windows-latest"}]}' \
      'a row for each system on its own runner'
  done
  legs true VULN_CGO=true 'VULN_GOOS=["windows"]'
  want_jq run '.["deps-leg"] and (.["deps-leg-macos"] | not)' 'no macOS leg without darwin'
  legs true VULN_CGO=false 'VULN_GOOS=["linux","darwin","windows"]'
  want_jq run '(.["deps-leg"] or .["deps-leg-macos"]) | not' 'no leg without cgo'
  legs true VULN_CGO=true VULN_GOOS=
  want_jq run '(.["deps-leg"] or .["deps-leg-macos"]) | not' 'no leg without vuln-goos'
}
break_file=go-lib/plan.sh
break_from='  if [ "${VULN_CGO:-false}" = true ] && [ -n "${VULN_GOOS:-}" ]; then'
break_to='  if [ -n "${VULN_GOOS:-}" ]; then'
