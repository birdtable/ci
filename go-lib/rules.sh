#!/usr/bin/env bash
# The workflow rules: what go-lib.yml, go-nightly.yml and go-release-proof.yml must keep, read from
# their text, so a change that breaks one is red here before any caller runs it. Its page:
# docs/go-lib.md, "The workflow's own rules".
#
#   no concurrency          a group set in a called workflow can cancel its caller.
#   the token               permissions is set once, at the top: contents: read in go-lib.yml, and
#                           contents: read with actions: read in the other two, which read the
#                           caller's runs; no secret; no write.
#   its own commit          each job's first step refuses a commit it cannot name (the refusal's if:
#                           line and exit 1) and prints "birdtable/ci at", and each checkout of
#                           go-lib is at job.workflow_sha.
#   the cache               go-lib.yml reads it only: no cache save, and every setup-go-lib passes
#                           cache: inputs.cache. go-nightly.yml likewise, but for its cache-write
#                           job, which saves and must. go-release-proof.yml passes cache: off.
#   the deadline            a job that runs test.sh takes its timeout from matrix.minutes.
#   the counts              a job that runs test.sh runs go-lib's own actions/test-counts too.
#   the package line        in go-lib.yml, such a job, but hunt, gives test-counts
#                           package-line: inputs.package-line and runner: matrix.runner.
#   the plan                every job but the planner (changes; proof in go-release-proof.yml),
#                           gate, proof and os-report runs when, and only when, the plan's run
#                           object names it: if: reads
#                           fromJSON(needs.<planner>.outputs.run).<the job's own id>.
#   gate                    if: always(), and it needs every job but itself, proof and os-report.
#                           go-release-proof.yml has none: its proof job is red on its own.
#   the release proof       go-release-proof.yml runs no test.sh; its proof job runs validate-sha
#                           before tree-proof, and no job checks out the caller but through
#                           validate-sha.
#   the header              the file's first lines point to its own page, docs/<file>.md.
#   the checkouts           in every .yml beside the file, each actions/checkout step sets
#                           persist-credentials: false.
#   out of the tree         in every .yml beside the file, a checkout of birdtable/ci is at .birdtable-ci, the
#                           next step moves it under RUNNER_TEMP, and nothing is read from .birdtable-ci/:
#                           no file of ci's is in the caller's tree when the caller's own steps run.
#
# In: $1 or WORKFLOW, the workflow file (.github/workflows/go-lib.yml when neither is given); PROFILE,
# go-lib, go-nightly or go-release-proof, the file's rules (its name's, when unset; go-lib's for any
# other name). Out: one line per broken rule, "rules: <file>:<line>: <what>", and exit 1 when any rule
# is broken.
set -uo pipefail

f=${1:-${WORKFLOW:-.github/workflows/go-lib.yml}}
[ -f "$f" ] || { echo "rules: $f: no such file"; exit 1; }
profile=${PROFILE:-$(basename "$f" .yml)}
case $profile in
go-lib | go-nightly | go-release-proof) ;;
*) profile=go-lib ;;
esac

awk -v f="$f" -v profile="$profile" '
function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
function strip(s) { sub(/[ \t]+#.*$/, "", s); return s }
# A step ends: in the release proof, an actions/checkout step must have been of go-lib (.birdtable-ci).
function endstep() {
  if (profile == "go-release-proof" && costep && !copath) bad(costep, "job " job ": checks out a commit other than through validate-sha")
  costep = 0; copath = 0
}
BEGIN {
  planner = profile == "go-release-proof" ? "proof" : "changes"
  cachewant = profile == "go-release-proof" ? "off" : "${{ inputs.cache }}"
}
{ line = $0 }
line ~ /^[ \t]*#/ { if (NR <= 5 && index(line, "docs/" profile ".md")) header = 1; next }
{ code = strip(line) }
code ~ /(^|[ \t])concurrency:/ { bad(NR, "concurrency: is set; a called workflow sets none") }
code ~ /secrets\./ || code ~ /^[ \t]+secrets:/ { bad(NR, "a secret is read; go-lib asks for none") }
code ~ /:[ \t]*write[ \t]*$/ { bad(NR, "a write permission; the token reads and never writes") }
code ~ /^permissions:/ { perms++; permline = NR; inperms = 1; next }
inperms && code ~ /^  [a-z-]+:/ {
  if (code ~ /^  contents:[ \t]*read[ \t]*$/) permok = 1
  else if (profile != "go-lib" && code ~ /^  actions:[ \t]*read[ \t]*$/) actionsok = 1
  else bad(NR, profile == "go-lib" ? "permissions holds more than contents: read" : "permissions holds more than contents: read and actions: read")
  next
}
inperms && code ~ /^[^ ]/ { inperms = 0 }
code ~ /^    permissions:/ { bad(NR, "a job sets its own permissions") }
code ~ /^jobs:/ { injobs = 1; next }
injobs && code ~ /^  [a-z][a-z0-9-]*:[ \t]*$/ {
  endstep()
  job = code; sub(/^  /, "", job); sub(/:.*/, "", job)
  jobs[++njobs] = job; jobline[job] = NR; steps = 0; next
}
injobs && job != "" {
  if (code ~ /^      - /) { endstep(); steps++ }
  if (code ~ /^    if:/) { v = code; sub(/^    if:[ \t]*/, "", v); ifs[job] = v; ifline[job] = NR }
  if (code ~ /^    needs:/) { v = code; sub(/^    needs:[ \t]*/, "", v); needs[job] = v }
  if (code ~ /^    timeout-minutes:/) { v = code; sub(/^    timeout-minutes:[ \t]*/, "", v); tmo[job] = v }
  if (steps == 1 && code ~ /echo "birdtable\/ci at \$WORKFLOW_SHA"/) first[job] = 1
  if (steps == 1 && index(code, "if [ \"$WORKFLOW_REPOSITORY\" != birdtable/ci ] || ! [[ \"$WORKFLOW_SHA\" =~ ^[0-9a-f]{40}$ ]]; then")) refuses[job] = 1
  if (steps == 1 && refuses[job] && code ~ /^[ \t]+exit 1$/) exits[job] = 1
  if (code ~ /go-lib\/test\.sh/) {
    tests[job] = 1
    if (profile == "go-release-proof") bad(NR, "job " job ": runs test.sh; the release proof runs no test")
  }
  if (code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/test-counts[ \t]*$/) counts[job] = 1
  if (index(code, "          package-line: ${{ inputs.package-line }}") == 1) lined[job] = 1
  if (index(code, "          runner: ${{ matrix.runner }}") == 1) labelled[job] = 1
  if (code ~ /uses:.*\/save([@ ]|$)/ || code ~ /uses:.*cache\/save/) {
    if (profile == "go-nightly" && job == "cache-write") saves = 1
    else bad(NR, profile == "go-nightly" ? "a cache save outside cache-write, the one job that writes the cache" : "a cache save; the call reads the cache and never writes it")
  }
  if (code ~ /uses:[ \t]*actions\/checkout@/) costep = NR
  if (costep && code ~ /path:[ \t]*\.birdtable-ci[ \t]*$/) copath = 1
  if (code ~ /path:[ \t]*\.birdtable-ci[ \t]*$/ && lastref !~ /ref:[ \t]*\$\{\{ job\.workflow_sha \}\}/)
    bad(NR, "go-lib is checked out at another commit than job.workflow_sha")
  if (code ~ /^[ \t]+ref:/) lastref = code
  if (job == "proof" && code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/validate-sha[ \t]*$/ && !validate) validate = NR
  if (job == "proof" && code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/tree-proof[ \t]*$/ && !treeproof) treeproof = NR
  if (code ~ /uses:.*actions\/setup-go-lib[ \t]*$/) setup = NR
  if (setup && code ~ /^[ \t]+cache:/) {
    v = code; sub(/^[ \t]+cache:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
    if (v != cachewant) bad(NR, "setup-go-lib is given another cache than " cachewant)
    setup = 0
  }
  if (setup && NR > setup && code ~ /^      - /) { bad(setup, "setup-go-lib is not given cache: " cachewant); setup = 0 }
}
END {
  endstep()
  if (!header) bad(1, "the header does not point to docs/" profile ".md")
  if (perms != 1 || !permok) bad(permline + 0, profile == "go-lib" ? "permissions is not contents: read, once, at the top" : "permissions is not contents: read and actions: read, once, at the top")
  if (profile != "go-lib" && !actionsok) bad(permline + 0, "permissions does not hold actions: read, which the runs lookup needs")
  if (profile == "go-nightly" && !saves) bad(jobline["cache-write"] + 0, "job cache-write does not write the cache with setup-go-lib/save")
  if (profile == "go-release-proof") {
    if (!validate) bad(jobline["proof"] + 0, "job proof does not run validate-sha")
    if (!treeproof) bad(jobline["proof"] + 0, "job proof does not run tree-proof")
    if (validate && treeproof && validate > treeproof) bad(treeproof, "job proof runs tree-proof before validate-sha")
  }
  for (i = 1; i <= njobs; i++) {
    j = jobs[i]
    if (!first[j]) bad(jobline[j], "job " j ": its first step does not print birdtable/ci at its commit")
    if (!refuses[j] || !exits[j]) bad(jobline[j], "job " j ": its first step does not refuse a commit it cannot name")
    if (tests[j] && tmo[j] != "${{ matrix.minutes }}") bad(jobline[j], "job " j ": runs test.sh, and its timeout is not matrix.minutes")
    if (tests[j] && !counts[j]) bad(jobline[j], "job " j ": runs test.sh, and not actions/test-counts")
    if (profile == "go-lib" && tests[j] && j != "hunt" && (!lined[j] || !labelled[j])) bad(jobline[j], "job " j ": runs test.sh, and does not give test-counts package-line and runner")
    if (j == planner || j == "gate" || j == "os-report") continue
    if (j == "proof" && profile != "go-release-proof") continue
    want = "needs." planner ".result == '\''success'\'' && fromJSON(needs." planner ".outputs.run)." j
    if (ifs[j] != want) bad(ifline[j] ? ifline[j] : jobline[j], "job " j ": if: is not " want)
    gatewant = gatewant (gatewant == "" ? "" : ", ") j
  }
  if (profile == "go-release-proof") {
    if ("gate" in jobline) bad(jobline["gate"], "a gate job; the release proof has none")
    exit broken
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
