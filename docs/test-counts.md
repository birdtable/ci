# test-counts

`actions/test-counts` reads the file `go test -json` wrote and gives one red or green for it. A
green `go test` exit alone does not prove the tests ran: a skip passes, and a panic in a goroutine
or a cut stream can leave tests that never ended. This action counts every test and is red on each
of those.

```
  go test -json ──► go-test.json ──► test-counts ──► red or green
                                       │
                                       ├─ log:      the counts, each top-level test by name (names),
                                       │            one ::error line per reason,
                                       │            then the output of each test that made it red
                                       ├─ summary:  the counts, and a table of what made it red
                                       └─ outputs:  passed, failed, skipped, unfinished
```

It is red on:

- a failed test or subtest;
- a skipped test or subtest;
- a package that did not build;
- a test that started and never ended: a panic outside the test's own goroutine, a timeout, or a killed
  binary. Under `-count` a test starts once a round, and one that ended fewer times than it started is
  unfinished, whichever round it hung in;
- a package that started and never ended: the stream was cut;
- a package that failed with no failed test of its own, as when `TestMain` exits 1 after its tests;
- a package with no passing test of its own: it has no test files, all its tests skipped, or `-run`
  matched none of them (not with `every-package: false`, nor for a package `no-test-packages` names);
- a package whose `go test` took longer than `package-line`, when the caller sets one;
- a non-zero `exit-status`, when nothing above made it red: `go test` failed in a way no event shows;
- no test passed, which includes an empty file and a file that is not `go test -json`'s output;
- with `names: true`, a list by name that could not be made. The counts and every other reason still stand beside it.

It is green otherwise. Lines that are not JSON objects are left out, so go's notes on stderr and a
runner's carriage returns do no harm.

A skip is allowed only when `allowed-skips` names its package, its test and the runner's system, and says why. An
allowed skip is still counted as skipped, is printed as `allowed skip: <package> <test> on <system> (<why>)`
and is listed in the job summary. A subtest is named as `go test` names it, such as `TestX/sub`. A
package none of whose tests passed stays red.

A listed test that did not skip is reported, so the list shrinks by evidence: when an entry's system is
the runner's and its package passed with no skip of that test, the log has a warning,
`listed skip did not happen on <system>: <package> <test>`, and the summary says to take the entry out.
The run stays green. With `every-package` false, a run of chosen tests, only a test that ran is reported.

## Find a test by name

With `names: true` the log has a closed group, `tests by name`, with one line for each top-level test, in a red run too:

```
test <linux|darwin|windows> <pass|skip|fail|unfinished> <package> <Name>
```

go-lib.yml, go-nightly.yml and go-flake-hunt.yml pass it, but where `target-repository` names another repository. To
show that a test ran, and on which system, from the run alone:

```sh
gh run view <run> -R <owner>/<repo> --log | grep -E 'test (linux|darwin|windows) [a-z]+ <package> <Name>$'
```

- **One line a test in each job that ran it.** Under `-count` it has the worst outcome of the test's rounds:
  `unfinished`, then `fail`, `skip` and `pass`. So `pass` means every round passed.
- **What a line proves:** what `go test`'s events said. It is no proof against code that wants to lie, since tested
  code can write such an event, or such a line, itself.
- **Not in the list:** a test that an extra check alone runs, since an extra check does not go through this action.
- **Subtests are not listed**, since a subtest's name is often made of its data. The counts hold them.
- Without `names: true` the log says `test-counts: names not listed: …` and holds no list. A red run still names
  the tests that made it red.

## Use

```yaml
    steps:
      # ... checkout and setup-go-lib ...
      - name: go test
        id: test
        run: |
          status=0
          go test -json -count=1 ./... > "$RUNNER_TEMP/go-test.json" || status=$?
          echo "status=$status" >> "$GITHUB_OUTPUT"
      - uses: birdtable/ci/actions/test-counts@main
        if: ${{ !cancelled() }}
        with:
          json: ${{ runner.temp }}/go-test.json
          exit-status: ${{ steps.test.outputs.status }}
```

`if: ${{ !cancelled() }}` makes it run after a red `go test` step too, so the log names each failed
test and prints its output in one place. go-lib.yml's test jobs run it this way
([go-lib.md](go-lib.md)).

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `json` | path, required | none | a file `go test -json` wrote, from the workspace or absolute | the repository, where its test step writes the file | `${{ runner.temp }}/go-test.json` |
| `exit-status` | number, or empty | empty | the exit status of the step that ran `go test`; empty: not checked | the repository, from its test step's output | `${{ steps.test.outputs.status }}` |
| `every-package` | `true` · `false` | `true` | `false` only on a run of chosen tests, such as a hunt's `-run`, where most packages hold none of them | the repository's hunt job | `${{ inputs.run == '' }}` |
| `no-test-packages` | JSON list of import paths, or empty | empty: none | packages with no tests, which `every-package` does not count; a setting a person reads, never a silent pass | the repository, for a package such as a `main` with no test of its own | `'["example.com/lib/cmd/probe"]'` |
| `package-line` | seconds, or a JSON object of runner label to seconds with an optional `default`, or empty | empty: no line | numbers above 0 | the repository, to hold each package's time | `'{"default": 45, "macos-latest": 15}'` |
| `allowed-skips` | JSON list of `{"package", "test", "system", "why"}`, or empty | empty: every skip is red | `system` one of `linux`, `darwin`, `windows`; the names exactly as `go test -json` writes them | the repository, for a test that has nothing to run on one system | `'[{"package": "example.com/lib/x", "test": "TestUnixSocket", "system": "windows", "why": "unix sockets only"}]'` |
| `skips-record` | a path, or empty | empty: none written | a file to write `{"ran", "skipped"}` to: this system's listed entries whose package passed, and those that skipped | go-nightly.yml, which joins them over its legs | `${{ runner.temp }}/go-lib-skips.json` |
| `names` | `true`, anything else is `false` | `false` | `true` lists each top-level test in the log ([Find a test by name](#find-a-test-by-name)); only where whoever may read the run may read the tested code | the workflow that calls the action | `${{ inputs.target-repository == '' }}` |
| `hunt` | a word | `false` | go-lib.yml's and go-flake-hunt.yml's hunt jobs alone, as `true`. Any word but `false` holds output back in a repository that is neither private nor internal. | `true` |
| `task-events` | a word | `false` | With `hunt`: any word but `false` holds back the output of every package, for events a caller's task wrote. | `true` |
| `runner` | runner label, or empty | empty | the label of the runner the tests ran on, which picks `package-line`'s entry | the job that calls the action | `${{ matrix.runner }}` |

A package's time is the `Elapsed` of its own `pass` or `fail` event. At the line is green; over it is
red. An object's keys are runner labels, matched exactly. A runner with no entry takes `default`, and
has no line when there is none.

## Outputs

| Output | Type | What it is |
|---|---|---|
| `passed` | number | tests and subtests that passed |
| `failed` | number | tests and subtests that failed |
| `skipped` | number | tests and subtests that were skipped |
| `unfinished` | number | tests and subtests that ended fewer times than they started, each named and counted once |

The log's first line is `tests: <passed> passed, <failed> failed, <skipped> skipped, <unfinished> unfinished`,
and the job summary starts with the same line.

## Jobs and when

It is one step, after the caller's `go test -json` step, in each job that runs tests. It runs on
Linux, macOS and Windows runners with bash and jq, as GitHub's hosted images have them, and takes
under a second for a few thousand tests.

## What it needs from the caller

The file, and nothing else: no secret, no token, no permission.

## How it treats test output

The output of each test that made the run red is printed to the log, and after a timeout the package's
output from `panic: test timed out after` on, whichever test `go test -json` files it under, and also when the panic
follows a line a test left with no end, such as a prompt. Each race detector's report is printed whole, from
`WARNING: DATA RACE` to its closing line of `=`, or to the end of the package's output when it has none,
whichever test it is filed under. It stands between `::stop-commands::`
and its resume line, with a random token, so a line a test prints cannot act as a workflow command.
That includes `::add-mask::`, `::error` and the rest. Every test and package name in an `::error`
line or the summary is shown as printable ASCII, with each other character as `?`. So a name in a
forged stream cannot carry a line break, and with it a command, into the log. In the summary table,
`|` and backticks in a name are also shown as `?`.

The list of `names` stands between a `::stop-commands::` line and its resume line too, with a random token of its
own, made just before the list. A name there keeps letters and digits of any script and printable ASCII. Each other
character is `?`, and `##[` is written `## [`.

A hunt of go-lib.yml or go-flake-hunt.yml holds some of that output back: [go-lib.md](go-lib.md#what-a-hunt-shows).
Those jobs alone set the inputs `hunt` and `task-events`; for any other caller the log is as above.

## Failure messages

Each message is an `::error title=test-counts::` line. A list names at most ten, then "and N more".

| Message | Why | What to do |
|---|---|---|
| `json is empty: pass the path of the file go test -json wrote` | `json` is empty | Pass the path. |
| `json names no file: go test -json's output was not written there` | no file at `json` | Check the test step writes to the same path, and that it ran. |
| `failed (N): <package> <test>, ...` | tests failed | Read each one's output below the error lines. |
| `skipped (N), and a skip proves nothing on this runner: <package> <test>, ...` | tests were skipped | Make the test run on this runner, or keep it off this runner with `-run` or a build tag. |
| `started and never ended (N), a panic outside the test or a killed binary: <package> <test>, ...` | a test has more `run` events than ends | Read its output: a panic in a goroutine it started, a timeout, or the binary was killed (out of memory). After a timeout, `running tests:` in the output below lists what ran. |
| `did not build (N): <package>, ...` | a package or its test binary did not compile | Read the build output below the error lines. |
| `package started and never ended (N), the stream is cut: <package>, ...` | the file ends mid-package | The test step was killed or its output cut: check its timeout and the runner's log. |
| `package failed with no failed test (N): <package>, ...` | a package failed though each test passed | Read the package's output below: `TestMain` exited non-zero, or a test binary's own check failed. |
| `package over its line of <s> s on <runner> (N): <package> <time> s, ...` | a package's tests took longer than `package-line`; "on <runner>" is left out when `runner` is empty | Make the package's tests quicker, or raise the line in the caller's file. |
| `package-line is not a number of seconds above 0, or a JSON object of such numbers` | the input holds something else | Pass seconds, or an object of them. |
| `allowed-skips is not a JSON list of {package, test, system, why} objects, system one of linux, darwin or windows` | an entry lacks a key, holds another, or names another system | Give each entry the four keys and no other. |
| `no test passed: is this go test -json's output, and did any test run?` | nothing passed | Check the step ran `go test -json`, that `-run` matches tests, and the path is right. |
| `package with no passing test (N), no test files or its tests skipped or none run: <package>, ...` | a package ended green and none of its tests passed, or it has no test files | Add a test, make its tests run here, or fix a `-run` that matches none of them. A package with no tests by design goes in `no-test-packages`. On a run of chosen tests, pass `every-package: false`. |
| `go test exited <n>, and every package reads green: see the log above` | `exit-status` is not 0 and no event is red | Read the test step's log: `go test` failed outside any package's events, such as a bad flag or a package pattern it could not load. |
| `every-package is not true or false` · `exit-status is not a number: pass the exit status of the step that ran go test` · `no-test-packages is not a JSON list of import paths` | the input holds something else | Pass a boolean, the step's status output, or a JSON list. |

## Tests

`tests/test-counts/<name>.jsonl` holds one stream per rule, with `<name>.want` beside it: why,
the exit, the `::error` line and the counts line, and the inputs `exit-status`, `every-package` and
`no-test-packages`, `package-line` and `runner` when the case sets them. `over-line`, `under-line`,
`over-line-default`, `over-line-runner`, `under-line-runner` and `refused-package-line` are short streams written by hand,
with the package's time set, and the suite takes out the comparison to see `over-line` turn green. The six
`race-*` cases are written by hand in the form of a race detector's report; each names a `break` of
`run.sh` under which the suite sees it turn red, and `hides` what the log must not hold. All
the others but `truncated`, `forged-name`, `later-round-hang`, `timeout-under-ended`, `timeout-after-open-line`, `three-rounds`, `no-passing-test`, `chosen-tests` and `exit-status` are go 1.27.4's own output from a small module, with paths cut to
`/tmp/tc` and `/usr/local/go`. `no-passing-test` (and `chosen-tests`, the same stream with
`every-package: false`) is `skip`'s passing package followed by `zero-passes`' package under another
name; `exit-status` is `all-green` with `exit-status: 2`. `all-green` and `exit-status` name their
package with no test files in `no-test-packages`; `no-test-files` is the same stream without it, and red.
The other three `refused-*` cases are those streams with an input that is not of its type (`every-package: yes`,
`exit-status: two`, `no-test-packages` an object): each is red on its refusal, with an empty counts line,
since nothing is read.
`later-round-hang`, `timeout-under-ended`, `timeout-after-open-line` and `three-rounds` are written by hand in the form of go's own:
a test that passes in the first round of `-count=3` and hangs in the second, a timeout filed under a test that has ended while
another runs, the same after a prompt with no line end, and three green rounds.
`truncated` is `all-green` cut after a test's `run` event. `forged-name` is written by hand, since
go itself escapes such names. `bash tests/run.sh test-counts` (`tests/test-counts/lib.sh`) runs
`run.sh` on each and checks the exit, the
`::error` line, the counts in the log, the summary and the outputs, and that commands are stopped
before any test output. standard-test.yml's `test-counts-fixtures` job runs the whole action on
each, with `names: true`, and checks its result and its four outputs.

The list by name has its cases in `tests/actions`, `test-counts-names-*`, each red under its planted break: `pass`,
`skip`, `rounds`, `sub` (a subtest), `fuzz` (a fuzz target's seed), `break` (a line break in a name), `stop`, `hash`
(`##[`), `off`, `default` (the input's default is `false`) and `error` (a list that fails). `tests/go-lib/rules-names` holds the workflows' steps.
