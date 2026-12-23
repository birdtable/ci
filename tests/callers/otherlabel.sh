# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A written test caller on a labeled event whose label is not ci:full, ci:os or ci:race-all: the call is
# skipped, and the verdict job runs under a name that is not verdict, so the run writes no check named
# verdict and the head keeps the one it had. On each of the three labels the job is named verdict again.
check() {
  put repo/go.mod 'module example.com/otherlabel'
  put repo/.github/workflows/test.yml 'name: test' 'on:' '  pull_request:' \
    'jobs:' '  unit:' '    runs-on: ubuntu-latest' '    steps:' '      - run: go test ./...'
  status=0
  (cd "$work" && env -i PATH="$PATH" HOME="${HOME:-/tmp}" ${YQ:+YQ="$YQ"} \
    node "$CI/tools/callers/generate.mjs" repo --notes notes.md) >"$work/log" 2>&1 || status=$?
  [ "$status" = 0 ] || { fail "exit status: want 0, got $status: $(tr '\n' '|' <"$work/log")"; return; }
  local t=$work/repo/.github/workflows/test.yml row head labels lbl want got ctx key text
  # The pull request (its branch and its labels, comma-separated, the new one among them), the label added,
  # and what is due: ci's if:, the verdict job's name: and its step's other-label:.
  for row in 'fix-1|ci:full,wip|wip|false "verdict-label" true' \
    'drain-0412|wip|wip|false "verdict-label" true' \
    'drain-0412|ci:full,wip|wip|false "verdict-label" true' \
    'fix-1|wip|wip|false "verdict-label" true' \
    'fix-1|ci:full|ci:full|true "verdict" false' \
    'drain-0412|ci:os|ci:os|true "verdict" false' \
    'drain-0412|ci:race-all|ci:race-all|true "verdict" false'; do
    IFS='|' read -r head labels lbl want <<<"$row"
    ctx=$(jq -cn --arg h "$head" --arg l "$labels" --arg n "$lbl" '{event_name: "pull_request", head_ref: $h,
      event: {action: "labeled", label: {name: $n}, repository: {private: false},
        pull_request: {draft: false, labels: [$l | split(",")[] | {name: .}]}}}')
    got=
    for key in '.jobs.ci.if' '.jobs.verdict.name' '.jobs.verdict.steps[0].with["other-label"]'; do
      text=$("${YQ:-yq}" -r "$key" "$t")
      got+="${got:+ }$(node "$root/tests/callers/expr.mjs" "$text" "$ctx" 2>&1)" || true
    done
    [ "$got" = "$want" ] || fail "the label $lbl on $head ($labels): want ci, the verdict's name and other-label $want, got $got"
  done
}
# The job keeps the name verdict on another label, so a run that tested nothing writes the required check.
break_file=actions/verdict/test-caller.yml
break_from="&& 'verdict-label' || 'verdict'"
break_to="&& 'verdict' || 'verdict'"
