# test-counts

`actions/test-counts` reads the file `go test -json` wrote and gives one red or green for it. A
green `go test` exit alone does not prove the tests ran: a skip passes, and a panic in a goroutine
or a cut stream can leave tests that never ended. This action counts every test and is red on each
of those.

```
  go test -json ──► go-test.json ──► test-counts ──► red or green
                                       │
                                       ├─ log:      the counts, one ::error line per reason,
                                       │            then the output of each test that made it red
                                       ├─ summary:  the counts, and a table of what made it red
                                       └─ outputs:  passed, failed, skipped, unfinished
```

It is red on:

- a failed test or subtest;
- a skipped test or subtest (a package with no test files is not a test, and is not counted);
- a package that did not build;
- a test that started and never ended: a panic outside the test's own goroutine, or a killed binary;
- a package that started and never ended: the stream was cut;
- a package that failed with no failed test of its own, as when `TestMain` exits 1 after its tests;
- no test passed, which includes an empty file and a file that is not `go test -json`'s output.

It is green otherwise. Lines that are not JSON objects are left out, so go's notes on stderr and a
runner's carriage returns do no harm.

There is no input to allow a skip. A test that cannot run on a runner is moved off it by the
caller's own `go test -run` or build tags, so the skip never happens. It is not passed over here.

## Use

```yaml
    steps:
      # ... checkout and setup-go-lib ...
      - name: go test
        run: go test -json -count=1 ./... > "$RUNNER_TEMP/go-test.json"
      - uses: birdtable/ci/actions/test-counts@main
        if: ${{ !cancelled() }}
        with:
          json: ${{ runner.temp }}/go-test.json
```

`if: ${{ !cancelled() }}` makes it run after a red `go test` step too, so the log names each failed
test and prints its output in one place.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `json` | path, required | none | a file `go test -json` wrote, from the workspace or absolute | the repository, where its test step writes the file | `${{ runner.temp }}/go-test.json` |

## Outputs

| Output | Type | What it is |
|---|---|---|
| `passed` | number | tests and subtests that passed |
| `failed` | number | tests and subtests that failed |
| `skipped` | number | tests and subtests that were skipped |
| `unfinished` | number | tests and subtests that started and never ended |

The log's first line is `tests: <passed> passed, <failed> failed, <skipped> skipped, <unfinished> unfinished`,
and the job summary starts with the same line.

## Jobs and when

It is one step, after the caller's `go test -json` step, in each job that runs tests. It runs on
Linux, macOS and Windows runners with bash and jq, as GitHub's hosted images have them, and takes
under a second for a few thousand tests.

## What it needs from the caller

The file, and nothing else: no secret, no token, no permission.

## How it treats test output

The output of each test that made the run red is printed to the log between `::stop-commands::`
and its resume line, with a random token, so a line a test prints cannot act as a workflow command.
That includes `::add-mask::`, `::error` and the rest. Every test and package name in an `::error`
line or the summary is shown as printable ASCII, with each other character as `?`. So a name in a
forged stream cannot carry a line break, and with it a command, into the log. In the summary table,
`|` and backticks in a name are also shown as `?`.

## Failure messages

Each message is an `::error title=test-counts::` line. A list names at most ten, then "and N more".

| Message | Why | What to do |
|---|---|---|
| `json is empty: pass the path of the file go test -json wrote` | `json` is empty | Pass the path. |
| `json names no file: go test -json's output was not written there` | no file at `json` | Check the test step writes to the same path, and that it ran. |
| `failed (N): <package> <test>, ...` | tests failed | Read each one's output below the error lines. |
| `skipped (N), and a skip proves nothing on this runner: <package> <test>, ...` | tests were skipped | Make the test run on this runner, or keep it off this runner with `-run` or a build tag. |
| `started and never ended (N), a panic outside the test or a killed binary: <package> <test>, ...` | a test has a `run` event and no end | Read its output: a panic in a goroutine it started, or the binary was killed (timeout, out of memory). |
| `did not build (N): <package>, ...` | a package or its test binary did not compile | Read the build output below the error lines. |
| `package started and never ended (N), the stream is cut: <package>, ...` | the file ends mid-package | The test step was killed or its output cut: check its timeout and the runner's log. |
| `package failed with no failed test (N): <package>, ...` | a package failed though each test passed | Read the package's output below: `TestMain` exited non-zero, or a test binary's own check failed. |
| `no test passed: is this go test -json's output, and did any test run?` | nothing passed | Check the step ran `go test -json`, that `-run` matches tests, and the path is right. |

## Tests

`tests/test-counts/<name>.jsonl` holds one stream per rule, with `<name>.want` beside it: why,
the exit, the `::error` line and the counts line. All of them but `truncated` and `forged-name` are
go 1.27.4's own output from a small module, with paths cut to `/tmp/tc` and `/usr/local/go`.
`truncated` is `all-green` cut after a test's `run` event. `forged-name` is written by hand, since
go itself escapes such names. `bash tests/run.sh test-counts` (`tests/test-counts/lib.sh`) runs
`run.sh` on each and checks the exit, the
`::error` line, the counts in the log, the summary and the outputs, and that commands are stopped
before any test output. standard-test.yml's `test-counts-fixtures` job runs the whole action on
each, and checks its result and its four outputs.
