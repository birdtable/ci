#!/usr/bin/env bash
# The workflow rules of make-lib.yml: what the file must keep, read from its text with yq and jq, so a
# change that breaks one is red here before any caller runs it. Its page: docs/make-lib.md, "The
# workflow's own rules".
#
#   the header        the file's first lines point to its own page, docs/make-lib.md.
#   no concurrency    neither the file nor a job sets concurrency:: a group set in a called workflow
#                     can cancel its caller.
#   the token         permissions is contents: read at the top and in each job that sets its own, and
#                     nothing more; workflow_call declares no secret and no line reads one.
#   the pins          every uses: of another repository names a full commit; the workflow's own
#                     actions are read from ./../../_temp/birdtable-ci/.
#   its own commit    each job's first step prints "birdtable/ci at" the commit job.workflow_sha names,
#                     and is red (exit 1) when it names none.
#   the checkouts     each actions/checkout step sets persist-credentials: false. A checkout of
#                     birdtable/ci is at job.workflow_sha, into .birdtable-ci, and the next step moves it
#                     under RUNNER_TEMP: no file of ci's is in the caller's tree when make runs.
#   the macOS rows    target-macos is target word for word, its steps, name, runs-on and
#                     timeout-minutes, but for what it reads: target the plan's .other rows,
#                     target-macos its .macos rows, with strategy.max-parallel the plan's max-parallel.
#                     Every other job runs on ubuntu-latest, so no macOS runner is held outside the cap.
#   the plan          target and target-macos each run when, and only when, the plan's output of their
#                     own name is true.
#   the deadline      target and target-macos take timeout-minutes from matrix.minutes, which the
#                     settings hold to 10 at most; every other job's is 10 at most.
#   gate              if: always(), and it needs every other job.
#
# In: $1 or WORKFLOW, the workflow file (.github/workflows/make-lib.yml when neither is given). Needs
# yq (mikefarah's, v4) and jq. Out: one line per broken rule, "rules: <file>: <what>", and exit 1 when
# any rule is broken.
set -uo pipefail

f=${1:-${WORKFLOW:-.github/workflows/make-lib.yml}}
[ -f "$f" ] || { echo "rules: $f: no such file"; exit 1; }

header=$(head -n 5 "$f")
json=$(yq -o=json '.' "$f") || { echo "rules: $f: not YAML that yq reads"; exit 1; }

lines=$(jq -r --arg header "$header" --rawfile text "$f" '
def j: .jobs // {};
def otherjobs: j | to_entries | map(select(.key != "target" and .key != "target-macos"));
def pinned: test("^[^@]+@[0-9a-f]{40}$") or startswith("./../../_temp/birdtable-ci/");
def checkout: (.uses // "") | startswith("actions/checkout@");
def ciout: (.with.repository // "") == "${{ job.workflow_repository }}";
def readonly: . == {"contents": "read"};
[
  (if ($header | contains("docs/make-lib.md")) then empty else "the header does not point to its page, docs/make-lib.md" end),

  (if has("concurrency") then "the file sets concurrency:, which can cancel its caller" else empty end),
  (j | to_entries[] | select(.value | has("concurrency")) | "job \(.key): sets concurrency:, which can cancel its caller"),

  (if (.permissions | readonly) then empty else "the top-level permissions are not contents: read alone" end),
  (j | to_entries[] | select(.value | has("permissions")) | select(.value.permissions | readonly | not)
    | "job \(.key): its permissions are not contents: read alone"),
  (if (.on.workflow_call.secrets // null) == null then empty else "workflow_call declares a secret; make-lib takes none" end),
  (if ($text | test("secrets\\.|\\$\\{\\{([^}]*[^A-Za-z0-9_.-])?secrets([^A-Za-z0-9_-]|$)")) then "a line reads a secret; make-lib takes none" else empty end),

  (j | to_entries[] | .key as $j | (.value.steps // [])[] | select(has("uses")) | select(.uses | pinned | not)
    | "job \($j): \(.uses) is not pinned by a full commit"),

  (j | to_entries[] | .key as $j | (.value.steps // []) as $s
    | if ($s | length) == 0 then "job \($j): has no steps"
      elif (($s[0].env.WORKFLOW_SHA // "") != "${{ job.workflow_sha }}")
        or (($s[0].run // "") | (contains("birdtable/ci at $WORKFLOW_SHA") and contains("exit 1")) | not)
      then "job \($j): its first step does not name the workflow'"'"'s own commit, red when it names none"
      else empty end),

  (j | to_entries[] | .key as $j | (.value.steps // []) as $s | range(0; $s | length) as $i | $s[$i]
    | select(checkout)
    | (if (.with // {})["persist-credentials"] == false then empty
       else "job \($j): step \($i + 1): a checkout keeps its credential (persist-credentials: false is not set)" end),
      (select(ciout)
        | if (.with.ref // "") != "${{ job.workflow_sha }}" then "job \($j): step \($i + 1): birdtable/ci is checked out at another commit than job.workflow_sha"
          elif (.with.path // "") != ".birdtable-ci" then "job \($j): step \($i + 1): birdtable/ci is checked out elsewhere than .birdtable-ci"
          elif (($s[$i + 1].run // "") | test("^mv \\.birdtable-ci \"\\$RUNNER_TEMP/birdtable-ci\"\\s*$") | not)
          then "job \($j): step \($i + 1): the next step does not move .birdtable-ci under RUNNER_TEMP"
          else empty end)),
  (j | to_entries[] | .key as $j | (.value.steps // [])[] | select(has("run")) | select(.run | test("\\.birdtable-ci/"))
    | "job \($j): a step reads .birdtable-ci/, which is in the caller'"'"'s tree"),

  (if (j | has("target") and has("target-macos")) | not then "no job target and target-macos; make-lib runs its rows in both"
   else
     j.target as $t | j["target-macos"] as $m
     | (if $m.steps == $t.steps then empty else "job target-macos: its steps are not target'"'"'s, word for word" end),
       (["name", "runs-on", "timeout-minutes", "needs", "permissions", "defaults"][] as $k
         | if $m[$k] == $t[$k] then empty else "job target-macos: its \($k) is not target'"'"'s" end),
       (if $t.strategy.matrix.include == "${{ fromJSON(needs.changes.outputs.targets-by-os).other }}" then empty
        else "job target: its matrix is not the plan'"'"'s .other rows" end),
       (if $m.strategy.matrix.include == "${{ fromJSON(needs.changes.outputs.targets-by-os).macos }}" then empty
        else "job target-macos: its matrix is not the plan'"'"'s .macos rows" end),
       (if ($m.strategy["max-parallel"] // "") == "${{ fromJSON(needs.changes.outputs.max-parallel) }}" then empty
        else "job target-macos: strategy.max-parallel is not the plan'"'"'s max-parallel, so the macOS rows are uncapped" end),
       (if $t.if == "needs.changes.outputs.target == '"'"'true'"'"'" then empty else "job target: its if: is not the plan'"'"'s target" end),
       (if $m.if == "needs.changes.outputs.target-macos == '"'"'true'"'"'" then empty else "job target-macos: its if: is not the plan'"'"'s target-macos" end),
       (if $t["timeout-minutes"] == "${{ matrix.minutes }}" then empty else "job target: its timeout-minutes is not matrix.minutes" end)
   end),

  (otherjobs[] | select(.value["runs-on"] != "ubuntu-latest")
    | "job \(.key): runs on \(.value["runs-on"] | tostring), not ubuntu-latest; only target-macos holds a macOS runner, under the cap"),
  (otherjobs[] | select((.value["timeout-minutes"] | type) != "number" or .value["timeout-minutes"] > 10 or .value["timeout-minutes"] < 1)
    | "job \(.key): its timeout-minutes is not 10 at most"),

  (if (j | has("gate")) | not then "no job gate, the one result of the call"
   else
     (if j.gate.if == "always()" then empty else "job gate: its if: is not always()" end),
     (if ((j.gate.needs // []) | sort) == (j | keys | map(select(. != "gate")) | sort) then empty
      else "job gate: it does not need every other job" end)
   end)
] | .[]' <<<"$json") || { echo "rules: $f: jq failed"; exit 1; }

if [ -n "$lines" ]; then
  while IFS= read -r l; do echo "rules: $f: $l"; done <<<"$lines"
  exit 1
fi
echo "rules: $f: kept"
