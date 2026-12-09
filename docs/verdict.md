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
- an input it cannot read.

It is green otherwise.

Step 2 is [re-actors/alls-green](https://github.com/re-actors/alls-green) v1.3.0, pinned by commit.
It judges the results; step 1 is this repository's `run.sh` and adds the rules alls-green does not
have: the hunt rule, and skips allowed only where the caller and changes agree. `allowed-failures`
is never passed, so no failure is ever allowed.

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

- `may-skip`: a job listed here may end as skipped. A name not in `needs` is refused, so a renamed
  job cannot leave a stale allowance behind. A job id is `[A-Za-z_][A-Za-z0-9_-]*`.
- `skip`: empty means the run has no changes job, and `may-skip` alone decides. A list, even `[]`,
  means changes ran: a job is then allowed to be skipped only when it is in both `may-skip` and
  `skip`.
- `hunt`: a hunt dispatch is a run by hand of named tests, to see a guard go red. It proves nothing
  about the tree, and a green verdict at the head it ran on would stand for a whole run, so it is
  always red. The value is never printed.

## Outputs

None. The result is the job's own conclusion. The log has one line per skipped job from step 1,
and one line per job from step 2, with its result and what was required of it.

## Jobs and when

It is one step pair in the caller's own `verdict` job, which runs after every other job, whatever
they ended as. It runs on `ubuntu-latest` (or any runner with bash, jq and Python 3.11 or later)
in a few seconds.

## What it needs from the caller

The needs context, and nothing else: no secret, no token, no permission. It reads no file of the
caller's checkout. alls-green runs `python -m` in the job's working directory, which Python
would search first for the modules it imports, so the action sets `PYTHONSAFEPATH=1` on that
step and first runs `python -P`, which refuses to start below Python 3.11, where that variable
does nothing. A module the caller checked out, such as a `json.py`, is then never imported.
It still runs the `python` the job's `PATH` finds, so put no step before it that changes `PATH`.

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

## Tests

`tests/verdict/*.json` holds one fixture per rule. `bash tests/run.sh verdict`
(`tests/verdict/lib.sh`) runs each through `run.sh`, and standard-test.yml's `verdict-fixtures`
job runs each through the whole action. A fixture that should be red is a planted break: the
action must end red on it.

`verdict-planted` puts a `normalize_needed_jobs_status.py` in the working directory. Bare
alls-green must run it, which shows the plant is real. The verdict action must not run it: it
must stay red on a failed job, and be green on jobs that all succeeded. Green comes only from
alls-green's own answer, so the second case shows alls-green ran beside the plant, which red alone
would not. `tests/verdict/lib.sh` checks that action.yml keeps
`PYTHONSAFEPATH: '1'` on alls-green's step and the `python -P` step before it.
