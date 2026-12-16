# api-calls

`go-lib/api-calls.sh` counts the GitHub API calls a job makes through the `gh` command and reports
the count. `actions/verdict` adds the jobs' counts into one number for the run, and, with
`api-budget`, is red when it is over. go-lib, go-nightly and go-release call it in every job.

```
  job:  start ──► steps that run gh ──► report ──► summary line, and the file `count`
                                                          │ uploaded as artifact api-calls-<job id>
  verdict:  downloads api-calls-* ◄──────────────────────┘
            sums the files ──► summary line, red over api-budget
```

## In a job

```yaml
      - name: count API calls
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh" start
      # ... the job's steps ...
      - name: report API calls
        if: always()
        env:
          JOB: unit
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/api-calls.sh" report
      - name: keep the API call count
        if: always()
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: api-calls-${{ job.check_run_id }}
          path: ${{ runner.temp }}/api-calls-out/count
```

- `start` puts a counting `gh` first on `PATH` for the steps after it, and names its log in
  `API_CALLS_LOG`. A second `start` in the same job changes nothing.
- The counting `gh` runs the real one with the same arguments and gives its output and exit status
  unchanged. It counts each run that is not `gh auth`, `config`, `alias`, `completion`, `help`,
  `version` or `extension`, or a flag alone.
- `report` prints, and adds to the job summary, `api-calls: <JOB> <count>`, the same shape as the
  `minutes:` line, so a sweep of the summaries lists the heaviest jobs and callers by the same
  reading. It also sets the step output `api-calls` and writes the file `count`, which the next
  step uploads: one artifact per job, whatever its matrix, named by the job's own id.

## What the count is

A floor, not an exact number:

- a run of `gh` is one call, and a `--paginate` run makes one call per page; it is counted once, and
  the summary line says `(at least: <n> paginated)`;
- a call an action makes by itself (checkout, cache, upload-artifact) or one made with `curl` is
  not seen.

## verdict

`verdict` downloads the run's `api-calls-*` artifacts (a run with none is not an error), adds up the
numbers in their `count` files and prints `api-calls: run <total>` to the log and the summary.

| Input | Type | Default | Allowed values |
|---|---|---|---|
| `api-budget` | string | empty | empty, or a whole number of calls |

Empty (the default) only reports. With a number, the verdict is red when the total is over it:

| Message | Cause | Fix |
|---|---|---|
| `the run made <n> GitHub API calls, over api-budget <b>` | the jobs' counts add up to more than `api-budget` | Find the heaviest job in the summary lines and make fewer calls, or raise the budget. |
| `api-budget is not a whole number` | the input is something else | Pass digits alone. |
| `an api-calls file does not hold a whole number` | an artifact named `api-calls-*` holds something else | Remove that artifact's step; only `api-calls.sh report` writes the file. |

A run's artifacts are those of every workflow it called, so a caller's verdict totals the whole run.
