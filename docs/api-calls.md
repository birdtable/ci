# api-calls

`go-lib/api-calls.sh` counts the GitHub API calls a job makes through the `gh` command and reports
the count. `actions/verdict` adds the jobs' counts into one number for the run, and, with
`api-budget`, is red when it is over.

```
  job:  start ──► steps that run gh ──► report ──► output api-calls, summary line
                                                          │
  verdict:  sum of the needs' api-calls ◄─────────────────┘ ──► summary line, red over api-budget
```

## Use

In a job, from a checkout of this repository:

```yaml
      - run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh" start
      # ... the job's steps ...
      - id: api-calls
        if: ${{ always() }}
        env:
          JOB: test
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh" report
```

and the job names it as an output, `api-calls: ${{ steps.api-calls.outputs.api-calls }}`, which
`verdict` reads from `needs`.

- `start` puts a counting `gh` first on `PATH` for the steps after it, and names its log in
  `API_CALLS_LOG`. A second `start` in the same job changes nothing.
- The counting `gh` runs the real one with the same arguments and gives its output and exit status
  unchanged. It counts each run that is not `gh auth`, `config`, `alias`, `completion`, `help`,
  `version` or `extension`, or a flag alone.
- `report` prints and adds to the job summary `api-calls: <JOB> <count>`, the same shape as the
  `minutes:` line, which the weekly sweep lists; it also sets the step output `api-calls`.

## What the count is

A floor, not an exact number:

- a run of `gh` is one call, and a `--paginate` run makes one call per page; it is counted once, and
  the summary line says `(at least: <n> paginated)`;
- a call an action makes by itself (checkout, cache, upload-artifact) or one made with `curl` is
  not seen.

## verdict

`verdict` adds up the `api-calls` outputs of its needs (a need without one counts none) and prints
`api-calls: run <total>` to the log and the summary.

| Input | Type | Default | Allowed values |
|---|---|---|---|
| `api-budget` | string | empty | empty, or a whole number of calls |

Empty (the default) only reports. With a number, the verdict is red when the total is over it:

| Message | Cause | Fix |
|---|---|---|
| `the run made <n> GitHub API calls, over api-budget <b>` | the needs' counts add up to more than `api-budget` | Find the heaviest job in the summary lines and make fewer calls, or raise the budget. |
| `api-budget is not a whole number` | the input is something else | Pass digits alone. |

## Not yet

The shared workflows do not call `start` and `report` yet, so a caller's verdict reports 0 until each
does; the weekly sweep does not list the heaviest callers yet.
