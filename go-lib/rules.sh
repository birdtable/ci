#!/usr/bin/env bash
# The workflow rules: what go-lib.yml, go-nightly.yml, go-release-proof.yml, go-release.yml,
# go-flake-hunt.yml, go-golden-update.yml and go-tools.yml must keep, read from their text, so a change that breaks one is red here before
# any caller runs it. Its page: docs/go-lib.md, "The workflow's own rules"; go-release.yml's are in
# docs/go-release.md too, go-flake-hunt.yml's in docs/go-flake-hunt.md, go-golden-update.yml's in
# docs/go-golden-update.md, go-tools.yml's in docs/go-tools.md and tag-push.yml's in docs/tag-push.md.
#
#   no concurrency          a group set in a called workflow can cancel its caller. go-tools.yml alone sets one, on its job,
#                           in a group no caller has, so that a newer push ends an older writer.
#   the token               permissions is set once, at the top: contents: read in go-lib.yml and
#                           go-flake-hunt.yml, and
#                           contents: read with actions: read in the others, which read the
#                           caller's runs; no job sets its own; no secret; no write. In
#                           go-release.yml, two jobs alone set their own: publish, contents: write and
#                           nothing more, the one write to a repository of the shared workflows, and sign,
#                           contents: read, id-token: write and attestations: write and nothing more. No
#                           other job, and not the top, has either of those two. go-release.yml,
#                           go-lib.yml and go-release-proof.yml declare secrets, modules-app-id and
#                           modules-app-key, and no other; in each, job modules alone reads them, as it
#                           alone reads an app token. Job modules passes VISIBILITY,
#                           github.event.repository.visibility: private-modules needs a private
#                           repository; in go-release.yml job guard passes it too.
#   its own commit          each job's first step refuses a commit it cannot name (the refusal's if:
#                           line and exit 1) and prints "birdtable/ci at", and each checkout of
#                           go-lib is at job.workflow_sha.
#   the cache               go-lib.yml reads it only: no cache save, and every setup-go-lib passes
#                           cache: inputs.cache; but for npm's download cache, saved from
#                           setup-node-npm's steps.node path and key, its if exactly the five
#                           conditions npmend names (a push of the default branch, its own run,
#                           no exact hit), joined by && alone. go-nightly.yml likewise, but for its cache-write
#                           job (and cache-write-macos), which saves and must, and its parts job, whose two saves keep the
#                           test times: one under go-lib-times-v1- (a package) and one under
#                           go-lib-test-times-v1- (a test), and only when the check passed,
#                           on main's own commit by schedule or dispatch, and it put a runner's time of that
#                           kind in. Which runners' times are taken, parts.sh reads from each record's state,
#                           which unit, os-leg and os-leg-macos write and upload as their last steps before
#                           the API calls' report, word for word. go-release-proof.yml passes cache: off.
#                           go-release.yml gives each setup-go cache: false and each setup-node
#                           package-manager-cache: false.
#   the cache's scopes      in go-lib.yml and go-nightly.yml, a job that reads the cache asks for a scope that
#                           go-lib/plan.sh gives go-nightly.yml's cache-write (setup-go-lib's scope, the job's id
#                           when it names none); the jobs that start cold are a list for each of the two, by name
#                           and reason, and a name on it whose scope is written, or that reads no cache, is red too.
#   the macOS chain         in go-nightly.yml, the macOS rows run only in deps-leg-macos,
#                           cache-write-macos, os-leg-macos, race-macos, extra-check-macos and os-report, in that
#                           order, one after another (needs the one before, if: !cancelled()), each
#                           with strategy.max-parallel the plan's max-parallel. The -macos copies run
#                           their source's steps word for word, and the sources read .other rows.
#   the hunt's macOS copy  in go-flake-hunt.yml, hunt reads the plan's hunt-by-os.other rows and hunt-macos the
#                           macos rows, with strategy.max-parallel the plan's max-parallel; hunt-macos runs
#                           hunt's steps word for word.
#   the deadline            a job that runs test.sh takes its timeout from matrix.minutes. In
#                           go-flake-hunt.yml, every job's timeout-minutes is matrix.minutes or 10 at
#                           most.
#                           In a job that runs extra-check.sh, the step that runs it takes matrix.minutes,
#                           as its timeout-minutes and its env MINUTES: the entry's timeout, which the
#                           settings cap, 10 in go-lib.yml, 60 in go-nightly.yml. The job takes
#                           matrix.job-minutes, which leaves its set-up time of its own.
#   the counts              a job that runs test.sh runs go-lib's own actions/test-counts too.
#   the tests' names        a step that uses actions/test-counts gives it names: ${{ inputs.target-repository
#                           == '' }}, so a run that tests another repository lists none.
#   the package line        in go-lib.yml, such a job, but hunt, gives test-counts
#                           package-line: inputs.package-line and runner: matrix.runner.
#   prepare everywhere      in go-lib.yml, go-nightly.yml and go-release-proof.yml, every job that sets up
#                           Go with setup-go-lib, but the planner, runs prepare after it, if: inputs.prepare
#                           != empty alone (cache-write and cache-write-macos: && inputs.tools-bin too).
#   user namespaces         in go-lib.yml, go-nightly.yml, go-flake-hunt.yml, go-release-proof.yml and
#                           go-golden-update.yml, every job that runs test.sh, extra-check.sh, fuzz.sh or
#                           golden-test.sh runs go-lib/userns.sh in a step before it, with no if:, LABEL its
#                           own runs-on, and env RUNNER_OS and RUNNER_ENVIRONMENT from the runner context.
#   the plan                every job but the planner (changes; proof in go-release-proof.yml; plan
#                           in go-flake-hunt.yml),
#                           gate and os-report runs when, and only when, the plan's run
#                           object names it: if: reads
#                           fromJSON(needs.<planner>.outputs.run).<the job's own id>.
#                           parts, which needs the test jobs, has always() && before it.
#                           go-release.yml has no plan of this form: its needs are below.
#   gate                    if: always(), and it needs every job but itself and os-report.
#                           go-release-proof.yml and go-release.yml have none: a red job is red on
#                           its own.
#   the proof in gate       in go-lib.yml and go-nightly.yml, job gate gives its answer (the step gate)
#                           before it checks out the caller, once, if: needs.changes.outputs.full ==
#                           'true' alone. The next step is proof, with no if:, its env: and its run: word
#                           for word. After it come the API call count's two steps, word for word, and no
#                           other, so no file of the caller's is run there. The outputs gate and proof-tree
#                           are those two steps' own, and no step but the one that keeps the count has
#                           continue-on-error.
#   the sealed inputs       in go-nightly.yml, the steps seal and "the sealed inputs" of job fuzz follow "the failing
#                           inputs" word for word: the owner's number, the visibility public, the one path and the
#                           artifact's name. No other line of code there names fuzz-seal, fuzz-sealed or fuzz-recipient.
#                           go-lib/fuzz-seal.sh, beside this script, has the sha256 below, comments too. The
#                           fuzz-recipient.txt beside it is one line, age1tagpq1 and 2005 characters of bech32,
#                           and not age's own test key, whose private half is public.
#   the release proof       go-release-proof.yml runs no test.sh; its proof job runs validate-sha
#                           before tree-proof, and no job checks out the caller but through
#                           validate-sha. go-release.yml likewise, with verdict as that job.
#   the release             go-release.yml's needs are verdict: guard; modules: guard, verdict;
#                           engine: guard, verdict, modules; start: guard, engine; build and rebuild: guard, verdict,
#                           engine, modules; install: guard, build, modules; os: guard, verdict, modules;
#                           check: guard, engine, build, rebuild, install, os; sign: guard, verdict, check;
#                           publish: guard, verdict, check, sign. A run: script reads no ${{ }}: each input and
#                           each *-command reaches it through env:. Each job that runs
#                           build-command sets GORELEASER_CURRENT_TAG to inputs.tag. publish runs
#                           only on the tag and when guard, verdict and check are green, and sign too, or
#                           skipped where guard says nothing is to be signed (its if:,
#                           word for word, starting with !cancelled()), and runs release-publish.sh,
#                           which no other job runs; the file itself runs no gh release. A job with
#                           an if: whose needs, however far back, hold a job with an if: starts its
#                           own with !cancelled() or always(). canary-publish-if.yml, beside it, has
#                           the needs: and if: of install, check, sign and publish word for word, but for the
#                           one term that lets the canary skip its sign.
#   the signature           go-release.yml's sign job is, word for word but for its comments and the commits of its
#                           actions, what signwant() below holds: the engine job's first four steps, check's
#                           release held to its digest, actions/attest given the folder of its assets alone, the
#                           upload of the attestation, and the API call count's two steps. So the one job that
#                           holds the run's identity has no environment:, no cache, no secret, no checkout of the
#                           caller's and no command but go-lib's. actions/attest is at a full commit, in sign
#                           alone. guard and check are given ATTEST, the input attest, and publish runs
#                           release-publish.sh hold, create, read and public in that order, word for word, with
#                           ATTEST from the input too, not from guard, so its script refuses by itself; hold is
#                           given SIGNER, this very workflow file, written there and never an input, and
#                           SIGNER_SHA, the commit the run used.
#   the engine image        go-release.yml's engine job keeps its container step (id: container,
#                           if: matrix.container != '' word for word, running release-container.sh)
#                           and the upload of its record (runner-image-${{ matrix.pass }}-${{
#                           matrix.target }}, no if:, if-no-files-found: error), which check reads.
#   the API call count      a step named "keep the API call count", or one that names an artifact api-calls-, is
#                           that step word for word, in each file read here: if: always(), continue-on-error: true,
#                           and the upload of the count. A count that cannot be uploaded turns no job red.
#   the darwin engine       and, after both its uploads, the step that runs release-start.sh with TARGET
#                           and ENGINE_PATH, if: startsWith(matrix.target, 'darwin_') && runner.os ==
#                           'macOS' word for word, with nothing else in the step (no shell:, no
#                           working-directory:, no other env:) and no continue-on-error in the job, but on
#                           the one step that keeps the API call count.
#                           It refuses an engine that is uploaded already, so build and rebuild keep
#                           their if: word for word: engine green, or skipped when no engine was planned.
#                           No CI run goes through that wiring before a caller's release or dry run.
#   the Windows start       go-release.yml's start job is, word for word but for its comments and the commits of its
#                           actions, what startwant() below holds: a dry run alone, on windows-latest, with the engine
#                           job's first four steps, build's engine held to its digest, and release-start-windows.sh
#                           given TARGET and ENGINE alone, after which there are the API call count's two steps and no
#                           other. So it checks out nothing of the caller's, uploads nothing that another job reads, and
#                           cannot pass a red start by. No job needs it: each job's needs are pinned above.
#   the release's check     go-release.yml's check job runs, once each and in this order, release-check.sh, the
#                           download of install-digest-*, release-artifacts.sh install-digest, release-digest.sh
#                           compare and the upload of the release. The first and the last have no if:, the three
#                           between them only if: fromJSON(needs.guard.outputs.run).digest, and none has a key besides
#                           those it needs (no shell:, no working-directory:). release-check.sh is given guard's
#                           engine matrix as ROWS, which says what is built once. Nothing else is downloaded after
#                           release-check.sh, and nothing else is uploaded there but the API call count.
#   the release's artifacts in go-release.yml each upload but the API call count has an id, and its artifact-digest is
#                           an output of its job, word for word (a slot for each row of a matrix). Each download
#                           keeps its zip (skip-decompress: true) in a folder under ${{ runner.temp }}/artifacts/, and
#                           the next step, on the same if:, holds it with release-artifacts.sh to the digest that
#                           output gives, with env: and run: alone.
#   continue-on-error       in every job of go-release.yml, no line of code holds the word, on the job, on a
#                           step or in a script, but the one step that keeps the API call count.
#   defaults:               go-release.yml has one, run: shell: bash, at the top, and nothing else; no job sets its own,
#                           and no step has a shell:.
#                           Without it a run: step on Linux has no pipefail.
#                           Another shell or folder there would be that of every run: step.
#   the keys                in every .yml beside the file, outside a block scalar (a run: |, an if: >-), a key is
#                           written plain: no quotes, no ? before it, no space before its colon, and not in a {...}
#                           mapping, its { last on the line or not; no dash alone on its line, no anchor, no alias, no tag; a [...] closes on its line. GitHub reads each of
#                           those as the same key, and the rules here, which read text, do not.
#   the jobs: line          in every .yml beside the file, exactly one line is `jobs:` and nothing more, no comment
#                           either: the rules by job start there, and see no job in a file that writes it another way.
#   the job ids             in every .yml beside the file, each line under jobs: that is indented less than four is a job's
#                           id of a-z, 0-9 and dash, two spaces in, with nothing after its colon, and the first line
#                           there is one. The rules by job know a job by that line alone: another job's lines would
#                           count to the job before it, and the gate would not have to need it.
#   the golden update       go-golden-update.yml has one job, update: contents: read at the top and nothing
#                           else, no secret, no `git push`, no ${{ }} in a run: script, setup-go with
#                           cache: false. The caller's code is checked out at steps.head.outputs.sha alone, the
#                           commit golden-head.sh resolved. The changed-goldens step and the upload run
#                           if: !cancelled(), and the upload names if-no-files-found: error.
#   go-tools.yml            from permissions: on, the file is go-lib/go-tools.shape, word for word, but for comments,
#                           blank lines and the commit after an action's @: contents: read alone, one job, prepare the one
#                           thing it runs of the caller's code, and Node, prepare and the write only on a miss. Above that
#                           line there are the inputs of workflow_call and nothing more. Without that text it is red.
#   tag-push.yml            the token: permissions is contents: read alone at the top; job push alone sets its own,
#                           contents: write alone; job records-pr alone, contents: write and pull-requests: write.
#                           Exactly four jobs: make, push (needs [make]), records-pr (needs [make, push], its if:
#                           word for word) and verify (needs [make, push], its if: word for word; it sets no permissions and
#                           reads no github.token). github.token is read only as GH_TOKEN: ${{ github.token }} in the env of a
#                           run step of push or records-pr, never in a uses: step; no run: script reads ${{ }}; each
#                           job runs tag-push-event.sh with EVENT_NAME: ${{ github.event_name }}; tag-push-tasks.sh runs
#                           in make and verify alone, tag-push-push.sh in push alone, tag-push-records.sh in records-pr alone,
#                           tag-push-verify.sh in verify alone.
#   the header              the file's first lines point to its own page, docs/<file>.md.
#   the scan's record       go-nightly.yml's deps job uploads the artifact vuln-<vuln-sha>.
#   the history             in go-lib.yml, go-nightly.yml and go-flake-hunt.yml, each checkout of the caller takes fetch-depth: 0 or
#                           fetch-depth: inputs.fetch-depth.
#   the uses: lines         in every .yml beside the file, and in every action.yml of actions/ and .github/actions/ when the
#                           file is in .github/workflows, each uses: is plain: its key and its value on one line, with no
#                           quotes, no block or {...} form, and in lower case where it names actions/. Every other rule
#                           here reads a uses: in that form alone. A line of a run: that says uses: is read as one too.
#   the checkouts           in every .yml beside the file, each actions/checkout step sets persist-credentials: false.
#   out of the tree         in every .yml beside the file, a checkout of birdtable/ci is at .birdtable-ci, the
#                           next step moves it under RUNNER_TEMP, and nothing is read from .birdtable-ci/:
#                           no file of ci's is in the caller's tree when the caller's own steps run.
#
# In: $1 or WORKFLOW, the workflow file (.github/workflows/go-lib.yml when neither is given); PROFILE,
# go-lib, go-nightly, go-release-proof, go-release, go-flake-hunt, go-golden-update, go-tools or tag-push, the file's rules (its name's, when unset;
# go-lib's for any other name). Out: one line per broken rule, "rules: <file>:<line>: <what>", and exit 1 when any rule
# is broken.
set -uo pipefail

f=${1:-${WORKFLOW:-.github/workflows/go-lib.yml}}
[ -f "$f" ] || { echo "rules: $f: no such file"; exit 1; }
profile=${PROFILE:-$(basename "$f" .yml)}
case $profile in
go-lib | go-nightly | go-release-proof | go-release | go-flake-hunt | go-golden-update | go-tools | tag-push) ;;
*) profile=go-lib ;;
esac

awk -v f="$f" -v profile="$profile" '
function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
# A line that reads a secret besides modules-app-id and modules-app-key.
function nonapp(s) {
  while (match(s, /secrets\.[A-Za-z0-9_-]+/)) {
    if (substr(s, RSTART + 8, RLENGTH - 8) !~ /^modules-app-(id|key)$/) return 1
    s = substr(s, RSTART + RLENGTH)
  }
  return 0
}
function strip(s) { sub(/[ \t]+#.*$/, "", s); return s }
function nokey(n) { bad(n, "job parts: a cache save whose key is neither go-lib-times-v1- nor go-lib-test-times-v1-, the test times") }
# A test times save ends: its key is go-lib-times-v1- (timeskey times) or go-lib-test-times-v1- (tests), which no
# other save has, and its if: holds each condition, joined by && alone, with the output of its own kind.
function timesend(  t, need, i, miss, p, pair) {
  if (!timessave) return
  if (!timeskey) nokey(timessave)
  else if (timeskey != "none" && timeskeys[timeskey]++) bad(timessave, "job parts: a second cache save under the key of the test times")
  t = stepif; gsub(/[ \t]+/, " ", t)
  pair = "(github.event_name == \047schedule\047 || github.event_name == \047workflow_dispatch\047)"
  split("steps.check.outcome == \047success\047;inputs.target-repository == \047\047;inputs.target-ref == \047\047;github.ref == \047refs/heads/main\047;" pair ";steps.check.outputs." (timeskey == "tests" ? "tests" : "times") " == \047true\047", need, ";")
  for (i = 1; i in need; i++) if (!index(t, need[i])) miss = 1
  p = index(t, pair)
  if (p) t = substr(t, 1, p - 1) substr(t, p + length(pair))
  if (miss || t ~ /\|\|/ || t ~ /![^=]/) bad(timessave, "job parts: the test times are saved on another run than a passed check of main\047s own commit by schedule or dispatch, with a time of a passed runner written")
  timessave = 0; timeskey = ""
}
# A step of unit, os-leg or os-leg-macos ends, in go-nightly.yml: the job\047s state goes into its record after
# every step that can turn the job red, and the record is uploaded next. Only the two API call steps follow,
# neither of which can. held is 1 after the state step, 2 after the upload, and -1 once said.
function statestep(  t, kind, name, cond, st, up, report) {
  kind = job == "unit" ? "unit" : "os-leg"
  name = kind "-${{ matrix.runner }}-${{ matrix.domain }}-${{ matrix.part }}"
  cond = "        if: always() && (matrix.parts || job.status != \047success\047 || github.run_attempt != \0471\047)\n"
  st = "      - name: the job\047s state, in its record\n" cond "        env:\n          STATE: ${{ job.status }}\n          PART_KIND: " kind "\n          PART_RUNNER: ${{ matrix.runner }}\n          RECORD: ${{ runner.temp }}/go-lib-parts/" name ".json\n        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/job-state.sh\"\n"
  up = "      - name: keep this part\047s record\n" cond "        uses: actions/upload-artifact@\n        with:\n          name: go-lib-parts-${{ needs.changes.outputs.parts-id }}-" name "\n          path: ${{ runner.temp }}/go-lib-parts/\n          if-no-files-found: ignore\n          retention-days: 1\n          overwrite: true\n"
  t = steptext; sub(/actions\/upload-artifact@[^ \n]+/, "actions/upload-artifact@", t)
  report = index(t, "      - name: report API calls\n") == 1 && t ~ /\|\| true\n$/
  if (!held[job] && t == st) held[job] = 1
  else if (held[job] == 1 && t == up) held[job] = 2
  else if (held[job] == 1 || (held[job] == 2 && t != akwant && !report)) { bad(stepline, statemsg()); held[job] = -1 }
}
function statemsg() { return "job " job ": the job\047s state is not written into its record and uploaded as its last steps before the API calls\047 report, word for word, so the times of a runner with a red job could be taken" }
# The npm save of go-lib.yml ends: the npm cache, from the setup-node-npm step (id node) of its own job, only
# on a push of the default branch of the caller, in its own run, when setup-node-npm read no exact entry.
# The if: is those five conditions joined by && and nothing else.
function npmend(  t, need, i, j, miss) {
  if (!npmsave) return
  if (!nodeok) bad(npmsave, "job " job ": npm\047s cache is saved from steps.node, which is not the job\047s actions/setup-node-npm, from go-lib\047s own checkout")
  if (!npmkey || !npmpath) bad(npmsave, "job " job ": a cache save; the call reads the cache and never writes it, but for the npm cache of setup-node-npm (steps.node, its path and key)")
  t = stepif; gsub(/[ \t]+/, " ", t)
  split("steps.node.outcome == \047success\047;steps.node.outputs.hit != \047exact\047;inputs.target-repository == \047\047;github.event_name == \047push\047;github.ref == format(\047refs/heads/{0}\047, github.event.repository.default_branch)", need, ";")
  for (i = 1; i in need; i++) {
    j = index(t, need[i])
    if (!j) miss = 1
    else t = substr(t, 1, j - 1) substr(t, j + length(need[i]))
  }
  gsub(/&&/, "", t); gsub(/ /, "", t)
  if (miss || t != "") bad(npmsave, "job " job ": npm\047s cache is saved on another run than a push of the caller\047s default branch, in its own run, when setup-node-npm read no exact entry")
  npmsave = 0; npmkey = 0; npmpath = 0
}
function coemsg() { return "job " job ": continue-on-error; a red " job " publishes nothing" }
# A step ends: the test times save and the npm save are checked; in the release proof and the release, an actions/checkout
# step must have been of go-lib (.birdtable-ci); in the release, setup-go and setup-node must have been
# given no cache.
# The keys of a step, in order, each with one space after it. A line that is neither a key of the step nor under its
# env: or with: (a dash with more spaces after it, a script that goes on on the next line) is given as "?".
function stepkeys(s,  n, i, ln, k, last, out) {
  n = split(s, ln, "\n")
  for (i = 1; i < n; i++) {
    if (ln[i] ~ (i == 1 ? "^      - [a-z-]+:" : "^        [a-z-]+:")) {
      k = substr(ln[i], 9); sub(/:.*/, "", k); last = k; out = out k " "
    } else if (!(ln[i] ~ /^          / && (last == "env" || last == "with"))) out = out "? "
  }
  return out
}
function heldone(what, name, digest) {
  heldmode[what] = "one"
  heldenv[what] = "          NAME: " name "\n          DIGEST: ${{ " digest " }}\n"
}
function heldrows(what, mode, from, pass) {
  heldmode[what] = mode
  heldenv[what] = "          ROWS: ${{ needs.guard.outputs." from " }}\n          OUTPUTS: ${{ toJSON(needs." from ".outputs) }}\n" pass
}
# The value of the line "k: value" under the step\047s with:.
function withkey(k,  n, i, ln) {
  n = split(steptext, ln, "\n")
  for (i = 1; i < n; i++) if (index(ln[i], "          " k ": ") == 1) return substr(ln[i], length(k) + 13)
  return ""
}
function heldbad() {
  bad(dlline, "job " dljob ": the download of " dlname " is not followed at once by the step that holds it, on the same if:, with env: and run: alone: release-artifacts.sh " dlmode ", given what the job that made it gave and the folder it was downloaded to")
  dlline = 0
}
# The artifacts of the release: a download keeps its zip, in a folder of its own, and the step after it holds the zip to
# the digest its own job gave; an upload has an id whose artifact-digest is an output of the job.
function heldstep(ak, nt,  keys, low, i, pre, rest, id) {
  keys = stepkeys(steptext); sub(/^name /, "", keys); low = tolower(steptext)
  if (dlline) {
    i = index(steptext, "        env:\n"); rest = substr(steptext, i)
    pre = "        env:\n" heldenv[dlkey] "          FROM: " dlpath "\n          TO: "
    if (!i || nt != dlif || keys != (dlif == "" ? "env run " : "if env run ") || index(rest, pre) != 1) heldbad()
    else {
      rest = substr(rest, length(pre) + 1); sub(/^[^\n]+\n/, "", rest)
      if (rest != "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-artifacts.sh\" " dlmode "\n") heldbad()
    }
    dlline = 0
  }
  if (index(low, "actions/download-artifact")) {
    dlname = withkey("name"); if (dlname == "") dlname = withkey("pattern")
    dlpath = withkey("path"); dlif = nt; dljob = job
    dlkey = ((job ":" dlname) in heldenv) ? job ":" dlname : dlname
    if (!(dlkey in heldenv)) bad(stepline, "job " job ": downloads \047" dlname "\047, an artifact whose digest no job gives")
    else { dlline = stepline; dlmode = heldmode[dlkey] }
    if (withkey("skip-decompress") != "true" || dlpath !~ /^\$\{\{ runner\.temp \}\}\/artifacts\/[a-z-]+$/) bad(stepline, "job " job ": the download of " dlname " does not keep its zip: skip-decompress: true, and a path: of its own under ${{ runner.temp }}/artifacts/")
  }
  if (index(low, "actions/upload-artifact") && ak != akwant) {
    id = ""
    if (match(steptext, /(^      - |\n        )id: [a-z-]+\n/)) { id = substr(steptext, RSTART, RLENGTH - 1); sub(/^.*id: /, "", id) }
    if (id == "" || !index(uploadids[job], " " id " ")) bad(stepline, "job " job ": uploads an artifact whose digest is no output of the job")
  }
}
# The start job, but for its first four steps, which are those of the engine job.
function startwant() {
  return "    name: start ${{ matrix.target }}\n    needs: [guard, engine]\n" \
    "    if: ${{ !cancelled() && inputs.dry-run && needs.engine.result == \047success\047 && fromJSON(needs.guard.outputs.run).start }}\n" \
    "    strategy:\n      fail-fast: false\n      matrix:\n        include: ${{ fromJSON(needs.guard.outputs.start) }}\n" \
    "    runs-on: windows-latest\n    timeout-minutes: 10\n    steps:\n" \
    "      - name: this row\047s engine, from build\047s pass\n        uses: actions/download-artifact@\n        with:\n" \
    "          name: engine-build-${{ matrix.target }}\n          path: ${{ runner.temp }}/artifacts/engine\n          skip-decompress: true\n" \
    "      - name: the engine, held to the digest its engine job gave\n        env:\n" heldenv["start:engine-build-${{ matrix.target }}"] \
    "          FROM: ${{ runner.temp }}/artifacts/engine\n          TO: ${{ runner.temp }}/engine\n" \
    "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-artifacts.sh\" start\n" \
    "      - name: the Windows program starts\n        env:\n          TARGET: ${{ matrix.target }}\n          ENGINE: ${{ runner.temp }}/engine\n" \
    "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-start-windows.sh\"\n" \
    "      - name: report API calls\n        if: always()\n        env:\n          JOB: start\n        run: |\n" \
    "          [ -f \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" ] && bash \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" report || true\n" \
    akwant
}
# The sign job, but for its first four steps, which are those of the engine job.
function signwant() {
  return "    needs: [guard, verdict, check]\n    if: " signif "\n" \
    "    runs-on: ubuntu-latest\n    timeout-minutes: 10\n" \
    "    permissions:\n      contents: read\n      id-token: write\n      attestations: write\n" \
    "    outputs:\n" uploadouts["sign"] "    steps:\n" \
    "      - uses: actions/download-artifact@\n        with:\n          name: ${{ needs.check.outputs.artifact }}\n" \
    "          path: ${{ runner.temp }}/artifacts/release\n          skip-decompress: true\n" \
    "      - name: check\047s release, held to the digest check gave\n        env:\n" heldenv["${{ needs.check.outputs.artifact }}"] \
    "          FROM: ${{ runner.temp }}/artifacts/release\n          TO: ${{ runner.temp }}/release\n" \
    "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-artifacts.sh\" one\n" \
    "      - name: sign the assets and the checksums file\n        id: attest\n        uses: actions/attest@\n        with:\n" \
    "          subject-path: ${{ runner.temp }}/release/assets\n" \
    "      - id: upload\n        uses: actions/upload-artifact@\n        with:\n          name: release-attestation\n" \
    "          path: ${{ steps.attest.outputs.bundle-path }}\n          if-no-files-found: error\n          retention-days: 7\n" \
    "      - name: report API calls\n        if: always()\n        env:\n          JOB: sign\n        run: |\n" \
    "          [ -f \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" ] && bash \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" report || true\n" \
    akwant
}
# The publish job: the four steps that run release-publish.sh, each counted when it is, but for its name:, as it must be.
function pubstep(  t, n, i, want) {
  if (!index(steptext, "release-publish.sh")) return
  t = steptext; sub(/^      - name: [^\n]*\n/, "", t)
  split("hold create read public", want, " ")
  for (i = 1; i <= 4; i++) if (t == (want[i] == "public" ? "        id: public\n" : "") \
    "        env:\n          STAGE: ${{ runner.temp }}/release\n          BUNDLE: ${{ runner.temp }}/attestation/attestation.json\n" \
    (want[i] == "hold" ? "          SIGNER: birdtable/ci/.github/workflows/go-release.yml\n          SIGNER_SHA: ${{ job.workflow_sha }}\n" : "") \
    "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-publish.sh\" " want[i] "\n") n = i
  puborder = puborder (n ? n : 9)
}
# The check job: each of its five steps that keep a wrong release back is counted when it is written as it must be.
function checkstep(ak,  keys, digestif, n) {
  keys = stepkeys(steptext); sub(/^name /, "", keys)
  digestif = index(steptext, "if: fromJSON(needs.guard.outputs.run).digest\n")
  if (index(steptext, "go-lib/release-check.sh")) n = keys == "id env run " && index(steptext, "          ROWS: ${{ needs.guard.outputs.engine }}\n") && index(steptext, "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-check.sh\"\n") ? 1 : 9
  else if (index(steptext, "install-digest-*")) n = keys == "if uses with " && digestif && index(steptext, "        uses: actions/download-artifact@") && index(steptext, "          pattern: install-digest-*\n") ? 2 : 9
  else if (index(steptext, "release-artifacts.sh\" install-digest\n")) n = keys == "if env run " && digestif ? 3 : 9
  else if (index(steptext, "go-lib/release-digest.sh")) n = keys == "if env run " && digestif && index(steptext, "        run: bash \"$RUNNER_TEMP/birdtable-ci/go-lib/release-digest.sh\" compare\n") ? 4 : 9
  else if (index(steptext, "actions/upload-artifact@") && ak != akwant) n = keys == "id uses with " && index(steptext, "      - id: upload\n") == 1 && index(steptext, "          name: release-${{ inputs.tag || \047dry-run\047 }}\n") && index(steptext, "          if-no-files-found: error\n") ? 5 : 9
  else if (checkorder != "" && (index(steptext, "actions/download-artifact@") || index(steptext, "go-lib/release-artifacts.sh"))) n = 9
  if (n) checkorder = checkorder n
}
function endstep(  nt, ak, st) {
  timesend()
  if (profile == "go-nightly" && (job == "unit" || job == "os-leg" || job == "os-leg-macos")) statestep()
  # The step that keeps the API call count, known by its name or its artifact, is that step word for word (the
  # commit of upload-artifact aside). In go-release.yml it alone has continue-on-error: any other step that
  # has it is red, one that takes its name or its artifact too.
  ak = steptext; sub(/actions\/upload-artifact@[^ \n]+/, "actions/upload-artifact@", ak)
  if ((index(steptext, "name: keep the API call count") || index(steptext, "name: api-calls-")) && ak != akwant) bad(stepline, "job " job ": the step that keeps the API call count is not if: always(), continue-on-error: true and the upload of api-calls-${{ job.check_run_id }}, word for word; without continue-on-error a count that cannot be uploaded turns the job red")
  if (coe && ak != akwant) bad(coe, coemsg())
  if (profile == "go-release" && job == "check") checkstep(ak)
  if (profile == "go-release" && job == "publish") pubstep()
  if (profile == "go-release" && steps && (job == "start" || job == "sign" || job == "engine" && steps <= 4)) {
    st = steptext; sub(/uses: actions\/[a-z-]+@[^ \n]+/, "&\001", st); sub(/@[^ \n@]+\001/, "@", st)
    if (steps <= 4) firstfour[job] = firstfour[job] st
    else laststeps[job] = laststeps[job] st
  }
  st = stepif; gsub(/[ \t]+/, " ", st); sub(/^ /, "", st); sub(/ $/, "", st)
  if (profile == "go-release") heldstep(ak, st)
  if (steptext ~ /(\n        |      - )uses:[^\n]*\/actions\/test-counts[ \t]*\n/ && !index(steptext, "\n          names: ${{ inputs.target-repository == \047\047 }}\n")) bad(stepline, "job " job ": its test-counts step does not have names: ${{ inputs.target-repository == \047\047 }}, which lists the tests by name but where another repository is tested")
  coe = 0; steptext = ""
  # The step that ends, if its id is node: it must use setup-node-npm, from go-lib at its own commit.
  if (nodeid) nodeok = stepuses ~ /^        uses: \.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/setup-node-npm([ \t]|$)/
  # In go-lib, go-nightly and go-release-proof, a step that runs prepare follows that Node step at once,
  # given the inputs node-version and node-version-file, whose if: is the prepare step\047s own && nodeif.
  nt = stepif; gsub(/[ \t]+/, " ", nt); sub(/^ /, "", nt); sub(/ $/, "", nt)
  if (prepstep && nodejobs && !(prevnode && nt != "" && prevnodeif == nt " && " nodeif)) bad(prepstep, "job " job ": prepare runs with no setup-node-npm step just before it: id node, given node-version and node-version-file, if: prepare\047s own if && " nodeif)
  # A step that runs prepare after the setup-go-lib of its job, if: prepif alone (in cache-write, && tools-bin too).
  if (prepstep && gosetup[job] && prepstep > gosetup[job] && (nt == prepif || job ~ /^cache-write(-macos)?$/ && nt == prepif " && inputs.tools-bin != \047\047")) prepared[job] = 1
  prevnode = nodeid && nodeok && nodev && nodef; prevnodeif = nt
  # The step that runs userns.sh: no if:, so it runs whenever the tests after it run, LABEL its job\047s own runs-on,
  # and RUNNER_OS and RUNNER_ENVIRONMENT from the runner context in its env, so nothing a step before it writes
  # to GITHUB_ENV decides whether it acts.
  if (usstep && nt == "" && uslabel != "" && uslabel == runson[job] && usos && usenv) { if (!userns[job]) userns[job] = usstep }
  else if (usstep) bad(usstep, "job " job ": the user namespace step has an if:, a LABEL other than the job\047s runs-on (" runson[job] "), or no env RUNNER_OS: \044{{ runner.os }} and RUNNER_ENVIRONMENT: \044{{ runner.environment }}")
  usstep = 0; uslabel = ""; usos = 0; usenv = 0
  # The step that runs extra-check.sh: its own limit is the entry\047s, and the deadline it hands on is counted from it.
  if (xcstep && !(steptmo == "${{ matrix.minutes }}" && xcmin)) bad(xcstep, "job " job ": the step that runs extra-check.sh does not take matrix.minutes, the entry\047s timeout, as its timeout-minutes and its env MINUTES")
  xcstep = 0; steptmo = ""; xcmin = 0
  nodeid = 0; stepuses = ""; nodev = 0; nodef = 0; prepstep = 0
  npmend()
  if (gd && costep && !copath && !coref) bad(costep, "job " job ": checks the caller out at another commit than steps.head.outputs.sha")
  if (gd && chstep && !index(stepif, "!cancelled()")) bad(chstep, "job " job ": the changed-goldens step does not run if: !cancelled(), so a failed test would leave no diff")
  if (gd && upstep && !(upfiles && index(stepif, "!cancelled()"))) bad(upstep, "job " job ": the upload does not run if: !cancelled() with if-no-files-found: error")
  if (rel && costep && !copath) bad(costep, "job " job ": checks out a commit other than through validate-sha")
  if ((profile == "go-lib" || profile == "go-nightly" || profile == "go-flake-hunt") && costep && cocaller && !codepth) bad(costep, "job " job ": checks the caller out without fetch-depth: 0 or the fetch-depth setting")
  if ((profile == "go-release" || gd) && gostep && !gonocache) bad(gostep, "job " job ": setup-go is not given cache: false")
  if (profile == "go-release" && nodestep && !nodenocache) bad(nodestep, "job " job ": setup-node is not given package-manager-cache: false")
  if (tp && tpuses && tpgh) bad(tpgh, "job " job ": a step that uses an action is given the token")
  # The engine job: the step that builds in engine-image, and the upload of the pass\047s record.
  if (engrun && engid && nt == "matrix.container != \047\047") engcontainer = engrun
  if (engup && engupname && engupfiles && nt == "") engrecord = engup
  if (engstart && engtarget && engpath && engrecord && engupload && nt == "startsWith(matrix.target, \047darwin_\047) && runner.os == \047macOS\047") engstarts = engstart
  if (engup && engupengine) engupload = engup
  if (engstart && engother) bad(engother, "job engine: the step that runs release-start.sh holds more than its name:, if:, env: (TARGET and ENGINE_PATH) and run:")
  engother = 0
  engstart = 0; engtarget = 0; engpath = 0; engupengine = 0
  engrun = 0; engid = 0; engup = 0; engupname = 0; engupfiles = 0
  tpuses = 0; tpgh = 0
  chstep = 0; upstep = 0; upfiles = 0; coref = 0; costep = 0; copath = 0; cocaller = 0; codepth = 0; gostep = 0; gonocache = 0; nodestep = 0; nodenocache = 0
}
BEGIN {
  akwant = "      - name: keep the API call count\n        if: always()\n        continue-on-error: true\n        uses: actions/upload-artifact@\n        with:\n          name: api-calls-${{ job.check_run_id }}\n          path: ${{ runner.temp }}/api-calls-out/count\n          if-no-files-found: ignore\n          retention-days: 1\n"
  gd = profile == "go-golden-update"
  gt = profile == "go-tools"
  nodejobs = profile == "go-lib" || profile == "go-nightly" || profile == "go-release-proof"
  nodeif = "(inputs.node-version != \047\047 || inputs.node-version-file != \047\047)"
  prepif = "inputs.prepare != \047\047"
  usjobs = profile == "go-lib" || profile == "go-nightly" || profile == "go-flake-hunt" || profile == "go-release-proof" || profile == "go-golden-update"
  # The three workflows that take private-modules: job modules in each alone holds the app token.
  app = profile == "go-release" || profile == "go-lib" || profile == "go-release-proof"
  rel = profile == "go-release-proof" || profile == "go-release"
  planner = profile == "go-release-proof" ? "proof" : profile == "go-flake-hunt" ? "plan" : "changes"
  # go-lib.yml and go-flake-hunt.yml read contents alone; the others read the runs of the caller too.
  tp = profile == "tag-push"
  tpif = "needs.make.result == \047success\047 && needs.push.result == \047success\047 && needs.make.outputs.records-count != \0470\047"
  tpneeds["make"] = ""; tpneeds["push"] = "[make]"; tpneeds["records-pr"] = "[make, push]"; tpneeds["verify"] = "[make, push]"
  tpverif = "needs.make.result == \047success\047 && needs.push.result == \047success\047 && inputs.verify-tasks != \047\047"
  readonly = profile == "go-lib" || profile == "go-flake-hunt" || gd || gt || tp
  proofjob = profile == "go-release" ? "verdict" : "proof"
  split("guard|verdict|modules|engine|start|build|rebuild|install|os|check|sign|publish", relorder, "|")
  relneeds["guard"] = ""
  relneeds["verdict"] = "guard"
  relneeds["modules"] = "[guard, verdict]"
  relneeds["engine"] = "[guard, verdict, modules]"
  relneeds["start"] = "[guard, engine]"
  relneeds["build"] = "[guard, verdict, engine, modules]"
  relneeds["rebuild"] = "[guard, verdict, engine, modules]"
  relneeds["install"] = "[guard, build, modules]"
  relneeds["os"] = "[guard, verdict, modules]"
  relneeds["check"] = "[guard, engine, build, rebuild, install, os]"
  relneeds["sign"] = "[guard, verdict, check]"
  relneeds["publish"] = "[guard, verdict, check, sign]"
  # The lines that pass the input attest to a script, counted for each job that must.
  attestwant["guard"] = 2; attestwant["check"] = 1
  # The artifacts a job of the release downloads, by name or pattern: the mode of release-artifacts.sh that holds each,
  # and the env: lines that say what its own job gave.
  heldone("release-modules", "release-modules", "needs.modules.outputs.digest")
  heldone("release-build", "release-build", "needs.build.outputs.digest")
  heldone("release-rebuild", "release-rebuild", "needs.rebuild.outputs.digest")
  heldone("release-notes", "release-notes", "needs.guard.outputs.notes-digest")
  heldone("${{ needs.check.outputs.artifact }}", "${{ needs.check.outputs.artifact }}", "needs.check.outputs.digest")
  heldone("release-attestation", "release-attestation", "needs.sign.outputs.digest")
  # The engines: build takes those of its own pass alone; rebuild and check take every one, each on a pass of its own. Each
  # line is keyed to its job, so no job takes the engines as another does.
  heldrows("build:engine-build-*", "engine", "engine", "          PASS: build\n")
  heldrows("rebuild:engine-*", "engine", "engine", "          PASS: rebuild\n")
  heldrows("check:engine-*", "engine", "engine", "          PASS: both\n")
  heldrows("start:engine-build-${{ matrix.target }}", "start", "engine", "          TARGET: ${{ matrix.target }}\n")
  heldrows("runner-image-*", "runner-image", "engine", "")
  heldrows("install-digest-*", "install-digest", "install", "")
  # The ids of the uploads whose digests are outputs of their job, and those outputs, word for word.
  uploadids["guard"] = " notes-upload "; uploadouts["guard"] = "      notes-digest: ${{ steps.notes-upload.outputs.artifact-digest }}\n"
  split("modules modules-upload build build-upload rebuild rebuild-upload check upload sign upload", idof, " ")
  for (i = 1; i in idof; i += 2) { uploadids[idof[i]] = " " idof[i + 1] " "; uploadouts[idof[i]] = "      digest: ${{ steps." idof[i + 1] ".outputs.artifact-digest }}\n" }
  uploadids["engine"] = " engine-upload image-upload "; uploadids["install"] = " digest-upload "
  for (i = 1; i <= 16; i++) uploadouts["engine"] = uploadouts["engine"] "      slot-" i ": ${{ matrix.slot == " i " && format(\047{0} {1}\047, steps.engine-upload.outputs.artifact-digest, steps.image-upload.outputs.artifact-digest) || \047\047 }}\n"
  for (i = 1; i <= 8; i++) uploadouts["install"] = uploadouts["install"] "      slot-" i ": ${{ matrix.slot == " i " && steps.digest-upload.outputs.artifact-digest || \047\047 }}\n"
  checkif = "!cancelled() && needs.build.result == \047success\047 && needs.rebuild.result == \047success\047 && (inputs.dry-run || ((needs.install.result == \047success\047 || (needs.install.result == \047skipped\047 && !fromJSON(needs.guard.outputs.run).install)) && (needs.os.result == \047success\047 || (needs.os.result == \047skipped\047 && !fromJSON(needs.guard.outputs.run).os))))"
  signif = "${{ !cancelled() && needs.guard.outputs.sign == \047true\047 && needs.guard.result == \047success\047 && needs.verdict.result == \047success\047 && needs.check.result == \047success\047 }}"
  pubif = "${{ !cancelled() && needs.guard.outputs.publish == \047true\047 && needs.guard.result == \047success\047 && needs.verdict.result == \047success\047 && needs.check.result == \047success\047 && (needs.sign.result == \047success\047 || (needs.sign.result == \047skipped\047 && needs.guard.outputs.sign != \047true\047)) }}"
  buildif = "!cancelled() && needs.guard.result == \047success\047 && (needs.verdict.result == \047success\047 || (needs.verdict.result == \047skipped\047 && inputs.dry-run)) && (needs.engine.result == \047success\047 || (needs.engine.result == \047skipped\047 && !fromJSON(needs.guard.outputs.run).engine)) && (needs.modules.result == \047success\047 || (needs.modules.result == \047skipped\047 && !fromJSON(needs.guard.outputs.run).modules))"
  cachewant = profile == "go-release-proof" ? "off" : gt ? "read" : "${{ inputs.cache }}"
}
{ line = $0 }
# A line all # that is indented past a folded if: is part of it, never a comment (see ifcont).
line ~ /^[ \t]*#/ && ifcont && line ~ /^     / { bad(NR, "job " job ": its folded if: holds a #, which YAML keeps as text in it") }
line ~ /^[ \t]*#/ { if (NR <= 5 && index(line, "docs/" profile ".md")) header = 1; next }
{ code = strip(line); low = tolower(code) }
indef && code ~ /^[^ \t]/ { indef = 0 }
profile == "go-release" && (code ~ /^    defaults:/ || indef && code !~ /^(  run:|    shell: bash)?[ \t]*$/) { bad(NR, "defaults: is more than the file\047s own run: shell: bash; another shell or folder there is that of every run: step, the ones that refuse a release among them") }
code ~ /^defaults:/ { indef = 1; defrun = 0 }
indef && code ~ /^  run:[ \t]*$/ { defrun = 1 }
indef && defrun && code ~ /^    shell: bash[ \t]*$/ { defshell = 1 }
# go-tools.yml alone sets one, on its job: the text after this program holds it there.
!gt && code ~ /(^|[ \t])concurrency:/ { bad(NR, "concurrency: is set; a called workflow sets none") }
# The workflows that take private-modules declare secrets, two by name for its app, and job modules
# alone reads them, as it alone reads the token they mint. The others declare none.
secblock && code !~ /^[ \t]*$/ && code !~ /^      / { secblock = 0 }
secblock && code ~ /^      [a-z-]+:/ {
  if (code !~ /^      modules-app-(id|key):[ \t]*$/) bad(NR, "a secret declared besides modules-app-id and modules-app-key")
}
app && !injobs && code ~ /^    secrets:[ \t]*$/ { secblock = 1; next }
low ~ /secrets\./ || low ~ /^[ \t]+secrets:/ {
  if (!app) bad(NR, "a secret is read; go-lib asks for none")
  else if (job != "modules" || low ~ /^[ \t]+secrets:/ || nonapp(low))
    bad(NR, "a secret is read outside job modules, or one besides modules-app-id and modules-app-key")
}
# A secret read by index or whole (secrets[\047name\047], toJSON(secrets)) names none the rule above can
# judge: red in every profile. Only an expression is read, ${{ }} or an if:, so a job named secrets is no read.
# Names are read without regard to case, as the expression parser reads them, and a } earlier in the
# expression, one inside a string literal, ends nothing: a false red is the safe side.
low ~ /\$\{\{(.*[^a-z0-9_.-])?secrets[ \t]*[^ \t.a-z0-9_-]/ || low ~ /^[ \t]*(- )?if:.*(^|[^a-z0-9_.-])secrets[ \t]*[^ \t.a-z0-9_-]/ {
  bad(NR, "secrets read by index or whole; name each one as secrets.<name>")
}
code ~ /steps\.[A-Za-z0-9_-]+\.outputs\.token/ && !(app && job == "modules") { bad(NR, "an app token is read outside job modules") }
# The app token: minted in job modules alone, contents: read on the repositories of private-modules.
code ~ /create-github-app-token@/ { if (!app || job != "modules") bad(NR, "an app token is minted outside job modules"); else mints++ }
app && job == "modules" && code ~ /^[ \t]+permission-[a-z-]+:/ {
  if (code ~ /^[ \t]+permission-contents:[ \t]*read[ \t]*$/) scoperead = 1
  else bad(NR, "the app token asks for more than contents: read")
}
app && job == "modules" && code ~ /^[ \t]+repositories:/ && index(code, "${{ join(fromJSON(inputs.private-modules), \047,\047) }}") { scoperepos = 1 }
app && job == "modules" && code ~ /^[ \t]+owner:[ \t]*\$\{\{ github\.repository_owner \}\}[ \t]*$/ { scopeowner = 1 }
# private-modules needs a private repository: guard and modules each read its visibility.
app && (job == "guard" || job == "modules") && code ~ /^          VISIBILITY:[ \t]*\$\{\{ github\.event\.repository\.visibility \}\}[ \t]*$/ { vis[job] = 1 }
injobperms && code !~ /^[ \t]*$/ && code !~ /^      / { injobperms = 0 }
{ pubgrant = (profile == "go-release" && injobperms && (job == "publish" && code ~ /^      contents:[ \t]*write[ \t]*$/ || job == "sign" && code ~ /^      (id-token|attestations):[ \t]*write[ \t]*$/)) || (tp && injobperms && ((job == "push" || job == "records-pr") && code ~ /^      contents:[ \t]*write[ \t]*$/ || job == "records-pr" && code ~ /^      pull-requests:[ \t]*write[ \t]*$/)) }
code ~ /:[ \t]*write(-all)?[ \t]*$/ && !pubgrant {
  bad(NR, profile == "go-release" ? "a write permission besides publish\047s contents: write and sign\047s id-token: write and attestations: write; publish alone writes, and sign alone signs" : "a write permission; the token reads and never writes")
}
profile == "go-release" && code ~ /(^|[^a-z-])gh[ \t]+release/ { bad(NR, "gh release is run in the workflow; publish runs it through release-publish.sh alone") }
code ~ /^permissions:/ { perms++; permline = NR; inperms = 1; next }
inperms && code ~ /^  [a-z-]+:/ {
  if (code ~ /^  contents:[ \t]*read[ \t]*$/) permok = 1
  else if (!readonly && code ~ /^  actions:[ \t]*read[ \t]*$/) actionsok = 1
  else bad(NR, readonly ? "permissions holds more than contents: read" : "permissions holds more than contents: read and actions: read")
  next
}
inperms && code ~ /^[^ ]/ { inperms = 0 }
code ~ /^    permissions:/ {
  if (tp && (job == "push" || job == "records-pr")) {
    injobperms = 1
    if (code !~ /^    permissions:[ \t]*$/) bad(NR, "job " job ": permissions is not a block of its own")
  } else if (tp) bad(NR, "job " job ": sets its own permissions; push and records-pr alone do")
  else
  if (profile == "go-release" && (job == "publish" || job == "sign")) {
    injobperms = 1
    if (code !~ /^    permissions:[ \t]*$/) bad(NR, "job " job ": permissions is not a block of its own")
  } else bad(NR, profile == "go-release" ? "a job sets its own permissions; publish and sign alone do" : "a job sets its own permissions")
}
tp && injobperms && code ~ /^      [a-z-]+:/ {
  if (code ~ /^      contents:[ \t]*write[ \t]*$/) tpwrite[job] = 1
  else if (job == "records-pr" && code ~ /^      pull-requests:[ \t]*write[ \t]*$/) tppr = 1
  else bad(NR, "job " job ": permissions holds more than " (job == "push" ? "contents: write" : "contents: write and pull-requests: write"))
  next
}
injobperms && job == "sign" && code ~ /^      [a-z-]+:/ {
  if (code !~ /^      (contents:[ \t]*read|(id-token|attestations):[ \t]*write)[ \t]*$/) bad(NR, "job sign: permissions holds more than contents: read, id-token: write and attestations: write")
}
injobperms && job == "publish" && code ~ /^      [a-z-]+:/ {
  if (code ~ /^      contents:[ \t]*write[ \t]*$/) pubwrite = 1
  else bad(NR, "job publish: permissions holds more than contents: write")
}
code ~ /^jobs:/ { injobs = 1; next }
injobs && code ~ /^  [a-z][a-z0-9-]*:[ \t]*$/ {
  endstep()
  job = code; sub(/^  /, "", job); sub(/:.*/, "", job)
  jobs[++njobs] = job; jobline[job] = NR; steps = 0; nodeok = 0; prevnode = 0; inrun = 0; ifcont = 0; ifblank = 0; next
}
injobs && job != "" {
  # A run: script, in the release: it reads no ${{ }}.
  if (inrun) {
    match(line, /^ */)
    if (code ~ /^[ \t]*$/ || RLENGTH > runind) {
      if (index(line, "${{")) bad(NR, "job " job ": a run: script reads ${{ }}; an input reaches it through env:")
      if (index(line, "$BUILD_COMMAND\"")) builds[job] = NR
    } else inrun = 0
  }
  if ((profile == "go-release" || tp || gd) && !inrun && code ~ /^(        |      - )run:/) {
    if (index(code, "${{")) bad(NR, "job " job ": a run: script reads ${{ }}; an input reaches it through env:")
    if (index(code, "$BUILD_COMMAND\"")) builds[job] = NR
    if (code ~ /run:[ \t]*[|>][-+]?[ \t]*$/) { inrun = 1; match(line, /^ */); runind = RLENGTH }
  }
  if (index(code, "GORELEASER_CURRENT_TAG: ${{ inputs.tag }}")) tagged[job] = 1
  if (code == "          ATTEST: ${{ inputs.attest && \047true\047 || \047false\047 }}") attests[job]++
  # The signing action, whatever the case it is written in, at a full commit and in sign alone.
  if (profile == "go-release" && match(low, /actions\/attest[^@ \t]*(@[^ \t]*)?/)) {
    v = substr(low, RSTART, RLENGTH)
    if (job != "sign") bad(NR, "job " job ": uses actions/attest; sign alone does")
    if (v !~ /^actions\/attest@[0-9a-f]+$/ || length(v) != 55) bad(NR, "job " job ": actions/attest is not at a full commit, 40 characters from [0-9a-f]")
  }
  if (profile == "go-release" && index(code, "go-lib/release-publish.sh")) {
    if (job == "publish") publishes = 1
    else bad(NR, "job " job ": runs release-publish.sh; publish alone does")
  }
  if (code ~ /uses:[ \t]*actions\/setup-go@/) gostep = NR
  if (gostep && code ~ /^[ \t]+cache:[ \t]*false[ \t]*$/) gonocache = 1
  if (code ~ /uses:[ \t]*actions\/setup-node@/) nodestep = NR
  if (nodestep && code ~ /^[ \t]+package-manager-cache:[ \t]*false[ \t]*$/) nodenocache = 1
  if (code ~ /^      - /) { endstep(); steps++; stepline = NR }
  if (steps && code !~ /^[ \t]*$/) steptext = steptext code "\n"
  if (!steps && profile == "go-release") jobhead[job] = jobhead[job] code "\n"
  if (tp) {
    if (code ~ /uses:/) tpuses = NR
    if (index(code, "github.token")) {
      if (code !~ /^          GH_TOKEN:[ \t]*\$\{\{ github\.token \}\}[ \t]*$/ || (job != "push" && job != "records-pr")) bad(NR, "job " job ": github.token is read other than as GH_TOKEN in push or records-pr")
      else tpgh = NR
    }
    if (index(code, "tag-push-event.sh")) tpevent[job] = 1
    if (code ~ /^          EVENT_NAME:[ \t]*\$\{\{ github\.event_name \}\}[ \t]*$/) tpname[job] = 1
    n = split("tasks:make push:push records:records-pr verify:verify", tpx, " ")
    for (k = 1; k <= n; k++) { split(tpx[k], tpy, ":"); if (index(code, "tag-push-" tpy[1] ".sh")) { if (job == tpy[2] || (tpy[1] == "tasks" && job == "verify")) tpran[tpy[1] ":" job] = 1; else bad(NR, "job " job ": runs tag-push-" tpy[1] ".sh; " tpy[2] " alone does") } }
  }
  # A folded or literal if: (>-, |) is read whole: each line after if: that is indented past it,
  # joined to the one before with one space, as >- folds them. A blank line among them is kept as
  # <blank>, so the text never equals a rule; blank lines after the last are no part of it. These
  # lines are read raw: in a block YAML keeps a # as text, so GitHub would read the if: as a string
  # that is never empty, and no # is let in one.
  if (ifcont) {
    match(line, /^ */)
    if (line ~ /^[ \t]*$/) ifblank++
    else if (RLENGTH > 4) {
      if (index(line, "#")) bad(NR, "job " job ": its folded if: holds a #, which YAML keeps as text in it")
      v = line; sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
      for (; ifblank > 0; ifblank--) ifs[job] = ifs[job] " <blank>"
      ifs[job] = ifs[job] == "" ? v : ifs[job] " " v
    } else { ifcont = 0; ifblank = 0 }
  }
  if (code ~ /^    if:/) { v = code; sub(/^    if:[ \t]*/, "", v); ifs[job] = v; ifline[job] = NR; if (v ~ /^[>|][-+]?$/) { ifs[job] = ""; ifcont = 1; ifblank = 0 } }
  if (code ~ /^    needs:/) { v = code; sub(/^    needs:[ \t]*/, "", v); needs[job] = v }
  if (code ~ /^    timeout-minutes:/) { v = code; sub(/^    timeout-minutes:[ \t]*/, "", v); tmo[job] = v }
  if (index(code, "go-lib/extra-check.sh")) { xcstep = NR; checks[job] = 1 }
  if (code ~ /^        timeout-minutes:/) { steptmo = code; sub(/^        timeout-minutes:[ \t]*/, "", steptmo); sub(/[ \t]+$/, "", steptmo) }
  if (code ~ /^          MINUTES: \$\{\{ matrix\.minutes \}\}[ \t]*$/) xcmin = 1
  if (steps == 1 && code ~ /echo "birdtable\/ci at \$WORKFLOW_SHA"/) first[job] = 1
  if (steps == 1 && index(code, "if [ \"$WORKFLOW_REPOSITORY\" != birdtable/ci ] || ! [[ \"$WORKFLOW_SHA\" =~ ^[0-9a-f]{40}$ ]]; then")) refuses[job] = 1
  if (steps == 1 && refuses[job] && code ~ /^[ \t]+exit 1$/) exits[job] = 1
  if (code ~ /go-lib\/test\.sh/) {
    tests[job] = 1
    if (rel) bad(NR, "job " job ": runs test.sh; the release proof runs no test")
  }
  if (code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/test-counts[ \t]*$/) counts[job] = 1
  if (index(code, "          package-line: ${{ inputs.package-line }}") == 1) lined[job] = 1
  if (index(code, "          runner: ${{ matrix.runner }}") == 1) labelled[job] = 1
  # The two saves past cache-write: the parts job of go-nightly keeps the test times of main, a package and a test, for
  # the time basis of split, each under its own key, which setup-go-lib never reads.
  # The if: of a step, its own line and the lines under it, for that save.
  if (code ~ /^      - /) { stepif = ""; inif = 0 }
  else if (inif && code ~ /^        [A-Za-z_-]+:/) inif = 0
  if (code ~ /^(      - |        )if:/) { inif = 1; stepif = code; sub(/^[ -]*if:[ \t]*/, "", stepif) }
  else if (inif) stepif = stepif " " code
  if (timessave && code ~ /^          key:/) {
    if (code ~ /^          key:[ \t]*go-lib-times-v1-/) timeskey = "times"
    else if (code ~ /^          key:[ \t]*go-lib-test-times-v1-/) timeskey = "tests"
    else { timeskey = "none"; nokey(NR) }
  }
  if (code ~ /^        id:[ \t]*node[ \t]*$/) nodeid = NR
  if (code ~ /^          node-version: \$\{\{ inputs\.node-version \}\}[ \t]*$/) nodev = 1
  if (code ~ /^          node-version-file: \$\{\{ inputs\.node-version-file \}\}[ \t]*$/) nodef = 1
  if (nodejobs && index(code, "\"$PREPARE\"")) prepstep = NR
  if (code ~ /^    runs-on:/) { v = code; sub(/^    runs-on:[ \t]*/, "", v); sub(/[ \t]+$/, "", v); runson[job] = v }
  if (usjobs && code ~ /^        run: bash "\$RUNNER_TEMP\/birdtable-ci\/go-lib\/userns\.sh"[ \t]*$/) usstep = NR
  if (usjobs && code ~ /^          LABEL:/) { uslabel = code; sub(/^          LABEL:[ \t]*/, "", uslabel); sub(/[ \t]+$/, "", uslabel) }
  if (usjobs && code ~ /^          RUNNER_OS: \$\{\{ runner\.os \}\}[ \t]*$/) usos = 1
  if (usjobs && code ~ /^          RUNNER_ENVIRONMENT: \$\{\{ runner\.environment \}\}[ \t]*$/) usenv = 1
  if (usjobs && code ~ /go-lib\/(test|extra-check|fuzz|golden-test)\.sh/ && !gotests[job]) gotests[job] = NR
  if (code ~ /^        uses:/) stepuses = code
  if (npmsave && code ~ /^          key:/) npmkey = code ~ /^          key: \$\{\{ steps\.node\.outputs\.key \}\}[ \t]*$/
  if (npmsave && code ~ /^          path:/) npmpath = code ~ /^          path: \$\{\{ steps\.node\.outputs\.path \}\}[ \t]*$/
  if (profile == "go-nightly" && job == "parts" && code ~ /uses:[ \t]*actions\/cache\/save@/) timessave = NR
  else if (profile == "go-lib" && code ~ /uses:[ \t]*actions\/cache\/save@/) npmsave = NR
  else if (!gt && (code ~ /uses:.*\/save([@ ]|$)/ || code ~ /uses:.*cache\/save/)) {
    if (profile == "go-nightly" && (job == "cache-write" || job == "cache-write-macos")) saves[job] = 1
    else bad(NR,profile == "go-nightly" ? "a cache save outside cache-write and cache-write-macos, the jobs that write the cache" : "a cache save; the call reads the cache and never writes it")
  }
  if (code ~ /uses:[ \t]*actions\/checkout@/) costep = NR
  if (costep && code ~ /^          ref:[ \t]*\$\{\{ steps\.head\.outputs\.sha \}\}[ \t]*$/) coref = 1
  if (gd && code ~ /^[ \t]+(- )?run:.*go-lib\/golden-changed\.sh/) chstep = NR
  if (gd && code ~ /uses:[ \t]*actions\/upload-artifact@/) upstep = NR
  if (upstep && code ~ /^          if-no-files-found:[ \t]*error[ \t]*$/) upfiles = 1
  if (gd && code ~ /(^|[^A-Za-z0-9_-])git[ \t]+push([ \t]|$)/) bad(NR, "git push; the golden update pushes nothing")
  if (job == "deps" && index(code, "          name: vuln-${{ steps.deps.outputs.vuln-sha }}") == 1) record = 1
  # In a step it is judged when the step ends (endstep); on the job, or written any other way, it is red here.
  if (profile == "go-release" && index(low, "continue-on-error")) {
    if (steps && code ~ /^        continue-on-error: true$/) coe = NR
    else bad(NR, coemsg())
  }
  if (profile == "go-release" && job == "engine") {
    if (code ~ /^        run: bash "\$RUNNER_TEMP\/birdtable-ci\/go-lib\/release-container\.sh"[ \t]*$/) engrun = NR
    if (code ~ /^(      - |        )id:[ \t]*container[ \t]*$/) engid = 1
    if (code ~ /^        run: bash "\$RUNNER_TEMP\/birdtable-ci\/go-lib\/release-start\.sh"[ \t]*$/) engstart = NR
    if (code ~ /^          TARGET: \$\{\{ matrix\.target \}\}[ \t]*$/) engtarget = 1
    if (code ~ /^          ENGINE_PATH: \$\{\{ inputs\.engine-path \}\}[ \t]*$/) engpath = 1
    if (!engother && code !~ /^[ \t]*$/ && code !~ /^(      - |        )(name|if|run):/ && code !~ /^        env:[ \t]*$/ && code !~ /^          (TARGET: \$\{\{ matrix\.target \}\}|ENGINE_PATH: \$\{\{ inputs\.engine-path \}\})[ \t]*$/) engother = NR
    if (engup && index(code, "          name: engine-${{ matrix.pass }}-${{ matrix.target }}") == 1) engupengine = 1
    if (code ~ /^(      - |        )uses:[ \t]*actions\/upload-artifact@/) engup = NR
    if (engup && index(code, "          name: runner-image-${{ matrix.pass }}-${{ matrix.target }}") == 1) engupname = 1
    if (engup && code ~ /^          if-no-files-found:[ \t]*error[ \t]*$/) engupfiles = 1
  }
  if (costep && index(code, "          repository: ${{ inputs.target-repository ||") == 1) cocaller = 1
  if (costep && (code ~ /^          fetch-depth: 0[ \t]*$/ || index(code, "          fetch-depth: ${{ inputs.fetch-depth }}") == 1)) codepth = 1
  if (costep && code ~ /path:[ \t]*\.birdtable-ci[ \t]*$/) copath = 1
  if (code ~ /path:[ \t]*\.birdtable-ci[ \t]*$/ && lastref !~ /ref:[ \t]*\$\{\{ job\.workflow_sha \}\}/)
    bad(NR, "go-lib is checked out at another commit than job.workflow_sha")
  if (code ~ /^[ \t]+ref:/) lastref = code
  if (job == proofjob && code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/validate-sha[ \t]*$/ && !validate) validate = NR
  if (job == proofjob && code ~ /uses:[ \t]*\.\/\.\.\/\.\.\/_temp\/birdtable-ci\/actions\/tree-proof[ \t]*$/ && !treeproof) treeproof = NR
  if (code ~ /uses:.*actions\/setup-go-lib[ \t]*$/) setup = NR
  if (nodejobs && code ~ /uses:.*actions\/setup-go-lib[ \t]*$/ && !gosetup[job]) gosetup[job] = NR
  if (setup && code ~ /^[ \t]+cache:/) {
    v = code; sub(/^[ \t]+cache:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
    if (v != cachewant) bad(NR, "setup-go-lib is given another cache than " cachewant)
    setup = 0
  }
  if (setup && NR > setup && code ~ /^      - /) { bad(setup, "setup-go-lib is not given cache: " cachewant); setup = 0 }
}
END {
  endstep()
  if (dlline) heldbad()
  if (!header) bad(1, "the header does not point to docs/" profile ".md")
  if (perms != 1 || !permok) bad(permline + 0, readonly ? "permissions is not contents: read, once, at the top" : "permissions is not contents: read and actions: read, once, at the top")
  if (!readonly && !actionsok) bad(permline + 0, "permissions does not hold actions: read, which the runs lookup needs")
  if (profile == "go-nightly") for (i = split("unit os-leg os-leg-macos", sj, " "); i > 0; i--) { job = sj[i]; if (job in jobline && (!held[job] || held[job] == 1)) bad(jobline[job], statemsg()) }
  if (profile == "go-nightly" && !record) bad(jobline["deps"] + 0, "job deps does not upload the artifact vuln-<vuln-sha>, which a release reads")
  if (profile == "go-nightly" && !saves["cache-write"]) bad(jobline["cache-write"] + 0, "job cache-write does not write the cache with setup-go-lib/save")
  if (profile == "go-nightly" && ("cache-write-macos" in jobline) && !saves["cache-write-macos"]) bad(jobline["cache-write-macos"], "job cache-write-macos does not write the cache with setup-go-lib/save")
  if (tp) {
    if (!("make" in jobline && "push" in jobline && "records-pr" in jobline) || !("verify" in jobline) || njobs != 4) bad(1, "tag-push.yml has four jobs: make, push, records-pr and verify")
    if (!tpwrite["push"]) bad(jobline["push"] + 0, "job push: permissions is not contents: write")
    if (!tpwrite["records-pr"] || !tppr) bad(jobline["records-pr"] + 0, "job records-pr: permissions is not contents: write and pull-requests: write")
    if (ifs["records-pr"] != tpif) bad(ifline["records-pr"] ? ifline["records-pr"] : jobline["records-pr"] + 0, "job records-pr: if: is not " tpif)
    if (ifs["verify"] != tpverif) bad(ifline["verify"] ? ifline["verify"] : jobline["verify"] + 0, "job verify: if: is not " tpverif)
    for (i = 1; i <= njobs; i++) { j = jobs[i]; if (!tpevent[j] || !tpname[j]) bad(jobline[j], "job " j ": does not run tag-push-event.sh with EVENT_NAME: ${{ github.event_name }}, which refuses a pull request") }
    if (!tpran["tasks:make"] || !tpran["tasks:verify"] || !tpran["push:push"] || !tpran["records:records-pr"] || !tpran["verify:verify"]) bad(1, "tag-push-tasks.sh (in make and verify), tag-push-push.sh, tag-push-records.sh and tag-push-verify.sh each run in their job")
  }
  if (rel) {
    if (!validate) bad(jobline[proofjob] + 0, "job " proofjob " does not run validate-sha")
    if (!treeproof) bad(jobline[proofjob] + 0, "job " proofjob " does not run tree-proof")
    if (validate && treeproof && validate > treeproof) bad(treeproof, "job " proofjob " runs tree-proof before validate-sha")
  }
  if (profile == "go-release") for (i = 1; i in relorder; i++) if (!(relorder[i] in jobline)) bad(1, "no job " relorder[i] "; the release has twelve jobs")
  if (profile == "go-release" && ("start" in jobline)) {
    if (firstfour["start"] != firstfour["engine"]) bad(jobline["start"], "job start: its first four steps are not those of job engine")
    if (jobhead["start"] laststeps["start"] != startwant()) bad(jobline["start"], "job start: is not, word for word, a dry run\047s job on windows-latest that holds build\047s engine to its digest, runs release-start-windows.sh given TARGET and ENGINE alone, and after it does nothing but count its API calls")
  }
  if (profile == "go-release" && ("sign" in jobline)) {
    if (firstfour["sign"] != firstfour["engine"]) bad(jobline["sign"], "job sign: its first four steps are not those of job engine")
    if (jobhead["sign"] laststeps["sign"] != signwant()) bad(jobline["sign"], "job sign: is not, word for word, the job that holds check\047s release to its digest, signs its assets with actions/attest and uploads the attestation, with contents: read, id-token: write and attestations: write, and with no environment, no cache, no secret, no checkout of the caller\047s and no command of its own")
  }
  if (profile == "go-release") for (j in attestwant) if ((j in jobline) && attests[j] != attestwant[j]) bad(jobline[j], "job " j ": does not pass ATTEST: ${{ inputs.attest && \047true\047 || \047false\047 }} to " (j == "guard" ? "release-settings.sh and release-guard.sh" : "release-check.sh"))
  if (app && mints != 1) bad(jobline["modules"] + 0, "job modules does not mint the app token once")
  if (app && mints == 1 && !(scoperead && scoperepos && scopeowner)) bad(jobline["modules"], "job modules: the app token is not contents: read on the repositories of private-modules, of the caller organization")
  if (app) for (j = 1; j <= 2; j++) { vj = j == 1 ? "guard" : "modules"; if ((profile == "go-lib" || profile == "go-release-proof") && vj == "guard") continue; if (!vis[vj]) bad(jobline[vj] + 0, "job " vj " does not pass VISIBILITY: ${{ github.event.repository.visibility }}, which refuses private-modules in a repository that is not private") }
  if (profile == "go-release" && ("publish" in jobline)) {
    if (!pubwrite) bad(jobline["publish"], "job publish: permissions is not contents: write")
    if (ifs["publish"] != pubif) bad(ifline["publish"] ? ifline["publish"] : jobline["publish"], "job publish: if: is not " pubif)
    if (!publishes) bad(jobline["publish"], "job publish does not run release-publish.sh")
    if (puborder != "1234") bad(jobline["publish"], "job publish: its steps are not, once each and in this order, release-publish.sh hold, create, read and public, each given STAGE and BUNDLE, and hold SIGNER: birdtable/ci/.github/workflows/go-release.yml and SIGNER_SHA: ${{ job.workflow_sha }}, word for word")
    if (!index(jobhead["publish"], "\n      ATTEST: ${{ inputs.attest && \047true\047 || \047false\047 }}\n")) bad(jobline["publish"], "job publish: does not pass ATTEST: ${{ inputs.attest && \047true\047 || \047false\047 }}, from the input, so a signature asked for and not made would be published past")
  }
  # publish asks nothing of install and os itself, so check asks it for them on a release. A dry run publishes nothing.
  if (profile == "go-release" && ("check" in jobline) && ifs["check"] != checkif) bad(ifline["check"] ? ifline["check"] : jobline["check"], "job check: if: is not " checkif ", which keeps a red install or os from a release, and on a dry run still compares the two builds")
  if (profile == "go-release" && ("check" in jobline) && checkorder != "12345") bad(jobline["check"], "job check: its steps are not, once each and in this order, release-check.sh with no if: and with ROWS: ${{ needs.guard.outputs.engine }}, which says which engines were built once, the download of install-digest-*, release-artifacts.sh install-digest and release-digest.sh compare, each if: fromJSON(needs.guard.outputs.run).digest, and the upload of the release with no if:; each has the keys it needs alone, nothing else is downloaded after release-check.sh, and nothing else is uploaded but the API call count")
  if (profile == "go-release") for (j in uploadouts) if ((j in jobline) && !index(jobhead[j], "    outputs:\n") || (j in jobline) && !index(jobhead[j], uploadouts[j])) bad(jobline[j], "job " j ": its outputs do not hold the digest of each artifact it uploads, word for word")
  if (profile == "go-release" && !defshell) bad(1, "no defaults: run: shell: bash at the top; without it a run: step on Linux has no pipefail, and a command that fails before a | leaves its step green")
  if (profile == "go-release" && ("engine" in jobline)) {
    if (!engcontainer) bad(jobline["engine"], "job engine: no step runs release-container.sh with id: container and if: matrix.container != \047\047, the build in engine-image")
    if (!engrecord) bad(jobline["engine"], "job engine: does not upload runner-image-${{ matrix.pass }}-${{ matrix.target }} with no if: and if-no-files-found: error, the record check reads")
    if (!engstarts) bad(jobline["engine"], "job engine: no step after its uploads runs release-start.sh, given TARGET and ENGINE_PATH, with if: startsWith(matrix.target, \047darwin_\047) && runner.os == \047macOS\047, the check that a darwin engine holds LC_UUID and starts")
    n = split("build rebuild", bj, " ")
    for (i = 1; i <= n; i++) if ((bj[i] in jobline) && ifs[bj[i]] != buildif) bad(ifline[bj[i]] ? ifline[bj[i]] : jobline[bj[i]], "job " bj[i] ": if: is not " buildif ", which keeps an engine that the engine job refused after its upload out of the release")
  }
  # A job with an if: after a job that can be skipped starts its if: with !cancelled() or always():
  # with no status function GitHub adds success(), which skips it whenever any job before it, however
  # far back, was skipped.
  if (profile == "go-release") for (i = 1; i <= njobs; i++) {
    j = jobs[i]
    if (ifs[j] == "" || ifs[j] ~ /^(\$\{\{ *)?(!cancelled\(\)|always\(\))/) continue
    delete seen; nq = 0; q[++nq] = j; skip = ""
    for (k = 1; k <= nq && skip == ""; k++) {
      v = needs[q[k]]; gsub(/[][ \t]/, "", v); m = split(v, up, ",")
      for (u = 1; u <= m; u++) if (up[u] != "" && !(up[u] in seen)) {
        seen[up[u]] = 1; q[++nq] = up[u]
        if (ifs[up[u]] != "") { skip = up[u]; break }
      }
    }
    if (skip != "") bad(ifline[j], "job " j ": its if: does not start with !cancelled() or always(), so a skipped " skip " before it would skip it")
  }
  for (i = 1; i <= njobs; i++) {
    j = jobs[i]
    if (!first[j]) bad(jobline[j], "job " j ": its first step does not print birdtable/ci at its commit")
    if (!refuses[j] || !exits[j]) bad(jobline[j], "job " j ": its first step does not refuse a commit it cannot name")
    if (tests[j] && tmo[j] != "${{ matrix.minutes }}") bad(jobline[j], "job " j ": runs test.sh, and its timeout is not matrix.minutes")
    if ((j == "extra-check" || j == "extra-check-macos" || checks[j]) && tmo[j] != "${{ matrix.job-minutes }}") bad(jobline[j], "job " j ": its timeout is not matrix.job-minutes, the minutes of its check and those of its set-up")
    if (tests[j] && !counts[j]) bad(jobline[j], "job " j ": runs test.sh, and not actions/test-counts")
    if (gotests[j] && !(userns[j] && userns[j] < gotests[j])) bad(gotests[j], "job " j ": runs the caller\047s tests with no user namespace step before them: bash go-lib/userns.sh, no if:, LABEL its runs-on")
    if (gosetup[j] && j != planner && !prepared[j]) bad(gosetup[j], "job " j ": sets up Go and loads the caller\047s packages, but runs no prepare after it, if: " prepif ": a module that go:embeds what prepare writes does not load")
    if (gd) {
      if (j != "update") bad(jobline[j], "job " j ": go-golden-update.yml has one job, update")
      continue
    }
    # go-tools.yml has one job, held whole by its text below.
    if (gt) continue
    if (profile == "go-flake-hunt" && tmo[j] != "${{ matrix.minutes }}" && !(tmo[j] ~ /^([1-9]|10)$/)) bad(jobline[j], "job " j ": its timeout-minutes is not 10 at most")
    if (profile == "go-lib" && tests[j] && j != "hunt" && (!lined[j] || !labelled[j])) bad(jobline[j], "job " j ": runs test.sh, and does not give test-counts package-line and runner")
    if (tp) {
      if (!(j in tpneeds)) bad(jobline[j], "job " j ": not a job of tag-push")
      else if (needs[j] != tpneeds[j]) bad(jobline[j], "job " j ": needs is not " (tpneeds[j] == "" ? "nothing" : tpneeds[j]))
      continue
    }
    if (profile == "go-release") {
      if (!(j in relneeds)) bad(jobline[j], "job " j ": not a job of the release")
      else if (needs[j] != relneeds[j]) bad(jobline[j], "job " j ": needs is not " (relneeds[j] == "" ? "nothing" : relneeds[j]))
      if (builds[j] && !tagged[j]) bad(builds[j], "job " j ": runs build-command, and does not set GORELEASER_CURRENT_TAG to inputs.tag")
      continue
    }
    if (j == planner || j == "gate" || j == "os-report") continue
    if (profile == "go-lib" && j == "modules") continue
    want = "needs." planner ".result == '\''success'\'' && fromJSON(needs." planner ".outputs.run)." j
    # parts follows the test jobs, and any of them may be skipped.
    if (j == "parts") want = "always() && " want
    # In go-lib the changes job follows modules, which a default call skips: without !cancelled() the implicit success() skips every job after it.
    if (profile == "go-lib" && j != "parts") want = "${{ !cancelled() && " want " }}"
    # In go-release-proof the jobs that build follow modules too, which a call without private-modules skips.
    # A modules job that failed leaves no artifact, and their download of it is red.
    if (profile == "go-release-proof" && (j == "build-matrix" || j == "api" || j == "extra-check")) want = "${{ !cancelled() && " want " }}"
    # The macOS chain: a job after the first runs when the one before it failed, unless the night is cancelled.
    # deps runs when a leg of its scan failed too, to say so.
    if (profile == "go-nightly" && (j == "cache-write-macos" || j == "deps" || j == "os-leg-macos" || j == "race-macos" || j == "extra-check-macos")) want = "${{ !cancelled() && " want " }}"
    if (ifs[j] != want) bad(ifline[j] ? ifline[j] : jobline[j], "job " j ": if: is not " want)
    gatewant = gatewant (gatewant == "" ? "" : ", ") j
  }
  if (tp || gt) exit broken
  if (gd) {
    if (!("update" in jobline)) bad(1, "no job update; go-golden-update.yml has one job")
    exit broken
  }
  if (rel) {
    if ("gate" in jobline) bad(jobline["gate"], "a gate job; the release proof has none")
    exit broken
  }
  gatewant = "[" (profile == "go-lib" ? "modules, " : "") planner ", " gatewant "]"
  if (!("gate" in jobline)) bad(1, "no gate job")
  else {
    if (ifs["gate"] != "always()") bad(jobline["gate"], "job gate: if: is not always()")
    if (needs["gate"] != gatewant) bad(jobline["gate"], "job gate: needs is not " gatewant)
  }
  exit broken
}' "$f"
broken=$?

# go-tools.yml has one shape: from permissions: on it is go-tools.shape, word for word, but for comments,
# blank lines and the commit after an action's @. So the writer has one job; of the caller's code it runs
# prepare alone; prepare, Node and the write are each skipped unless the shared tools' entry is a miss; and the
# one concurrency: is the job's own. Above permissions: there are only name:, on:, workflow_call: and inputs:.
if [ "$profile" = go-tools ]; then
  shape=$(dirname "${BASH_SOURCE[0]}")/go-tools.shape
  # awk reads an empty first file as none, and would take the workflow for its own shape.
  [ -r "$shape" ] && [ -s "$shape" ] || { echo "rules: go-lib/go-tools.shape is missing, not readable or empty, so nothing holds $f"; exit 1; }
  awk -v f="$f" '
  function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1; exit }
  FNR == NR { want[++last] = $0; next }
  /^[ \t]*(#|$)/ { next }
  { sub(/@[0-9a-f]+ # v[0-9.]+$/, "@"); sub(/ # zizmor: .*$/, "") }
  /^permissions:/ { body = 1 }
  !body {
    match($0, /^ */)
    if (RLENGTH < 6 && $0 !~ /^(name: go-tools|on:|  workflow_call:|    inputs:)$/) bad(FNR, "above permissions: go-tools.yml holds more than name: and the inputs of workflow_call")
    next
  }
  $0 != want[++at] { bad(FNR, "go-tools.yml is not its one shape: want " (at > last ? "nothing more" : "\"" want[at] "\"")) }
  END { if (!broken && at < last) { printf "rules: %s:%d: go-tools.yml ends before \"%s\"\n", f, FNR, want[at + 1]; broken = 1 } exit broken }
  ' "$shape" "$f" || broken=1
fi

# The macOS chain, in go-nightly.yml: one night holds at most macos-max-parallel macOS runners at once,
# across all its jobs. The macOS rows run in the chain's jobs alone, one job after another, each capped (os-report,
# the Intel legs, at 1):
# the first needs changes alone, each other [changes, the one before] and runs unless the night is
# cancelled (the plan rule above holds that if:). os-leg, race, extra-check and cache-write read the
# other rows; their -macos copies run their steps word for word, with their name (the check name),
# runs-on, timeout-minutes and continue-on-error. No other job reads a list with macOS rows whole.
if [ "$profile" = go-nightly ]; then
  awk -v f="$f" '
  function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
  /^jobs:/ { injobs = 1; next }
  injobs && /^  [a-z][a-z0-9-]*:[ \t]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job); line[job] = NR; insteps = 0; next }
  injobs && job != "" && /^    steps:/ { insteps = 1; next }
  injobs && job != "" && /^    [a-z]/ { insteps = 0 }
  injobs && insteps && /^      / { body[job] = body[job] $0 "\n" }
  injobs && job != "" && /^    (name|runs-on|timeout-minutes|continue-on-error):/ { keys[job] = keys[job] $0 "\n" }
  injobs && job != "" && /^    needs:/ { needs[job] = $0 }
  injobs && job != "" && /^    if:/ { ifs[job] = $0 }
  injobs && job != "" && /^      max-parallel:/ { mp[job] = $0 }
  injobs && job != "" && /^        include:/ { inc[job] = $0; incline[job] = NR }
  END {
    chainlist = "deps-leg-macos, cache-write-macos, os-leg-macos, race-macos, extra-check-macos, os-report"
    n = split(chainlist, chain, ", ")
    for (i = 1; i <= n; i++) {
      j = chain[i]; inchain[j] = 1
      if (!(j in line)) { bad(1, "no job " j ": the macOS chain is " chainlist); continue }
      want = i == 1 ? "    needs: changes" : "    needs: [changes, " chain[i - 1] "]"
      if (needs[j] != want) bad(line[j], "job " j ": needs is not " substr(want, 12) ", its place in the macOS chain " chainlist)
      if (i > 1 && index(ifs[j], "    if: ${{ !cancelled() && ") != 1)
        bad(line[j], "job " j ": its if: does not start with !cancelled(), so a failed or skipped " chain[i - 1] " would skip it")
      if (j == "os-report") {
        if (mp[j] != "      max-parallel: 1") bad(line[j], "job " j ": strategy.max-parallel is not 1, one Intel Mac at a time")
      } else if (mp[j] != "      max-parallel: ${{ fromJSON(needs.changes.outputs.max-parallel) }}")
        bad(line[j], "job " j ": strategy.max-parallel is not the plan\047s max-parallel")
    }
    split("os-leg:legs race:race extra-check:extra cache-write:cache deps-leg:vuln", src, " ")
    for (i = 1; i in src; i++) {
      s = src[i]; sub(/:.*/, "", s); l = src[i]; sub(/.*:/, "", l); m = s "-macos"
      if (inc[s] != "        include: ${{ fromJSON(needs.changes.outputs." l "-by-os).other }}")
        bad(incline[s] ? incline[s] : line[s] + 0, "job " s ": its matrix is not the plan\047s " l "-by-os.other; its macOS rows run in " m)
      if (!(m in line)) continue
      if (inc[m] != "        include: ${{ fromJSON(needs.changes.outputs." l "-by-os).macos }}")
        bad(incline[m] ? incline[m] : line[m], "job " m ": its matrix is not the plan\047s " l "-by-os.macos")
      if (body[m] != body[s]) bad(line[m], "job " m ": its steps are not " s "\047s, word for word")
      if (keys[m] != keys[s]) bad(line[m], "job " m ": its name, runs-on, timeout-minutes and continue-on-error are not " s "\047s")
    }
    for (j in inc)
      if (!(j in inchain) && inc[j] ~ /outputs\.(legs|race|extra-job|cache|report)\)/)
        bad(incline[j], "job " j ": its matrix reads a list whole, macOS rows too, outside the macOS chain")
    exit broken
  }' "$f" || broken=1
fi

# The cache's scopes, in go-lib.yml and go-nightly.yml: a job that reads the cache asks for an entry
# go-nightly.yml's cache-write fills, the one writer of Go's caches. setup-go-lib's key starts with the
# scope, the job's id when the step names none, so a job that asks for another name finds nothing, starts
# cold on every run, and stays green. The scopes written are the ones go-lib/plan.sh gives cache-write's
# rows (its cache_entry lines). The jobs on a workflow's list below read a scope nobody writes, each for
# the reason beside it; one leaves the list when its scope is written.
cold=''
case $profile in
go-lib)
  #   changes         plans the run, and every other job waits for it: it lists packages and compiles no
  #                   test, and to restore a large entry takes longer than the job does without one.
  #   os-report       runs on Intel macOS, where the plan gives cache-write no row: go-nightly's reason,
  #                   below.
  cold='changes os-report'
  ;;
go-nightly)
  #   changes         plans the run: it lists packages and compiles no test.
  #   live            builds with the live tags, on the nights of a caller that sets live.
  #   fuzz            builds with the fuzzer's own instrumentation, which no test job's entry holds.
  #   deps-leg        runs the vulnerability scan, no test; deps-leg-macos and deps likewise.
  #   os-report       runs on Intel macOS, where the plan gives cache-write no row: the entry is not
  #                   shown to save a Mac runner more than its own job takes (docs/go-nightly.md, "The
  #                   cache"). A scope alone would not warm it: it needs the plan's row too.
  cold='changes live fuzz deps-leg deps-leg-macos deps os-report'
  ;;
esac
if [ "$profile" = go-lib ] || [ "$profile" = go-nightly ]; then
  written=$(awk '!/^[ \t]*#/ { while (match($0, /\$\(cache_entry "[^"]*" [a-z-]+ /)) {
    split(substr($0, RSTART, RLENGTH), w, " "); printf "%s ", w[3]; $0 = substr($0, RSTART + RLENGTH) } }' \
    "$(dirname "${BASH_SOURCE[0]}")/plan.sh")
  awk -v f="$f" -v cold="$cold" -v written="$written" '
  function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
  # judge: one scope a job asks for, against the ones written and the list.
  function judge(n, j, s) {
    if (j in iscold) { if (s in iswritten) bad(n, "job " j ": cache-write writes the scope " s ", so " j " is not one of the jobs that start cold: take it off the list in go-lib/rules.sh") }
    else if (!(s in iswritten)) bad(n, "job " j ": it reads the cache under the scope " s ", which cache-write does not write (it writes " list "), so it starts cold on every run")
  }
  function endstep(   n, p) {
    if (at) {
      reads[job] = 1; n = scopeline ? scopeline : at
      if (scope == "${{ matrix.scope }}" && (job == "cache-write" || job == "cache-write-macos")) n = 0
      else if (!scopeline) judge(n, job, job)
      else if (scope ~ /^[A-Za-z0-9._-]+$/) judge(n, job, scope)
      else if (scope ~ /^\$\{\{ matrix\.runner == \047ubuntu-latest\047 && \047[a-z-]+\047 \|\| \047[a-z-]+\047 \}\}$/) {
        split(scope, p, "\047"); judge(n, job, p[4]); judge(n, job, p[6])
      }
      else bad(n, "job " job ": setup-go-lib\047s scope is " scope ", which this rule cannot read")
    }
    at = 0; scope = ""; scopeline = 0
  }
  BEGIN {
    n = split(written, w, " "); for (i = 1; i <= n; i++) if (!(w[i] in iswritten)) { iswritten[w[i]] = 1; list = list (list == "" ? "" : ", ") w[i] }
    m = split(cold, c, " "); for (i = 1; i <= m; i++) iscold[c[i]] = 1
    if (!n) bad(1, "go-lib/plan.sh names no scope for cache-write in a cache_entry line, so no job\047s scope can be judged")
  }
  /^[ \t]*(#|$)/ { next }
  { code = $0; sub(/[ \t]+#.*$/, "", code); sub(/[ \t]+$/, "", code) }
  /^jobs:/ { injobs = 1; next }
  !injobs { next }
  code ~ /^  [a-z][a-z0-9-]*:$/ { endstep(); job = code; gsub(/[ :]/, "", job); next }
  code ~ /^      - / { endstep() }
  code ~ /uses:.*actions\/setup-go-lib$/ { at = NR }
  code ~ /^          scope:/ { scope = code; sub(/^ *scope:[ \t]*/, "", scope); scopeline = NR }
  END {
    endstep()
    for (i = 1; i <= m; i++) if (!(c[i] in reads)) bad(1, "no job " c[i] " reads the cache: take it off the list of the jobs that start cold in go-lib/rules.sh")
    exit broken
  }' "$f" || broken=1
fi

# The hunt's macOS copy, in go-flake-hunt.yml: hunt reads the plan's hunt-by-os.other rows and hunt-macos
# the macos rows, at most macos-max-parallel at once (strategy.max-parallel the plan's max-parallel).
# hunt-macos runs hunt's steps word for word, with its name (the check name), runs-on and timeout-minutes.
if [ "$profile" = go-flake-hunt ]; then
  awk -v f="$f" '
  function bad(n, msg) { printf "rules: %s:%d: %s\n", f, n, msg; broken = 1 }
  /^jobs:/ { injobs = 1; next }
  injobs && /^  [a-z][a-z0-9-]*:[ \t]*$/ { job = $0; sub(/^  /, "", job); sub(/:.*/, "", job); line[job] = NR; insteps = 0; next }
  injobs && job != "" && /^    steps:/ { insteps = 1; next }
  injobs && job != "" && /^    [a-z]/ { insteps = 0 }
  injobs && insteps && /^      / { body[job] = body[job] $0 "\n" }
  injobs && job != "" && /^    (name|runs-on|timeout-minutes|continue-on-error):/ { keys[job] = keys[job] $0 "\n" }
  injobs && job != "" && /^      max-parallel:/ { mp[job] = $0 }
  injobs && job != "" && /^        include:/ { inc[job] = $0; incline[job] = NR }
  END {
    if (!("hunt" in line) || !("hunt-macos" in line)) { bad(1, "go-flake-hunt.yml needs the jobs hunt and hunt-macos"); exit 1 }
    if (inc["hunt"] != "        include: ${{ fromJSON(needs.plan.outputs.hunt-by-os).other }}")
      bad(incline["hunt"] ? incline["hunt"] : line["hunt"], "job hunt: its matrix is not the plan\047s hunt-by-os.other; its macOS rows run in hunt-macos")
    if (inc["hunt-macos"] != "        include: ${{ fromJSON(needs.plan.outputs.hunt-by-os).macos }}")
      bad(incline["hunt-macos"] ? incline["hunt-macos"] : line["hunt-macos"], "job hunt-macos: its matrix is not the plan\047s hunt-by-os.macos")
    if (mp["hunt-macos"] != "      max-parallel: ${{ fromJSON(needs.plan.outputs.max-parallel) }}")
      bad(line["hunt-macos"], "job hunt-macos: strategy.max-parallel is not the plan\047s max-parallel")
    if (body["hunt-macos"] != body["hunt"]) bad(line["hunt-macos"], "job hunt-macos: its steps are not hunt\047s, word for word")
    if (keys["hunt-macos"] != keys["hunt"]) bad(line["hunt-macos"], "job hunt-macos: its name, runs-on and timeout-minutes are not hunt\047s")
    exit broken
  }' "$f" || broken=1
fi

# The publish fixture, beside go-release.yml: canary.yml calls canary-publish-if.yml, whose install, check,
# sign and publish jobs have go-release's needs: and if: word for word, so the canary's calls prove those
# if:s as GitHub reads them: with modules and engine skipped, install, check and publish run; with check red,
# publish does not; and publish runs after a green sign and not after a red one, or one asked for and skipped.
# For that last call the fixture's sign has one term more, taken out here before the two are compared.
if [ "$profile" = go-release ]; then
  fx="$(dirname "$f")/canary-publish-if.yml"
  # jobif prints the needs: and if: lines of job $1 in file $2, and the lines of each that are indented
  # past it (a folded or block one), blank lines among them too.
  jobif() { awk -v job="  $1:" '/^jobs:/ { j = 1; next } j && /^  [a-z][a-z0-9-]*:[ \t]*$/ { p = index($0, job) == 1; c = 0; next } p && c && (/^     / || /^[ \t]*$/) { print; next } { c = 0 } p && /^    (needs|if):/ { print; c = 1 }' "$2"; }
  if [ ! -f "$fx" ]; then
    echo "rules: $f:1: no canary-publish-if.yml beside it, the fixture that proves publish's if:"
    broken=1
  else
    for job in install check sign publish; do
      fxif=$(jobif "$job" "$fx")
      [ "$job" != sign ] || fxif=${fxif/ && inputs.sign != \'skipped\' \}\}/ \}\}}
      if [ "$fxif" != "$(jobif "$job" "$f")" ] || [ -z "$(jobif "$job" "$f")" ]; then
        echo "rules: $fx:1: job $job: its needs: and if: are not go-release.yml's, word for word"
        broken=1
      fi
    done
  fi
fi

# The keys, in every shared workflow: written plain, so that the rules, which read text, see each key GitHub does.
# A block scalar's lines (a run: |, an if: >-) are text, not keys, and are passed over. The line is read with its
# comment: a # in quotes starts none. A [...] closes on its own line, so that no line after it is read as anything
# but what it is. In go-release.yml the one shell: is that of the file's own defaults:, so no step takes pipefail
# from its script.
wfs=()
for w in "$(dirname "$f")"/*.yml "$(dirname "$f")"/*.yaml; do [ ! -f "$w" ] || wfs+=("$w"); done
awk -v f="$(dirname "$f")/$(basename "$f")" -v profile="$profile" '
function bad(what) { printf "rules: %s:%d: a key is not written plain (%s): GitHub reads it, and a rule that reads the text does not\n", FILENAME, FNR, what; broken = 1 }
# open: whether a [...] goes on past this line: with its quoted text out, a quote is left or a [ has no ].
function open(s,   o, c) {
  gsub(/"([^"\\]|\\.)*"|\047[^\047]*\047/, "", s)
  o = gsub(/\[/, "", s); c = gsub(/\]/, "", s)
  return s ~ /["\047]/ || o != c
}
FNR == 1 { block = 0; top = "" }
/^[ \t]*$/ { next }
{ match($0, /^ */); ind = RLENGTH }
block && ind > depth { next }
{ block = 0 }
/^[ \t]*#/ { next }
{
  match($0, /^ *(- +)*/); depth = RLENGTH; t = substr($0, depth + 1)
  v = t; if (v ~ /^[A-Za-z_][A-Za-z0-9_-]*:[ \t]/) sub(/^[A-Za-z_][A-Za-z0-9_-]*:[ \t]+/, "", v)
  flow = v; gsub(/\$\{\{/, "", flow); sub(/[ \t]+#.*$/, "", flow)
}
depth == 0 { top = t }
profile == "go-release" && FILENAME == f && t ~ /^shell:/ && top !~ /^defaults:/ { printf "rules: %s:%d: a shell: besides that of the file\047s defaults:, which every run: step has; another may have no pipefail\n", FILENAME, FNR; broken = 1 }
t ~ /^["\047].*["\047][ \t]*:/ { bad("in quotes") }
t ~ /^[A-Za-z_][A-Za-z0-9_-]*[ \t]+:([ \t]|$)/ { bad("a space before its colon") }
t ~ /^\?([ \t]|$)/ { bad("after a ?") }
t ~ /^-?[ \t]*(#.*)?$/ { bad("a dash alone on its line") }
v ~ /^[&*!]/ { bad("an anchor, an alias or a tag") }
flow ~ /^\{/ && flow !~ /^\{[ \t]*\}$/ || flow ~ /^\[.*\{/ { bad("in a {...} mapping") }
flow ~ /^\[/ && open(flow) { bad("in a [...] of several lines, which may hold one") }
v ~ /^[|>][-+0-9]*[ \t]*(#.*)?$/ { block = 1 }
END { exit broken }
' "${wfs[@]}" || broken=1

# The jobs: line, in every shared workflow: one, and plain, so that the rules by job, the next one too, start in each.
for w in "${wfs[@]}"; do
  n=$(grep -c '^jobs:$' "$w" || true)
  [ "$n" = 1 ] || { echo "rules: $w: $n lines are 'jobs:' and nothing more, want one: the rules see no job under any other line"; broken=1; }
done

# The job ids, in every shared workflow: plain, so that no job is one the rules above do not see.
awk '
FNR == 1 { injobs = 0; first = 0 }
/^[ \t]*(#|$)/ { next }
/^[^ \t]/ { injobs = ($0 ~ /^jobs:/); first = injobs; next }
!injobs { next }
(first || $0 !~ /^    /) && $0 !~ /^  [a-z][a-z0-9-]*:$/ {
  printf "rules: %s:%d: a job id that is not plain: write two spaces, a-z, 0-9 and dash, a colon and nothing after it; the rules see no other line as a job\n", FILENAME, FNR; broken = 1
}
{ first = 0 }
END { exit broken }
' "${wfs[@]}" || broken=1

# The proof in job gate: the caller's files come after the gate's answer, and nothing of theirs is run.
case $profile in
go-lib | go-nightly)
  awk -v f="$f" -v profile="$profile" '
  function bad(n, msg) { printf "rules: %s:%d: job gate: %s\n", f, n, msg; broken = 1 }
  # The step that keeps the API call count, word for word, the commit of upload-artifact aside.
  function count(i,  t) { t = text[i]; sub(/actions\/upload-artifact@[^ \n]+( #[^\n]*)?/, "actions/upload-artifact@", t); return t == countwant }
  function has(i, l) { return index("\n" text[i], "\n" l "\n") }
  function keys(i,  n, k, ln, out) {
    n = split(text[i], ln, "\n")
    for (k = 1; k < n; k++) if (ln[k] ~ /^      (-| ) [a-z-]+:/) { sub(/^      (-| ) /, "", ln[k]); sub(/:.*/, "", ln[k]); out = out ln[k] " " }
    return out
  }
  /^[ \t]*(#|$)/ { next }
  /^jobs:/ { injobs = 1; next }
  injobs && /^  [^ ]/ { ingate = $0 ~ /^  gate:[ \t]*$/; if (ingate) top = NR; insteps = 0; next }
  !ingate { next }
  /^    [^ ]/ { insteps = $0 ~ /^    steps:/; inouts = $0 ~ /^    outputs:/; next }
  inouts { outs = outs $0 "\n" }
  insteps && /^      - / { line[++n] = NR }
  insteps && n { text[n] = text[n] $0 "\n" }
  END {
    if (!top) exit broken
    countwant = "      - name: keep the API call count\n        if: always()\n        continue-on-error: true\n        uses: actions/upload-artifact@\n        with:\n          name: api-calls-${{ job.check_run_id }}\n          path: ${{ runner.temp }}/api-calls-out/count\n          if-no-files-found: ignore\n          retention-days: 1\n"
    envwant = "          GATE: ${{ steps.gate.outputs.gate }}\n          FULL: ${{ needs.changes.outputs.full }}\n"
    if (profile == "go-nightly") envwant = envwant "          MOVED: ${{ needs.changes.outputs.moved }}\n          TARGET_REPOSITORY: ${{ inputs.target-repository }}\n          EVENT: ${{ github.event_name }}\n          MACOS: always\n"
    else envwant = envwant "          HUNT: ${{ inputs.run }}\n          TARGET_REPOSITORY: ${{ inputs.target-repository }}\n          EVENT: ${{ github.event_name }}\n          LABELS: ${{ toJSON(github.event.pull_request.labels.*.name) }}\n          PROOF_FROM_LABEL: ${{ inputs.proof-from-label }}\n          BATCH_BRANCH: ${{ inputs.batch-branch }}\n          HEAD_REF: ${{ github.event.pull_request.head.ref }}\n          HEAD_REPOSITORY: ${{ github.event.pull_request.head.repo.full_name }}\n          REPOSITORY: ${{ github.repository }}\n          MACOS: ${{ inputs.macos }}\n"
    envwant = "        env:\n" envwant "          OS: ${{ needs.changes.outputs.os }}\n"
    for (i = 1; i <= n; i++) {
      if (has(i, "        id: gate")) g = i
      if (has(i, "        id: proof")) p = i
      if (text[i] ~ /uses:[ \t]*actions\/checkout@/ && !has(i, "          repository: ${{ job.workflow_repository }}")) { callers++; co = i }
      if (index(text[i], "continue-on-error") && !count(i)) bad(line[i], "a step with continue-on-error, so its failure would not be read")
    }
    if (!g || !p || callers != 1) { bad(top, "it has not one step gate, one step proof and one checkout of the caller"); exit broken }
    if (co < g) bad(line[co], "the caller is checked out before the gate has answered")
    if (p != co + 1) bad(line[p], "the step proof does not follow the checkout of the caller at once")
    if (keys(co) != "name if uses with " || !has(co, "        if: needs.changes.outputs.full == \047true\047")) bad(line[co], "the checkout of the caller is not if: needs.changes.outputs.full == \047true\047 alone")
    if (keys(p) != "name id env run ") bad(line[p], "the step proof has another key than name, id, env and run, so it may run past a red step or in another shell")
    a = index(text[p], "        env:\n"); b = index(text[p], "        run:")
    if (!a || substr(text[p], a, b - a) != envwant) bad(line[p], "the env of the step proof is not, line for line, the one proof.sh is given in " profile ".yml: a line it lost is read as its default")
    want = "        run: |\n          TREE=$([ \"$FULL\" != true ] || git rev-parse \047HEAD^{tree}\047) bash \"$RUNNER_TEMP/birdtable-ci/go-lib/proof.sh\"\n"
    if (substr(text[p], index(text[p], "        run:")) != want) bad(line[p], "the step proof runs more than proof.sh with the tree git names")
    report = "      - name: report API calls\n        if: always()\n        env:\n          JOB: gate\n        run: |\n          [ -f \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" ] && bash \"$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh\" report || true\n"
    for (i = p + 1; i <= n; i++)
      if (text[i] != report && !count(i)) bad(line[i], "a step after proof besides the API call count, with the caller\047s files in the workspace")
    if (!index("\n" outs, "\n      gate: ${{ steps.gate.outputs.gate }}\n")) bad(top, "the output gate is not the step gate\047s own")
    if (!index("\n" outs, "\n      proof-tree: ${{ steps.proof.outputs.proof-tree }}\n")) bad(top, "the output proof-tree is not the step proof\047s own")
    exit broken
  }' "$f" || broken=1
  ;;
esac

# The sealed inputs of job fuzz: who gets the file, what goes up, and whose key it is encrypted to.
if [ "$profile" = go-nightly ]; then
  IFS= read -r -d '' sealed <<'STEPS'
      - name: seal the failing inputs
        id: seal
        if: failure() && steps.fuzz.outputs.failed-targets != '' && github.event.repository.visibility == 'public' && github.repository_owner_id == '342701058'
        env:
          FAILED_TARGETS: ${{ steps.fuzz.outputs.failed-targets }}
          REPOSITORY: ${{ inputs.target-repository || github.repository }}
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/fuzz-seal.sh"
      - name: the sealed inputs
        if: failure() && steps.seal.outcome == 'success'
        uses: actions/upload-artifact@
        with:
          name: fuzz-inputs-sealed-${{ job.check_run_id }}
          path: ${{ runner.temp }}/fuzz-sealed/fuzz-inputs.age
          if-no-files-found: error
          retention-days: 14
          compression-level: 0
      - name: cleanup
STEPS
  code=$(grep -vE '^[[:space:]]*(#|$)' "$f" | sed -E 's|(actions/upload-artifact@)[^ ]+( #.*)?$|\1|')
  job=$(awk '/^  fuzz:$/ { on = 1; next } on && /^  [^ ]/ { exit } on' <<<"$code")
  at=$(grep -n '^  fuzz:$' "$f" | head -n 1 | cut -d: -f1)
  case $job in *"          retention-days: 30
$sealed"*) ;; *)
    echo "rules: $f:${at:-1}: job fuzz: the steps that seal and upload the failing inputs are not, word for word, the two after the failing inputs"
    broken=1
    ;;
  esac
  # The run: line of the one step and the path: line of the other.
  n=$(grep -cE 'fuzz-(seal|recipient)' <<<"$code")
  [ "$n" = 2 ] || { echo "rules: $f:${at:-1}: $n lines name fuzz-seal, fuzz-sealed or fuzz-recipient, want the 2 of job fuzz's two steps"; broken=1; }

  lib=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -c1-64; }
  seal_sum=8e3a47de91a11473f4e61ded2b3362cb80e2550302bfac74ba6de6c0bf619fe9
  [ "$(sha256 <"$lib/fuzz-seal.sh")" = "$seal_sum" ] ||
    { echo "rules: go-lib/fuzz-seal.sh: it is not the script whose sha256 this rule holds (docs/go-nightly.md, \"The sealed inputs\")"; broken=1; }
  key=$(cat "$lib/fuzz-recipient.txt" 2>/dev/null; printf x)
  key=${key%x}
  form=ok
  case $key in age1tagpq1*$'\n') ;; *) form= ;; esac
  key=${key%$'\n'}
  [ "${#key}" = 2015 ] || form=
  case ${key#age1tagpq1} in *[!qpzry9x8gf2tvdw0s3jn54khce6mua7l]*) form= ;; esac
  [ -n "$form" ] ||
    { echo "rules: go-lib/fuzz-recipient.txt: it is not one line that is a public key of the kind age1tagpq1, 2015 characters"; broken=1; }
  # The line of tests/fuzz-sealed/tagtest-recipient.txt, by its sha256.
  test_line_sum=11404e3a4fe748d46a94d0478ed9b22a2ba75cbf62fdd70a5ef5c93e8bcf8050
  [ "$(printf '%s\n' "$key" | sha256)" != "$test_line_sum" ] ||
    { echo "rules: go-lib/fuzz-recipient.txt: it is age's own test key: anyone can open a file encrypted to it"; broken=1; }
fi

# The uses: lines, in every shared workflow and every action: plain, so no rule misses one by how it is written.
dir=$(dirname "$f")
plain=()
for w in "$dir"/*.yml "$dir"/*.yaml; do [ ! -f "$w" ] || plain+=("$w"); done
case $dir in
.github/workflows | */.github/workflows)
  for d in "$dir/../../actions" "$dir/../actions"; do
    [ -d "$d" ] || continue
    while IFS= read -r w; do plain+=("$w"); done < <(find "$d" -type f \( -name action.yml -o -name action.yaml \) | sort)
  done
  ;;
esac
if [ "${#plain[@]}" -gt 0 ]; then
  awk '
  function bad(msg) { printf "rules: %s:%d: %s\n", FILENAME, FNR, msg; broken = 1 }
  /^[ \t]*(#|$)/ { next }
  { code = $0; sub(/[ \t]+#.*$/, "", code); sub(/[ \t]+$/, "", code); named = 0 }
  code ~ /(^|[^A-Za-z0-9_-])["\047]?uses["\047]?[ \t]*:/ { named = 1 }
  code ~ /^[ \t]*(- +)?\?[ \t]+["\047]?uses/ { named = 1 }
  $0 ~ /[{,][ \t]*["\047]?uses["\047]?[ \t]*:/ { named = 1; code = "{" }
  !named { next }
  code !~ /^ *(- )?uses: [A-Za-z0-9_.][A-Za-z0-9_.\/:@-]*$/ { bad("a uses: that is not plain: write it as uses: <name>@<ref>, on one line, with no quotes and no {...}"); next }
  { sub(/^ *(- )?uses: /, "", code); sub(/@.*$/, "", code) }
  tolower(code) ~ /(^|\/)actions\// && code != tolower(code) { bad("a uses: that names actions/ and is not in lower case: " code) }
  END { exit broken }
  ' "${plain[@]}" || broken=1
fi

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
