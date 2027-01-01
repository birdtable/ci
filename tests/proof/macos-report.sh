# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# proof.sh leaves Intel macOS runners out because gate does not read their legs. This holds that: plan.sh
# sends a runner to os-report by is_intel_macos, and in both workflows gate does not need os-report.
job() { # $1 workflow, $2 job: its lines
  awk -v want="  $2:" '/^  [a-z0-9_-]+:$/ { on = ($0 == want) } on' "$CI/.github/workflows/$1"
}
check() {
  local w report needs want
  # Between the branch and the report line stand comments and the INTEL guard alone: no other way out.
  want='    if is_intel_macos "$r"; then
      [ "${INTEL:-true}" = true ] || continue
      report="$report$(legs_of "$r")$nl"'
  [ "$(grep -A3 -xF -- '    if is_intel_macos "$r"; then' "$CI/go-lib/plan.sh" | grep -v '^ *#')" = "$want" ] ||
    fail "plan.sh: an is_intel_macos runner's legs do not go to report"
  for w in go-lib.yml go-nightly.yml; do
    report=$(job "$w" os-report)
    grep -qF 'fromJSON(needs.changes.outputs.report)' <<<"$report" || fail "$w: os-report does not run the report legs"
    needs=$(job "$w" gate | grep -E '^    needs: \[')
    [ -n "$needs" ] || fail "$w: gate's needs cannot be read"
    ! grep -qw -- 'os-report' <<<"$needs" || fail "$w: gate needs os-report"
  done
}
break_file=.github/workflows/go-nightly.yml
break_from='    needs: [changes, unit, os-leg, os-leg-macos, race, race-macos, live,'
break_to='    needs: [changes, os-report, unit, os-leg, os-leg-macos, race, race-macos, live,'
