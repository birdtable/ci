# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The standard concurrency block (actions/verdict/concurrency.yml) cancels what it says it
# does. Its group, evaluated by tests/callers/expr.mjs for each event, is the file and its ref for a pull
# request or a dispatch, so a newer one cancels the older; and the run's own id, a group no other run
# shares, for a push, a schedule, the merge queue, main, a drain-* branch, a tag and a push to a draft.
check() {
  local std=$CI/actions/verdict/concurrency.yml group cancel row want ctx got
  group=$("${YQ:-yq}" '.concurrency.group' "$std") || { fail "concurrency.yml: no group"; return; }
  cancel=$("${YQ:-yq}" '.concurrency["cancel-in-progress"]' "$std")
  [ "$cancel" = true ] || fail "concurrency.yml: want cancel-in-progress: true, got $cancel"
  # want|event_name|ref|head_ref|action|draft
  for row in \
    'cancel|pull_request|refs/pull/7/merge|fix-1|synchronize|false' \
    'cancel|pull_request|refs/pull/7/merge|fix-1|labeled|false' \
    'cancel|pull_request|refs/pull/7/merge|fix-1|opened|true' \
    'cancel|pull_request|refs/pull/7/merge|fix-1|edited|true' \
    'cancel|workflow_dispatch|refs/heads/fix-1|||' \
    'cancel|workflow_dispatch|refs/heads/main-notes|||' \
    'keep|push|refs/heads/main|||' \
    'keep|push|refs/heads/fix-1|||' \
    'keep|schedule|refs/heads/main|||' \
    'keep|merge_group|refs/heads/gh-readonly-queue/main/pr-7-abc|||' \
    'keep|workflow_dispatch|refs/heads/main|||' \
    'keep|workflow_dispatch|refs/heads/drain-0412|||' \
    'keep|workflow_dispatch|refs/tags/v1.2.3|||' \
    'keep|push|refs/tags/v1.2.3|||' \
    'keep|pull_request|refs/pull/8/merge|drain-0412|synchronize|false' \
    'keep|pull_request|refs/pull/7/merge|fix-1|synchronize|true'; do
    IFS='|' read -r want event ref head action draft <<<"$row"
    ctx=$(jq -cn --arg e "$event" --arg r "$ref" --arg h "$head" --arg a "$action" --arg d "$draft" '{
      event_name: $e, ref: $r, head_ref: $h, run_id: "9001",
      workflow_ref: "o/r/.github/workflows/test.yml@\($r)",
      event: ((if $a == "" then {} else {action: $a} end)
        + (if $d == "" then {} else {pull_request: {draft: ($d == "true")}} end))}')
    got=$(node "$root/tests/callers/expr.mjs" "$group" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    case $want in
    cancel) [ "$got" = "\"o/r/.github/workflows/test.yml@$ref\"" ] || fail "$event on $ref ($head $action draft=$draft): want the group of its file and ref, so it cancels the older run; got $got" ;;
    keep) [ "$got" = '"9001"' ] || fail "$event on $ref ($head $action draft=$draft): want a group of its own, the run id, so it is never cancelled; got $got" ;;
    esac
  done
}
# A pull request from a drain-* branch is a batch: it must never be cancelled.
break_file=actions/verdict/concurrency.yml
break_from="!startsWith(github.head_ref, 'drain-')"
break_to="!startsWith(github.head_ref, 'never-')"
