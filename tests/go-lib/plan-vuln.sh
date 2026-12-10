# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# vuln: a pull request that tests code runs deps for its govulncheck whether or not it touched a
# dependency (vuln-only: deps scans alone); a change to the dependencies runs all of deps; a pull
# request that tests no code runs none of it; a hunt runs none.
check() {
  run go-lib/plan.sh TEST=true DEPS=false 'DOMAINS=["all"]' 'OS=["ubuntu-latest"]'
  want_exit 0
  want_jq run '.deps == true' 'a code-only change runs deps'
  want_out vuln-only true
  run go-lib/plan.sh TEST=true DEPS=true 'DOMAINS=["all"]' 'OS=["ubuntu-latest"]'
  want_jq run '.deps == true' 'a change to dependencies runs deps'
  want_out vuln-only false
  run go-lib/plan.sh TEST=false DEPS=false 'DOMAINS=["all"]'
  want_jq run '.deps == false' 'no code, no dependencies: no deps'
  want_out vuln-only false
  run go-lib/plan.sh TEST=true DEPS=false 'DOMAINS=["all"]' RUN=TestX
  want_jq run '.deps == false' 'a hunt runs deps nowhere'
}
break_file=go-lib/plan.sh
break_from="  run=\$(jq -c '.deps = true' <<<\"\$run\")"
break_to='  :'
