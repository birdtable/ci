# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# live: one job on Linux, with a test job's minutes, when changes says live=true; none otherwise, and
# none on a hunt.
check() {
  run go-lib/plan.sh LIVE=true TEST=true 'DOMAINS=["all"]' 'OS=["ubuntu-latest"]'
  want_exit 0
  want_jq live 'map([.runner, .domain, .minutes]) == [["ubuntu-latest","live",15]]' 'one Linux live job of 15 minutes'
  want_jq run '.live == true' 'live on in run'
  run go-lib/plan.sh LIVE=false TEST=true 'DOMAINS=["all"]'
  want_jq live 'length == 0' 'no live job'
  want_jq run '.live == false' 'live off in run'
  run go-lib/plan.sh LIVE=true TEST=true 'DOMAINS=["all"]' RUN=TestX
  want_jq live 'length == 0' 'no live job on a hunt'
}
break_file=go-lib/plan.sh
break_from='[ "${LIVE:-false}" = true ] && live=$(entry "$linux" live)$nl'
break_to=':'
