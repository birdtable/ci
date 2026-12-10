# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A hunt runs its one test on its one system and nothing else, and its verdict is always red.
needs='{"changes":{"result":"success"},"hunt":{"result":"success"},"unit":{"result":"skipped"},"os-leg":{"result":"skipped"},"race":{"result":"skipped"},"static":{"result":"skipped"},"build-matrix":{"result":"skipped"},"workflow-lint":{"result":"skipped"},"deps":{"result":"skipped"},"docs":{"result":"skipped"},"api":{"result":"skipped"},"live":{"result":"skipped"},"extra-check":{"result":"skipped"},"gragas":{"result":"skipped"},"leaks":{"result":"skipped"}}'
check() {
  run go-lib/plan.sh TEST=true FULL=true 'DOMAINS=["all"]' 'RACE_PARTS=["all"]' 'OS=["ubuntu-latest"]' RUN=TestFlaky HUNT_OS=macos-latest
  want_exit 0
  want_jq run '.hunt == true and ([del(.hunt)[]] | all(. == false))' 'the hunt alone'
  want_jq hunt 'length == 1 and .[0].runner == "macos-latest"' 'one hunt job on macos-latest'
  want_jq unit 'length == 0' 'no unit job'
  local plan
  plan=$(got run)
  run go-lib/gate.sh "RUN=$plan" HUNT=TestFlaky "NEEDS=$needs"
  want_exit 1
  want_says "gate: hunt: a hunt's verdict is always red"
}
break_file=go-lib/plan.sh
break_from="run=\$(jq -c 'map_values(false) | .hunt = true'"
break_to="run=\$(jq -c '.hunt = true'"
