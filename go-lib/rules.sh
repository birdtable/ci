#!/usr/bin/env bash
# The workflow rules: what go-lib.yml must keep, read from its text, so a change that breaks one is red
# here before any caller runs it. Its page: docs/go-lib.md, "The workflow's own rules".
#
#   no concurrency          a group set in a called workflow can cancel its caller.
#   the token               permissions is contents: read, once, at the top; no secret; no write.
#   its own commit          each job's first step refuses a commit it cannot name (the refusal's if:
#                           line and exit 1) and prints "birdtable/ci at", and each checkout of
#                           go-lib is at job.workflow_sha.
#   the cache               read only: no cache save, and every setup-go-lib passes cache: inputs.cache.
#   the deadline            a job that runs test.sh takes its timeout from matrix.minutes.
#   the counts              a job that runs test.sh runs go-lib's own actions/test-counts too.
#   the plan                every job but changes, gate, proof and os-report runs when, and only
#                           when, the plan's run object names it: if: reads
#                           fromJSON(needs.changes.outputs.run).<the job's own id>.
#   gate                    if: always(), and it needs every job but itself, proof and os-report.
#   the header              the file's first lines point to docs/go-lib.md.
#   the checkouts           in every .yml beside the file, each actions/checkout step sets
#                           persist-credentials: false.
#   out of the tree         in every .yml beside the file, a checkout of birdtable/ci is at .birdtable-ci, the
#                           next step moves it under RUNNER_TEMP, and nothing is read from .birdtable-ci/:
#                           no file of ci's is in the caller's tree when the caller's own steps run.
#
# In: $1 or WORKFLOW, the workflow file (.github/workflows/go-lib.yml when neither is given). Out: one line per broken rule,
# "rules: <file>:<line>: <what>", and exit 1 when any rule is broken.
set -uo pipefail

f=${1:-${WORKFLOW:-.github/workflows/go-lib.yml}}
[ -f "$f" ] || { echo "rules: $f: no such file"; exit 1; }

awk -v f="$f" '
function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
function strip(s) { sub(/[ \t]+#.*$/, "", s); return s }
{ line = $0 }
line ~ /^[ \t]*#/ { if (NR <= 5 && line ~ /docs\/go-lib\.md/) header = 1; next }
{ code = strip(line) }
code ~ /(^|[ \t])concurrency:/ { bad(NR, "concurrency: is set; a called workflow sets none") }
code ~ /secrets\./ || code ~ /^[ \t]+secrets:/ { bad(NR, "a secret is read; go-lib asks for none") }
code ~ /:[ \t]*write[ \t]*$/ { bad(NR, "a write permission; the token reads contents alone") }
code ~ /^permissions:/ { perms++; permline = NR; inperms = 1; next }
inperms && code ~ /^  [a-z-]+:/ {
  if (code !~ /^  contents:[ \t]*read[ \t]*$/) bad(NR, "permissions holds more than contents: read")
  else permok = 1
  next
}
inperms && code ~ /^[^ ]/ { inperms = 0 }
code ~ /^    permissions:/ { bad(NR, "a job sets its own permissions") }
code ~ /^jobs:/ { injobs = 1; next }
injobs && code ~ /^  [a-z][a-z0-9-]*:[ \t]*$/ {
  job = code; sub(/^  /, "", job); sub(/:.*/, "", job)
  jobs[++njobs] = job; jobline[job] = NR; steps = 0; next
}
injobs && job != "" {
  if (code ~ /^    if:/) { v = code; sub(/^    if:[ \t]*/, "", v); ifs[job] = v; ifline[job] = NR }
  if (code ~ /^    needs:/) { v = code; sub(/^    needs:[ \t]*/, "", v); needs[job] = v }
  if (code ~ /^    timeout-minutes:/) { v = code; sub(/^    timeout-minutes:[ \t]*/, "", v); tmo[job] = v }
  if (code ~ /^      - /) steps++
  if (steps == 1 && code ~ /echo "birdtable\/ci at \$WORKFLOW_SHA"/) first[job] = 1
  if (steps == 1 && index(code, "if [ \"$WORKFLOW_REPOSITORY\" != birdtable/ci ] || ! [[ \"$WORKFLOW_SHA\" =~ ^[0-9a-f]{40}$ ]]; then")) refuses[job] = 1
  if (steps == 1 && refuses[job] && code ~ /^[ \t]+exit 1$/) exits[job] = 1
  if (code ~ /go-lib\/test\.sh/) tests[job] = 1
  if (code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/test-counts[ \t]*$/) counts[job] = 1
  if (code ~ /uses:.*\/save([@ ]|$)/ || code ~ /uses:.*cache\/save/) bad(NR, "a cache save; the call reads the cache and never writes it")
  if (code ~ /path:[ \t]*\.birdtable-ci[ \t]*$/ && lastref !~ /ref:[ \t]*\$\{\{ job\.workflow_sha \}\}/)
    bad(NR, "go-lib is checked out at another commit than job.workflow_sha")
  if (code ~ /^[ \t]+ref:/) lastref = code
  if (code ~ /uses:.*actions\/setup-go-lib[ \t]*$/) { setup = NR; setupjob = job }
  if (setup && code ~ /^[ \t]+cache:/) { if (code !~ /cache:[ \t]*\$\{\{ inputs\.cache \}\}[ \t]*$/) bad(NR, "setup-go-lib is given another cache than inputs.cache"); setup = 0 }
  if (setup && NR > setup && code ~ /^      - /) { bad(setup, "setup-go-lib is not given cache: ${{ inputs.cache }}"); setup = 0 }
}
END {
  if (!header) bad(1, "the header does not point to docs/go-lib.md")
  if (perms != 1 || !permok) bad(permline + 0, "permissions is not contents: read, once, at the top")
  for (i = 1; i <= njobs; i++) {
    j = jobs[i]
    if (!first[j]) bad(jobline[j], "job " j ": its first step does not print birdtable/ci at its commit")
    if (!refuses[j] || !exits[j]) bad(jobline[j], "job " j ": its first step does not refuse a commit it cannot name")
    if (tests[j] && tmo[j] != "${{ matrix.minutes }}") bad(jobline[j], "job " j ": runs test.sh, and its timeout is not matrix.minutes")
    if (tests[j] && !counts[j]) bad(jobline[j], "job " j ": runs test.sh, and not actions/test-counts")
    if (j == "changes" || j == "proof" || j == "os-report") continue
    if (j == "gate") continue
    want = "needs.changes.result == '\''success'\'' && fromJSON(needs.changes.outputs.run)." j
    if (ifs[j] != want) bad(ifline[j] ? ifline[j] : jobline[j], "job " j ": if: is not " want)
    gatewant = gatewant (gatewant == "" ? "" : ", ") j
  }
  gatewant = "[changes, " gatewant "]"
  if (!("gate" in jobline)) bad(1, "no gate job")
  else {
    if (ifs["gate"] != "always()") bad(jobline["gate"], "job gate: if: is not always()")
    if (needs["gate"] != gatewant) bad(jobline["gate"], "job gate: needs is not " gatewant)
  }
  exit broken
}' "$f"
broken=$?

# The checkouts, in every shared workflow: each .yml beside the file, itself included.
for w in "$(dirname "$f")"/*.yml "$(dirname "$f")"/*.yaml; do
  [ -f "$w" ] || continue
  awk -v f="$w" '
  function endstep() {
    if (co && !kept) { printf "rules: %s:%d: a checkout without persist-credentials: false, which leaves the token in the clone\n", f, co; broken = 1 }
    co = 0; kept = 0
  }
  /^[ \t]*(#|$)/ { next }
  { code = $0; sub(/[ \t]+#.*$/, "", code); match(code, /^ */); ind = RLENGTH }
  inside && ind <= depth { endstep(); inside = 0 }
  !inside && code ~ /^ *- [a-z-]+:/ { inside = 1; depth = ind }
  code ~ /^ *(- )?uses:[ \t]*actions\/checkout@/ { co = NR }
  code ~ /^ *persist-credentials:[ \t]*false[ \t]*$/ { kept = 1 }
  END { endstep(); exit broken }
  ' "$w" || broken=1
done

# ci's own checkout, in every shared workflow: out of the caller's workspace by the next step.
for w in "$(dirname "$f")"/*.yml "$(dirname "$f")"/*.yaml; do
  [ -f "$w" ] || continue
  # public-text.yml checks out no caller's tree and runs none of its code: ci's files sit beside a clone
  # nothing is checked out from.
  [ "$(basename "$w")" = public-text.yml ] && continue
  awk -v f="$w" '
  function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
  function endstep() {
    if (!inside) return
    if (pending && !moved) bad(pending, "the step after this checkout of ci does not move it out of the caller\047s tree")
    pending = 0
    if (co && (ours || at)) { if (!at) bad(co, "a checkout of ci at another path than .birdtable-ci"); pending = co }
    co = 0; ours = 0; at = 0; moved = 0; inside = 0
  }
  /^[ \t]*(#|$)/ { next }
  { code = $0; sub(/[ \t]+#.*$/, "", code); match(code, /^ */); ind = RLENGTH }
  inside && ind <= depth { endstep() }
  !inside && code ~ /^ *- [a-z-]+:/ { inside = 1; depth = ind }
  code ~ /^ *(- )?uses:[ \t]*actions\/checkout@/ { co = NR }
  code ~ /^ *repository:[ \t]*\$\{\{ job\.workflow_repository \}\}[ \t]*$/ { ours = 1 }
  code ~ /^ *path:[ \t]*\.birdtable-ci[ \t]*$/ { at = 1 }
  index(code, "mv .birdtable-ci \"$RUNNER_TEMP/birdtable-ci\"") { moved = 1 }
  index(code, ".birdtable-ci/") { bad(NR, "ci is read from the caller\047s tree") }
  END { endstep(); if (pending) bad(pending, "this checkout of ci is never moved out of the caller\047s tree"); exit broken }
  ' "$w" || broken=1
done
exit "$broken"
