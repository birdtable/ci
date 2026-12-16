# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A draft pull request labelled ci:full is read as ready, whatever its base: go-lib.yml's `modules` and
# `changes` ifs run, and gate's DRAFT_SKIP is false. An unlabelled draft keeps today's choice (public-text
# alone, unless the caller set draft: full), and a pull request that is no draft is unchanged. Each
# expression is taken out of the workflow and evaluated by tests/callers/expr.mjs, with the job
# contexts the subset does not read set as text.
check() {
  local wf=$CI/.github/workflows/go-lib.yml modules changes skip row want_run want_skip draft labels input base ctx got e
  modules=$("${YQ:-yq}" '.jobs.modules.if' "$wf") || { fail "go-lib.yml: no modules if"; return; }
  changes=$("${YQ:-yq}" '.jobs.changes.if' "$wf") || { fail "go-lib.yml: no changes if"; return; }
  skip=$("${YQ:-yq}" '.jobs.gate.steps[] | select(.id == "gate") | .env.DRAFT_SKIP' "$wf") || { fail "go-lib.yml: no DRAFT_SKIP"; return; }
  # run|skip|draft|labels|inputs.draft|base
  for row in \
    'true|false|true|ci:full|public-text|drain/2026-12-16' \
    'true|false|true|ci:full|public-text|main' \
    'true|false|true|ci:full,ci:os|public-text|drain/2026-12-16' \
    'false|true|true||public-text|drain/2026-12-16' \
    'false|true|true|ci:os|public-text|main' \
    'true|false|true||full|drain/2026-12-16' \
    'true|false|false||public-text|drain/2026-12-16' \
    'true|false|false|ci:full|public-text|main'; do
    IFS='|' read -r want_run want_skip draft labels input base <<<"$row"
    ctx=$(jq -cn --arg d "$draft" --arg l "$labels" --arg b "$base" '{event: {pull_request: {draft: ($d == "true"),
      base: {ref: $b}, labels: [$l | split(",")[] | select(. != "") | {name: .}]}}}')
    for e in "$modules" "$changes"; do
      e=${e//\!cancelled\(\)/true}
      e=${e//needs.modules.result/\'success\'}
      e=${e//inputs.private-modules/\'[x]\'}
      e=${e//inputs.draft/\'$input\'}
      got=$(node "$root/tests/callers/expr.mjs" "\${{ $e }}" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
      [ "$got" = "$want_run" ] || fail "draft=$draft labels=$labels draft input=$input base=$base: want the job to run: $want_run, got $got ($e)"
    done
    e=${skip//inputs.draft/\'$input\'}
    got=$(node "$root/tests/callers/expr.mjs" "$e" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_skip" ] || fail "draft=$draft labels=$labels draft input=$input base=$base: want DRAFT_SKIP $want_skip, got $got"
  done
}
break_file=.github/workflows/go-lib.yml
break_from="DRAFT_SKIP: \${{ github.event.pull_request.draft == true && inputs.draft != 'full' && !contains(github.event.pull_request.labels.*.name, 'ci:full') }}"
break_to="DRAFT_SKIP: \${{ github.event.pull_request.draft == true && inputs.draft != 'full' }}"
