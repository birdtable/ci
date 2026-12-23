#!/usr/bin/env bash
# verdict's own rules, run before alls-green judges the jobs' results. See docs/verdict.md.
#
# In (environment): NEEDS, the needs object (toJSON(needs)); MAY_SKIP, a JSON list of the job ids
# the caller lets be skipped; SKIP, the JSON list of job ids the changes job ordered skipped, or
# empty when no changes job ran; HUNT, non-empty on a hunt dispatch; CALL_SKIPPED, true when the
# caller's if: skipped its whole call; OTHER_LABEL, true when the test caller says this event is a label
# that changes nothing; PROOF, true when this required job uploads the proof;
# DRAIN_NEEDS_LABEL, empty or the label a push to a ready drain needs; API_BUDGET, empty or a whole
# number of GitHub API calls the run may make; OWN_CI, true or false, whether the action runs own-ci.sh
# after this (action.yml's default is true); and the run's event:
# EVENT_NAME (pull_request, merge_group, push), EVENT_ACTION, EVENT_LABEL (the label a labeled event
# added, or empty), HEAD_REF, DRAFT (true, false or empty) and LABELS (a JSON list of the pull request's
# label names, or null).
# Out: to $GITHUB_OUTPUT (stdout when unset) allowed-skips=<JSON list>, whole-call-skipped=true or
# false, and proof-tree=<tree> or proof-tree=; one line per skipped job with why; and exit 1 with a
# ::error line when a rule here makes the run red.
set -euo pipefail

red() {
  echo "::error title=verdict::$*"
  exit 1
}

# own-ci is on unless the caller writes own-ci: false, and that opt-out is named in the log and in the
# summary, first, so a run that is red for another reason names it too. Any other value is red: a typo
# must neither turn the check off nor pass unseen. The value is not echoed.
case ${OWN_CI:-} in
true) ;;
false)
  own_ci_off="own-ci: off, by own-ci: false on this step: it does not check that the repository's workflows are calls of birdtable/ci"
  echo "$own_ci_off"
  echo "$own_ci_off" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
  ;;
*) red "own-ci is not true or false" ;;
esac

# A hunt dispatch runs named tests to see a guard go red, so it proves nothing about the tree. A
# green verdict at the head it ran on would stand for a whole run, so it is red whatever its jobs
# end as. The value is not echoed: it is the dispatch's free text.
if [ -n "${HUNT:-}" ]; then
  red "a hunt dispatch gives no verdict: it is red whatever its jobs end as"
fi

# Job ids are [A-Za-z_][A-Za-z0-9_-]*; anything else in a list is refused, so no name can carry a
# newline or a workflow command into the log or the output file.
id_list='type == "array" and all(.[]; type == "string" and test("^[A-Za-z_][A-Za-z0-9_-]*$"))'

jq -e 'type == "object"' >/dev/null 2>&1 <<<"${NEEDS:-}" ||
  red "needs is not a JSON object: pass needs: \${{ toJSON(needs) }}"

may_skip=${MAY_SKIP:-[]}
jq -e "$id_list" >/dev/null 2>&1 <<<"$may_skip" ||
  red "may-skip is not a JSON list of job ids, e.g. '[\"test\"]'"

unknown=$(jq -r --argjson needs "$NEEDS" '[.[] | select($needs[.] == null)] | join(", ")' <<<"$may_skip")
[ -z "$unknown" ] || red "may-skip names a job that is not in needs: $unknown"

for flag in call-skipped:CALL_SKIPPED other-label:OTHER_LABEL proof:PROOF; do
  var=${flag#*:}
  case ${!var:-false} in true | false) ;; *) red "${flag%%:*} is not true or false" ;; esac
done

# A label that is not ci:full, ci:os or ci:race-all changes nothing a run proves. The test caller's if:
# skips the call on it, and its name: gives this job another name than verdict, so the head keeps the
# verdict it had. other-label is the caller's word for that event, and it is held to the run's own event
# and to every need skipped: true on anything else is red, so the input alone passes no run. The names
# ignore case, as the caller's contains() does. The label is the event's text and is never printed.
if [ "${OTHER_LABEL:-false}" = true ]; then
  shape="take the test caller's shape whole (docs/own-ci.md)"
  if [ "${EVENT_NAME:-}" != pull_request ] || [ "${EVENT_ACTION:-}" != labeled ] || [ -z "${EVENT_LABEL:-}" ]; then
    red "other-label is true on a run that is not a pull request's labeled event: $shape"
  fi
  case $(printf '%s' "$EVENT_LABEL" | tr '[:upper:]' '[:lower:]') in
  ci:full | ci:os | ci:race-all) red "other-label is true, and the label is one that changes what runs: $shape" ;;
  esac
  jq -e 'length > 0 and all(.[]; .result == "skipped")' >/dev/null <<<"$NEEDS" ||
    red "other-label is true, and not every need was skipped: $shape"
  echo "verdict: this label changes nothing: no job ran for it, and the head's own verdict stands"
  {
    echo "allowed-skips=$(jq -c 'keys' <<<"$NEEDS")"
    echo "whole-call-skipped=true"
    echo "proof-tree="
  } >>"${GITHUB_OUTPUT:-/dev/stdout}"
  exit 0
fi

# A push to a ready drain (a drain-* branch, not a draft) runs the call only when the pull request
# has drain-needs-label: without it the call is skipped, and call-skipped would pass that as green
# though nothing proved the new head. So it is red. Marking the drain ready, or labelling it ci:full,
# ci:os or ci:race-all, is no push and runs the call. Neither the branch name nor the labels are
# printed: they are the event's.
drain_label=${DRAIN_NEEDS_LABEL:-}
if [ -n "$drain_label" ]; then
  [[ $drain_label =~ ^[[:print:]]+$ ]] || red "drain-needs-label is not one line of printable text"
  labels=${LABELS:-null}
  [ "$labels" != null ] || labels='[]'
  jq -e 'type == "array" and all(.[]; type == "string")' >/dev/null 2>&1 <<<"$labels" ||
    red "the pull request's labels are not a JSON list of names"
  # Both ignore case, as the caller's startsWith() and contains() do.
  head_ref=$(printf '%s' "${HEAD_REF:-}" | tr '[:upper:]' '[:lower:]')
  if [ "${EVENT_ACTION:-}" = synchronize ] && [[ $head_ref == drain-* ]] && [ "${DRAFT:-}" != true ] &&
    ! jq -e --arg l "$drain_label" 'any(.[]; ascii_downcase == ($l | ascii_downcase))' >/dev/null <<<"$labels"; then
    red "a push to a ready drain without $drain_label runs no proof of its head: set it to draft and ready again, or label it ci:full, ci:os or ci:race-all"
  fi
fi

# A pull request whose caller skipped the call ran no suite, and a ruleset requires this verdict, so a
# green here would land it unproved: it is red, whatever the needs ended as. A merge_group run never
# skips, and a skip on any other event (a push) is judged below as before. EVENT_NAME is the run's own
# event, never printed.
if [ "${CALL_SKIPPED:-false}" = true ] && [ "${EVENT_NAME:-}" = pull_request ]; then
  red "no suite ran on this pull request: label it ci:full, or land it through a drain or the merge queue"
fi

# A caller that skips its whole call (an if: on its ci job) passes the same condition, negated, as
# call-skipped. Only when it is true, and at least one need exists, and every need was skipped, is the
# skip ordered: then alls-green, which is red on a skip it was not told of, is not run. When any need
# ran, the ordinary rules below apply, so call-skipped never turns a red or a cancelled job green.
if [ "${CALL_SKIPPED:-false}" = true ] &&
  [ "$(jq 'length' <<<"$NEEDS")" -gt 0 ] &&
  jq -e 'all(.[]; .result == "skipped")' >/dev/null <<<"$NEEDS"; then
  echo "verdict: the caller skipped the whole call"
  {
    echo "allowed-skips=$(jq -c 'keys' <<<"$NEEDS")"
    echo "whole-call-skipped=true"
    echo "proof-tree="
  } >>"${GITHUB_OUTPUT:-/dev/stdout}"
  exit 0
fi

if [ -n "${SKIP:-}" ]; then
  jq -e "$id_list" >/dev/null 2>&1 <<<"$SKIP" ||
    red "skip is not a JSON list of job ids: pass the changes job's skip output as it is"
  # A skip is allowed only where the caller allows it and changes ordered it.
  allowed=$(jq -c --argjson skip "$SKIP" '[.[] | select(. as $j | $skip | index($j))]' <<<"$may_skip")
else
  allowed=$(jq -c '.' <<<"$may_skip")
fi

jq -r --argjson allowed "$allowed" --argjson may "$may_skip" --arg changes "${SKIP:+yes}" '
  to_entries[] | select(.value.result == "skipped") | .key as $j |
  if ($allowed | index($j)) then
    "\($j): skipped, allowed: in may-skip\(if $changes == "yes" then ", and changes ordered it skipped" else "" end)"
  elif ($may | index($j)) then
    "\($j): skipped, and should have run: changes did not order it skipped"
  else
    "\($j): skipped, and should have run: not in may-skip"
  end' <<<"$NEEDS"

# The run's GitHub API calls: the sum of the files named count under API_CALLS_DIR, one per job that
# counted (go-lib/api-calls.sh), which the action downloads from the run's api-calls-* artifacts. It
# is printed and put in the summary; no file counts none. With API_BUDGET, a whole
# number, the verdict is red when the sum is over it. Unset, it only reports.
api_budget=${API_BUDGET:-}
if [ -n "$api_budget" ] && ! [[ $api_budget =~ ^[0-9]{1,9}$ ]]; then
  red "api-budget is not a whole number"
fi
api_calls=0
if [ -n "${API_CALLS_DIR:-}" ] && [ -d "$API_CALLS_DIR" ]; then
  while IFS= read -r f; do
    n=$(tr -d '[:space:]' <"$f")
    [[ $n =~ ^[0-9]{1,9}$ ]] || red "an api-calls file does not hold a whole number"
    api_calls=$((api_calls + 10#$n))
  done < <(find "$API_CALLS_DIR" -type f -name count | sort)
fi
api_line="api-calls: run $api_calls"
[ -z "$api_budget" ] || api_line="$api_line (budget $api_budget)"
echo "$api_line"
echo "$api_line" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
# The annotation the weekly sweep (api-calls-sweep.sh) reads: a job summary is not served by the API.
echo "::notice title=api-calls::run $api_calls"
if [ -n "$api_budget" ] && [ "$api_calls" -gt "$api_budget" ]; then
  red "the run made $api_calls GitHub API calls, over api-budget $api_budget"
fi

# The proof (SPEC §8): with proof: true, the tree a need's proof-tree output names is uploaded as
# proved-tree-<tree> only when every need succeeded, so a red job of the caller's own beside the call
# means no artifact. The upload step runs after alls-green, so a red verdict uploads nothing either.
proof_tree=''
if [ "${PROOF:-false}" = true ]; then
  trees=$(jq -r '[.[] | .outputs["proof-tree"] // empty | select(. != "")] | unique | .[]' <<<"$NEEDS")
  if [ -z "$trees" ]; then
    echo "proof: no need set proof-tree, so nothing is uploaded"
  elif [ "$(printf '%s\n' "$trees" | wc -l | tr -d ' ')" != 1 ] || ! [[ $trees =~ ^[0-9a-f]{40}$ ]]; then
    red "proof: the needs' proof-tree outputs are not one 40-hex tree id"
  else
    bad=$(jq -r '[to_entries[] | select(.value.result != "success") | .key] | join(", ")' <<<"$NEEDS")
    if [ -n "$bad" ]; then
      echo "proof: nothing is uploaded: not every need succeeded ($bad)"
    else
      proof_tree=$trees
      echo "proof: proved-tree-$trees, every need green"
    fi
  fi
fi

{
  echo "allowed-skips=$allowed"
  echo "whole-call-skipped=false"
  echo "proof-tree=$proof_tree"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
