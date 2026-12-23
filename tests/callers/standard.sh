# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The standard concurrency block (actions/verdict/concurrency.yml) and the test caller's if:s
# (actions/verdict/test-caller.yml) do what they say, each evaluated by tests/callers/expr.mjs for each
# event, with @FILE@ read as test:
# - a builder's pull request without the ci:full label starts no job, and cancels nothing;
# - a drain's pull request marked ready runs, in the group test-<ref>;
# - a second push to a drain's pull request labelled ci:full has that group too, so it cancels the first;
# - an edited event that changes neither the title nor the body (a base-branch change), on a ready drain
#   too, takes test-unread-<run id>, so it cancels nothing; one that changes either takes the rules' group;
# - a run on a tag, a push or a dispatch on its ref, takes test-release-<tag>, never cancelled: two runs of one
#   tag share a group, so the second waits, and two tags have two groups;
# - a push to main runs nothing, verdict included, and takes a group of its own run;
# - a label that is not ci:full, ci:os or ci:race-all, added to any pull request, drain or builder, takes
#   the group test-label-<run id>, so it cancels no running proof, runs no ci, and its verdict job is named
#   verdict-label with other-label true; those three labels fall through, and on every other event the job is
#   named verdict and other-label is false;
# and the rest of skein's table: a labelled builder runs in test-ci-full-<ref> (another pull request of the same branch
# name, as a fork's, in its own), the merge queue
# runs in a group of its own, a tag, a schedule and a dispatch run nothing, a private repository
# nothing at all.
check() {
  local std=$CI/actions/verdict/concurrency.yml shape=$CI/actions/verdict/test-caller.yml group cancel ciif vif vname vother want_name want_other
  local row want_ci want_verdict want_group want_cancel event ref head action draft labels private lbl chg ctx got
  group=$("${YQ:-yq}" '.concurrency.group | sub("@FILE@"; "test")' "$std") || { fail "concurrency.yml: no group"; return; }
  cancel=$("${YQ:-yq}" '.concurrency["cancel-in-progress"]' "$std")
  ciif=$("${YQ:-yq}" '.["ci-if"]' "$shape") || { fail "test-caller.yml: no ci-if"; return; }
  vif=$("${YQ:-yq}" '.["verdict-if"]' "$shape")
  vname=$("${YQ:-yq}" '.["verdict-name"]' "$shape")
  vother=$("${YQ:-yq}" '.["verdict-other-label"]' "$shape")
  # ci|verdict|group|cancel|event_name|ref|head_ref|action|draft|labels (comma-separated)|private|label (the event's)|changes (title, body or base)
  # group: run is the run's own id, ref is test-<ref>, full is test-ci-full-<ref>, label is test-label-<run id>, unread is test-unread-<run id>. A drain's
  # cancel-in-progress is true even in a group of its own run, where there is nothing to cancel.
  for row in \
    'false|true|run|false|pull_request|refs/pull/7/merge|fix-1|synchronize|false||false' \
    'false|true|run|false|pull_request|refs/pull/7/merge|fix-1|ready_for_review|false||false' \
    'false|true|label|false|pull_request|refs/pull/7/merge|fix-1|labeled|false|wip|false|wip' \
    'false|true|label|true|pull_request|refs/pull/7/merge|fix-1|labeled|false|ci:full,wip|false|wip' \
    'false|true|run|false|pull_request|refs/pull/7/merge|fix-1|labeled|false|ci:os|false|ci:os' \
    'false|true|unread|false|pull_request|refs/pull/7/merge|fix-1|edited|false||false||' \
    'true|true|unread|true|pull_request|refs/pull/7/merge|fix-1|edited|false|ci:full|false||' \
    'true|true|unread|true|pull_request|refs/pull/8/merge|drain-0412|edited|false|ci:full|false||' \
    'true|true|unread|true|pull_request|refs/pull/8/merge|drain-0412|edited|false||false||' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|edited|false|ci:full|false||title' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|edited|false|ci:full|false||body' \
    'true|true|unread|true|pull_request|refs/pull/8/merge|drain-0412|edited|false|ci:full|false||base' \
    'false|true|run|false|pull_request|refs/pull/7/merge|fix-1|labeled|false|ci:race-all|false|ci:race-all' \
    'false|true|label|true|pull_request|refs/pull/8/merge|drain-0412|labeled|false|ci:full,wip|false|wip' \
    'false|true|label|true|pull_request|refs/pull/8/merge|drain-0412|labeled|false|wip|false|wip' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|labeled|false|ci:race-all|false|ci:race-all' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|labeled|false|ci:full,ci:os|false|ci:os' \
    'true|true|full|true|pull_request|refs/pull/7/merge|fix-1|labeled|false|ci:full|false|ci:full' \
    'true|true|full|true|pull_request|refs/pull/7/merge|fix-1|synchronize|true|ci:full|false' \
    'true|true|full|true|pull_request|refs/pull/9/merge|fix-1|labeled|false|ci:full|false|ci:full' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|ready_for_review|false||false' \
    'true|true|ref|true|pull_request|refs/pull/8/merge|drain-0412|synchronize|false|ci:full|false' \
    'false|true|run|true|pull_request|refs/pull/8/merge|drain-0412|synchronize|false||false' \
    'false|true|run|true|pull_request|refs/pull/8/merge|drain-0412|synchronize|true||false' \
    'true|true|run|false|merge_group|refs/heads/gh-readonly-queue/main/pr-7-abc|||||false' \
    'false|false|run|false|push|refs/heads/main|||||false' \
    'false|false|tag:v1.2.3|false|push|refs/tags/v1.2.3|||||false' \
    'false|true|tag:v1.2.3|false|workflow_dispatch|refs/tags/v1.2.3|||||false' \
    'false|true|tag:v1.2.4|false|workflow_dispatch|refs/tags/v1.2.4|||||false' \
    'false|false|tag:v1.2.4-rc.1|false|push|refs/tags/v1.2.4-rc.1|||||false' \
    'false|true|run|false|schedule|refs/heads/main|||||false' \
    'false|true|run|false|workflow_dispatch|refs/heads/fix-1|||||false' \
    'false|true|run|false|workflow_dispatch|refs/heads/main|||||false' \
    'false|false|ref|true|pull_request|refs/pull/8/merge|drain-0412|ready_for_review|false||true' \
    'false|false|run|false|merge_group|refs/heads/gh-readonly-queue/main/pr-7-abc|||||true'; do
    IFS='|' read -r want_ci want_verdict want_group want_cancel event ref head action draft labels private lbl chg <<<"$row"
    ctx=$(jq -cn --arg e "$event" --arg r "$ref" --arg h "$head" --arg a "$action" --arg d "$draft" \
      --arg l "$labels" --arg p "$private" --arg n "$lbl" --arg c "$chg" '{
      event_name: $e, ref: $r, head_ref: $h, run_id: "9001",
      ref_type: (if ($r | startswith("refs/tags/")) then "tag" else "branch" end),
      ref_name: ($r | sub("^refs/(heads|tags)/"; "")),
      event: ((if $a == "" then {} else {action: $a} end)
        + {repository: {private: ($p == "true")}}
        + (if $n == "" then {} else {label: {name: $n}} end)
        + (if $c == "" then {} elif $c == "base" then {changes: {base: {ref: {from: "x"}}}} else {changes: {($c): {from: "x"}}} end)
        + (if $d == "" then {} else {pull_request: {draft: ($d == "true"),
            labels: [$l | split(",")[] | select(. != "") | {name: .}]}} end))}')
    # The label group's rows are the events the verdict job has its other name on.
    want_name='"verdict"' want_other=false
    [ "$want_group" != label ] || want_name='"verdict-label"' want_other=true
    case $want_group in
    run) want_group='"test-9001"' ;;
    ref) want_group="\"test-$ref\"" ;;
    full) want_group="\"test-ci-full-$ref\"" ;;
    unread) want_group='"test-unread-9001"' ;;
    label) want_group='"test-label-9001"' ;;
    tag:*) want_group="\"test-release-${want_group#tag:}\"" ;;
    esac
    got=$(node "$root/tests/callers/expr.mjs" "$group" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_group" ] || fail "$event on $ref ($head $action draft=$draft labels=$labels): want the group $want_group, got $got"
    got=$(node "$root/tests/callers/expr.mjs" "$cancel" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_cancel" ] || fail "$event on $ref ($head $action draft=$draft labels=$labels): want cancel-in-progress $want_cancel, got $got"
    got=$(node "$root/tests/callers/expr.mjs" "$ciif" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_ci" ] || fail "$event on $ref ($head $action draft=$draft labels=$labels private=$private): want ci to run: $want_ci, got $got"
    got=$(node "$root/tests/callers/expr.mjs" "$vif" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_verdict" ] || fail "$event on $ref ($head $action draft=$draft private=$private): want verdict to run: $want_verdict, got $got"
    got=$(node "$root/tests/callers/expr.mjs" "$vname" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_name" ] || fail "$event on $ref ($head $action label=$lbl labels=$labels): want the verdict job's name $want_name, got $got"
    got=$(node "$root/tests/callers/expr.mjs" "$vother" "$ctx" 2>&1) || { fail "$row: $got"; continue; }
    [ "$got" = "$want_other" ] || fail "$event on $ref ($head $action label=$lbl labels=$labels): want other-label $want_other, got $got"
  done
}
# A drain's pushes to a ready pull request each run alone: the drain group is never taken, so the second
# push no longer cancels the first.
break_file=actions/verdict/concurrency.yml
break_from="&& format('@FILE@-{0}', github.ref)"
break_to="&& format('@FILE@-{0}', github.run_id)"
