# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# SPEC §8, the nightly's vuln output: a night over an unmoved main still runs deps, which writes vuln
# and vuln-sha; a failing scan gives vuln=failure, a clean one vuln=success, and vuln-sha is the
# commit read either way.
check() {
  run go-lib/plan.sh NIGHTLY=true MOVED=false TEST=true FULL=true 'DOMAINS=["core"]' 'RACE_PARTS=["core"]' \
    'OS=["ubuntu-latest","macos-latest"]' FUZZTIME=1m
  want_exit 0
  want_jq run '.deps == true and ([to_entries[] | select(.key != "deps") | .value] | all(. == false))' \
    'deps alone on an unmoved main'
  want_out unit '[]'
  want_out fuzz '[]'
  want_out cache '[]'

  put go.mod 'module example.com/m'
  local head
  head=$(commit_work 'a library')
  stub_cmd go 'exit 0'
  stub_cmd govulncheck 'echo "Vulnerability #1: GO-2026-0001"; exit 3'
  run go-lib/deps.sh 'MODULES=["."]'
  want_exit 1
  want_out vuln failure
  want_out vuln-sha "$head"
  want_says '::error title=go-lib::deps: govulncheck: module .: the findings are above'

  stub_cmd govulncheck 'echo "No vulnerabilities found."'
  run go-lib/deps.sh 'MODULES=["."]'
  want_exit 0
  want_out vuln success
  want_out vuln-sha "$head"
}
break_file=go-lib/deps.sh
break_from='    scan=failure
'
break_to=''
