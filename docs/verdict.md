# verdict

`actions/verdict` gives one red or green for a whole run. It is the last job of a test workflow, and
its job is the check a ruleset requires, by the name `verdict`.

```
  job a ──┐
  job b ──┼──► verdict ──► red or green, with one line per job and why
  job c ──┘      │
                 ├─ 1 · run.sh: the hunt rule, the inputs, and which skips are allowed
                 └─ 2 · re-actors/alls-green: every job green, or skipped where allowed
```

It is red on:

- any job that failed;
- any job that was cancelled, even one that may be skipped;
- any skipped job the caller did not list in `may-skip`, or, when the run has a changes job, that
  changes did not order skipped;
- an empty `needs` object (a verdict job that needs nothing proves nothing);
- a hunt dispatch, whatever its jobs end as;
- with `drain-needs-label`, a push to a ready drain without that label;
- with `other-label: true`, any run but one whose event is another label and whose needs were all skipped;
- a workflow of the repository that is more than a call of birdtable/ci, unless the step has
  `own-ci: false` ([own-ci.md](own-ci.md));
- an input it cannot read.

It is green otherwise.

Step 2 is [re-actors/alls-green](https://github.com/re-actors/alls-green) v1.3.0, pinned by commit.
It judges the results; step 1 is this repository's `run.sh` and adds the rules alls-green does not
have: the hunt rule, the drain-label guard, the other-label rule, and skips allowed only where the
caller and changes agree. `allowed-failures` is never passed, so no failure is ever allowed.

## Use

```yaml
jobs:
  # ... the run's jobs ...
  verdict:
    if: ${{ always() }}
    needs: [changes, test, checks]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
          may-skip: '["test", "checks"]'
          skip: ${{ needs.changes.outputs.skip }}
          hunt: ${{ inputs.run }}
```

`if: ${{ always() }}` is required: without it a failed job skips the verdict job, and a skipped
required check counts as passed. `needs` names every other job of the workflow.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `needs` | JSON object, required | none | always `${{ toJSON(needs) }}` | nobody: it is the needs context | `${{ toJSON(needs) }}` |
| `may-skip` | JSON list of job ids | `[]` | ids of jobs in `needs` | the repository, when a job of its own may be skipped by design | `'["test", "checks"]'` |
| `skip` | JSON list of job ids, or empty | empty | the changes job's `skip` output as it is | nobody: it is the changes job's output | `${{ needs.changes.outputs.skip }}` |
| `hunt` | string | empty | empty, or anything non-empty on a hunt dispatch | the repository, if it has a hunt dispatch | `${{ inputs.run }}` |
| `call-skipped` | `true` · `false` | `false` | the caller's `if:` on its call, negated | the repository, when its call job has an `if:` | `${{ github.event.pull_request.draft == true }}` |
| `drain-needs-label` | string | empty | empty, or the label a push to a ready drain needs to run the call | the repository, when its call skips a push to a ready drain without a label | `ci:full` |
| `other-label` | `true` · `false` | `false` | `verdict-other-label` of `actions/verdict/test-caller.yml` | nobody: `tools/callers` writes it, with the job's `name:` | that expression |
| `api-budget` | string | empty | empty, or a whole number of GitHub API calls | the repository, to make a run over that many calls red (docs/api-calls.md) | `2000` |
| `proof` | `true` · `false` | `false` | `true` in a caller whose run can prove a tree | the repository: its test workflow's required job | `true` |
| `own-ci` | `true` · `false` | `true` | `false` only while a workflow of the repository has steps of its own | the repository: its test workflow's required job | `false` |

- `may-skip`: a job listed here may end as skipped. A name not in `needs` is refused, so a renamed
  job cannot leave a stale allowance behind. A job id is `[A-Za-z_][A-Za-z0-9_-]*`.
- `skip`: empty means the run has no changes job, and `may-skip` alone decides. A list, even `[]`,
  means changes ran: a job is then allowed to be skipped only when it is in both `may-skip` and
  `skip`.
- `hunt`: a hunt dispatch is a run by hand of named tests, to see a guard go red. It proves nothing
  about the tree, and a green verdict at the head it ran on would stand for a whole run, so it is
  always red. The value is never printed.
- `call-skipped`: a caller whose call job (`ci: uses: …go-lib.yml`) has an `if:` passes the same
  condition, negated, so a run that skips the whole call is green, except on a pull request. It is
  green only when at least one need exists and every need was skipped; when any need ran, the rules
  above apply, so it never turns a red or a cancelled job green. **On a `pull_request` event it is
  red:** `verdict: no suite ran on this pull request: label it ci:full, or land it through a drain or
  the merge queue`, so a green verdict on a pull request means the suite ran at that head. A
  `merge_group` run never skips, and a skip on another event (a push) is judged as above. A drain
  that is not yet ready is a pull request, so it is red too: it is not landable until it is ready and
  has run. A private repository's verdict does not run, so nothing changes there.
- `drain-needs-label`: for a caller whose call runs on a drain when it is marked ready or
  labelled `ci:full`, `ci:os` or `ci:race-all`, and on a later push only when the pull request has this
  label. A push to a ready drain without it
  skips the call, which `call-skipped` would pass as green, though nothing proved the new head. With
  the input set, the verdict is red on exactly that run: a pull request event whose action is
  `synchronize`, whose branch begins `drain-`, which is not a draft, and whose labels lack this one.
  Both ignore case, as the caller's `startsWith()` and `contains()` do.
  Marking the drain ready, a label event, a draft, any other branch, and a run with no pull request
  are unaffected. It is read before `call-skipped`. The branch name and the labels are never
  printed; the label must be one line of printable text.
- `other-label`: `true` on a `labeled` event whose label is not `ci:full`, `ci:os` or `ci:race-all`. Such a
  label changes nothing a run proves, so the test caller skips its call, and its verdict job runs under the
  name `verdict-label`: the run writes no check named `verdict`, and the head keeps the one it had, red,
  running or green, or none. The step is then green, uploads no proof, and prints `verdict: this label
  changes nothing: no job ran for it, and the head's own verdict stands`. `true` is held to the run's own
  event and to its needs: it is red on any other event, on one of those three labels, when a need ran, and
  with no need at all. It is read before `drain-needs-label` and `call-skipped`, and the label is never
  printed. Pass it only with the job's `name:`, as the shape has them
  ([own-ci.md](own-ci.md#the-test-caller)): a job still named `verdict` would be green with nothing tested.
  Left out, a label is judged as any other event.
- `proof`: the tree a need's `proof-tree` output names (go-lib.yml's, [go-lib.md](go-lib.md#outputs))
  is uploaded as the artifact `proved-tree-<tree>`, a `proof.json` naming the tree, the repository,
  the commit, the run and the workflow, only when every need succeeded and the verdict is green. So
  a red job of the caller's own beside the call means no proof. A release looks the artifact up by
  that name ([SPEC §8](../SPEC.md#8-batch-landing-and-the-release-proof)).

- `own-ci`: on by default. The verdict is also red when a workflow of the repository has a job with
  steps of its own, or one that asks to write. Rules and messages: [own-ci.md](own-ci.md). Only an
  explicit `own-ci: false` turns it off, and the log and the job summary then say so on every run:
  `own-ci: off, by own-ci: false on this step: …`. Any other value, an empty one too, is red.

## Outputs

| Output | Type | Meaning |
|---|---|---|
| `proof-tree` | 40 hex, or empty | The tree uploaded as `proved-tree-<tree>`; empty when nothing was. |

The result is the job's own conclusion. The log has one line per skipped job from step 1, and one
line per job from step 2, with its result and what was required of it; with `proof: true`, one
`proof:` line saying what was uploaded, or why nothing was.

## Jobs and when

It is one step pair in the caller's own `verdict` job, which runs after every other job, whatever
they ended as. It runs on `ubuntu-latest` (or any runner with bash, jq and Python 3.11 or later)
in a few seconds.

## What it needs from the caller

The needs context, and `contents: read` on the verdict job: `own-ci`, on by default, reads the
repository's workflow files from GitHub with the run's token. With `own-ci: false` it needs no
permission. It needs no secret, and reads no file of the caller's checkout. With `drain-needs-label` it
reads the run's own event (its action, branch, draft state and labels), and with `other-label` its action and
the label it added, which needs nothing.

alls-green runs `python -m` in the job's working directory, which Python
would search first for the modules it imports, so the action sets `PYTHONSAFEPATH=1` on that
step and first runs `python -P`, which refuses to start below Python 3.11, where that variable
does nothing. A module the caller checked out, such as a `json.py`, is then never imported.
It still runs the `python` the job's `PATH` finds, so put no step before it that changes `PATH`.
With `proof: true` it uploads one artifact, which needs no permission beyond the
run's own.

## Failure messages

| Message | Why | What to do |
|---|---|---|
| `a hunt dispatch gives no verdict: it is red whatever its jobs end as` | `hunt` is set | Nothing: read the hunted job's own log for its result. |
| `needs is not a JSON object: pass needs: ${{ toJSON(needs) }}` | `needs` is not the needs context | Pass `${{ toJSON(needs) }}`. |
| `may-skip is not a JSON list of job ids, e.g. '["test"]'` | `may-skip` is not a JSON list, or holds a string that is no job id | Write it as a JSON list of job ids. |
| `may-skip names a job that is not in needs: <ids>` | a listed job is not in `needs`: renamed, removed or misspelt | Fix the name, or add the job to `needs`. |
| `skip is not a JSON list of job ids: pass the changes job's skip output as it is` | `skip` is set to something else | Pass the changes job's `skip` output unchanged, or leave `skip` out. |
| `<job>: skipped, and should have run: not in may-skip` | the job was skipped and is not allowed to be | Find why it was skipped (a failed job it needs, an `if:`); add it to `may-skip` only if it is skipped by design. |
| `<job>: skipped, and should have run: changes did not order it skipped` | the job may be skipped, but changes said it must run | The job's `if:` disagrees with changes: fix the `if:`. |
| `❌ <job> → 🔴 failure` or `⚫ cancelled` (alls-green) | the job failed or was cancelled | Read that job's log. A cancelled run is re-run, never passed. |
| ``❌ Invalid input jobs matrix, please provide a non-empty `needs` context`` (alls-green) | `needs` is `{}` | Give the verdict job a `needs:` list of every other job. |
| `Unknown option: -P` (the `Python 3.11 or later` step) | the runner's `python` is older than 3.11, which would ignore `PYTHONSAFEPATH` | Run the verdict job on `ubuntu-latest`, or set up Python 3.11 or later before it. |
| `call-skipped is not true or false` · `other-label is not true or false` · `proof is not true or false` | the input holds something else | Pass a boolean expression. |
| `own-ci is not true or false` | the input holds something else, or an expression that came out empty | Leave `own-ci` out, or write `own-ci: false` to turn the check off. |
| `own-ci: off, by own-ci: false on this step: …` | Not a failure: the step turns the check off. | Take `own-ci: false` out once every workflow is a call of birdtable/ci. |
| `::error title=own-ci::…` | a workflow of the repository is more than a call of birdtable/ci, or the job lacks `contents: read` | [own-ci.md](own-ci.md#failure-messages) has each message. |
| `a push to a ready drain without <label> runs no proof of its head: set it to draft and ready again, or label it ci:full, ci:os or ci:race-all` | `drain-needs-label` is set, and this run is a push to a ready drain that lacks the label, so its call was skipped | Set the drain to draft and mark it ready again, or label it `ci:full`, `ci:os` or `ci:race-all` (no other label runs the call); to prove each later push too, give it `<label>`. |
| `other-label is true on a run that is not a pull request's labeled event: …` · `other-label is true, and the label is one that changes what runs: …` · `other-label is true, and not every need was skipped: …` | the step passes `other-label: true` where the test caller's shape does not | Take the shape whole, or run `tools/callers/generate.mjs` again: [own-ci.md](own-ci.md#the-test-caller). |
| `drain-needs-label is not one line of printable text` | the input holds a newline or a control character | Pass the label's name alone. |
| `the pull request's labels are not a JSON list of names` | the event's labels could not be read | Report it: the action reads them from the event itself. |
| `proof: the needs' proof-tree outputs are not one 40-hex tree id` | two needs name different trees, or a value is not a tree id | Only the go-lib call sets `proof-tree`; a job of the caller's own must not output one. |
| `proof: nothing is uploaded: not every need succeeded (<jobs>)` | Not a failure by itself: the verdict's own rules judge those jobs. | Read the named jobs. |

## Tests

`tests/verdict/*.json` holds one fixture per rule. `bash tests/run.sh verdict`
(`tests/verdict/lib.sh`) runs each through `run.sh`, and standard-test.yml's `verdict-fixtures`
job runs each through the whole action. A fixture that should be red is a planted break: the
action must end red on it.

`tests/verdict/drain/*.json` are the `drain-needs-label` fixtures: a push to a ready drain without
the label (red), with it (green), a branch that is not a drain, a draft, a drain marked ready, the
input unset, a run with no pull request, and a label of two lines. Each gives the event it stands
for, so they run through `run.sh` alone: the action reads the event of the run, which a job
cannot fake. `drain-label-not-a-drain` runs the input through the whole action on this
repository's own event, whose branches are never `drain-*`, and must stay green.

`tests/verdict/event/other-label*.json` are the `other-label` fixtures, run through `run.sh` alone for the same
reason: another label with every need skipped (green), each of the three labels, a push, a merge-queue run, no
label, a need that ran, no need, a value that is no flag (all red), and the input left out. Each has a planted
break of `run.sh` it is red under.

`tests/verdict/own-ci/*.json` are the `own-ci` fixtures: no input (action.yml's default), `false` (the
log and the summary must name the opt-out, on a red run too), another value and an empty one (red). They
run through `run.sh`, and `verdict-own-ci` runs the whole action on this repository, whose jobs have
steps: red with no input, green with `false`, red with another value.

`verdict-planted` puts a `normalize_needed_jobs_status.py` in the working directory. Bare
alls-green must run it, which shows the plant is real. The verdict action must not run it: it
must stay red on a failed job, and be green on jobs that all succeeded. Green comes only from
alls-green's own answer, so the second case shows alls-green ran beside the plant, which red alone
would not. `tests/verdict/lib.sh` checks that action.yml keeps
`PYTHONSAFEPATH: '1'` on alls-green's step and the `python -P` step before it.
