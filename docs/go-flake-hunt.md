# go-flake-hunt.yml: a flake hunt for Go libraries

`.github/workflows/go-flake-hunt.yml` runs chosen tests many times, to catch the ones that fail only
now and then. A library's own `flake-hunt.yml` calls it on a schedule or by hand. The tests to hunt
are named one of three ways:

- `test`, a `go test -run` pattern;
- `find-task`, a task in the library's Taskfile that prints the tests' names, one per line;
- `task`, a task in the library's Taskfile that runs the tests itself.

Each test runs `count` times in each of `shards` jobs on each runner of `systems`; a `task` runs once in
each of those jobs. No job runs for
more than 10 minutes. If there is no test to hunt, no job runs, and the call is green. The hunt only
reads: the token reads contents and nothing else, no secret is asked for, the cache is read and never
written, nothing is uploaded, and no issue is written. A hunt finds a flake; it proves no tree.

```
  caller's flake-hunt.yml (schedule, dispatch) ──► go-flake-hunt.yml
     plan ── settings · find-task ──┬─ tests or task: hunt <runner> <shard> × systems × shards
                                    └─ none named:   no job (green)
     gate ◄── plan, hunt
```

## Contents

- [A caller](#a-caller)
- [The tests](#the-tests)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [Failure messages](#failure-messages)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

```yaml caller=tests/docs/callers/go-flake-hunt.yml
# .github/workflows/flake-hunt.yml: the go-lib preset's flake hunt.
# What each job does and every setting: birdtable/ci docs/go-flake-hunt.md
name: flake-hunt
on:
  schedule:
    - cron: '41 4 * * 1'
  workflow_dispatch:
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('flake-hunt-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('flake-hunt-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('flake-hunt-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('flake-hunt-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('flake-hunt-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('flake-hunt-ci-full-{0}', github.ref)
    || format('flake-hunt-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  hunt:
    uses: birdtable/ci/.github/workflows/go-flake-hunt.yml@main
    with:
      find-task: flaky
      count: '200'
      systems: '["ubuntu-latest", "windows-latest", "macos-latest"]'
```

The caller's run is red when `gate` is. To read why, open the red `hunt` job: test-counts names
each failing test, with its package and runner.

## The tests

- **`test`** is one `go test -run` pattern, one line of at most 500 characters, such as
  `^TestDial(Timeout|Retry)$`.
- **`find-task`** names a task of the repository's Taskfile.
  - The plan job runs it as `task --silent <find-task>`, after Go and the tools are set up, at the
    caller's commit.
  - It prints the tests to hunt, one name per line, and nothing else. Each name is a `Test`,
    `Example` or `Fuzz` function's name, and there are at most 100.
  - The plan sorts the names, drops repeats and blank lines, and hunts them as one anchored
    pattern, `^(A|B)$`.
  - When it prints nothing, no job runs, and the call is green. A scheduled hunt over a list that
    is empty today costs nothing.

- **`task`** names a task of the repository's Taskfile that runs `go test -json` itself.
  - Each hunt job runs it once, from the repository's root, by the task runner on `PATH`
    (`tools.lock`) or in `tools/task.mod`. For more runs, raise `shards`.
  - It adds its events to the file `CI_TEST_JSON` names, and finds `packages` in `CI_PKGS` and the test
    timeout in `CI_TEST_TIMEOUT` ([its variables](go-lib.md#variables-each-job-hands-to-the-repositorys-task)).
  - Its `go test` passes `-count=1` or more. Without it Go may replay an earlier pass from its test cache,
    and test-counts reads that as a run.
  - `race`, `tags`, `modules` and a `count` of your own never reach the task's own `go test`, so each is
    refused, not dropped. Set them in the task.
  - A job has 10 minutes, and go-lib stops the tests 2 minutes before its end. A list that does not fit is
    split by `packages`, in calls of their own.
  - test-counts reads the events alone: a package the task never ran is in none, and no setting finds it.

At most one of the three may be set. With none, no job runs.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `test` | `go test -run` pattern | empty | The tests to hunt ([the tests](#the-tests)). |
| `find-task` | a Taskfile task's name | empty | A task that prints the tests to hunt, one per line ([the tests](#the-tests)). |
| `task` | a Taskfile task's name | empty | A task that runs the tests itself, once in each job ([the tests](#the-tests)). |
| `count` | whole number, 1 to 1000 | `100` | `go test -count` in each job. With `task`, leave it out. |
| `shards` | whole number, 1 to 10 | `1` | Jobs per runner, each running the tests `count` times. Runners × shards is 20 at most. |
| `systems` | JSON list | `["ubuntu-latest"]` | Runners the standard uses: `ubuntu-latest`, `windows-latest`, `macos-latest`, `macos-15-intel`, `ubuntu-24.04-arm` and `windows-11-arm`. Any other runner is refused. |
| `race` | boolean | `false` | `-race`, except on `windows-11-arm`, which has no race detector. Refused with `task`. |
| `macos-max-parallel` | number, 1 or more | `2` | At most this many macOS runners at once in one hunt ([macOS runners](#macos-runners)). `0` is refused. |
| `minutes` | whole number, 4 to 10 | `10` | Each hunt job's `timeout-minutes`. `go test -timeout` is 3 minutes less. |
| `packages` | space-separated `./` paths | empty: every package | The packages to run the tests in, as go-lib.yml's `CI_PKGS`. |
| `tags` | comma-separated tags | empty | `go test -tags`. Refused with `task`. |
| `modules` | JSON list | `["."]` | Module folders, as in go-lib.yml. With `task`, any other list is refused. |
| `every-package` | boolean | `false` | `true` is red on a package of the events with no passing test: one with no test files, or whose tests none ran. `false` suits a `-run` pattern, which few packages match. |
| `sha` | full commit sha | empty: the event's commit | The commit to hunt at. |
| `fetch-depth` | number of commits, `0` for all | `1` | As go-lib.yml's. |
| `prepare`, `cleanup` | path | empty | As go-lib.yml's. Each must be a file of the repository. |
| `cache` | `read` or `off` | `read` | As go-lib.yml's. A hunt never writes the cache. |
| `target-repository`, `target-ref` | string | empty | The canary's: another repository's tree. Refused outside birdtable/ci. |

## Outputs

| Output | Value |
|---|---|
| `tests` | The `go test -run` pattern the hunt ran; empty when there was no test to hunt, or a `task` ran. |
| `gate` | `success` or `failure`, the joined result. |
| `ci-sha` | The commit of birdtable/ci the run used. |

## Jobs

| Job | Runs when | What it does |
|---|---|---|
| `plan` | always | Checks the settings, runs `find-task` when it is set, and writes the hunt's jobs. 10 minutes. |
| `hunt <runner> <shard>` | the plan named tests, or `task` is set | Go, the cache (read), `prepare`, `go test -count <count> -run <tests>` or the `task` through go-lib's `test.sh`, test-counts (a package with none of the tests is red only with `every-package`), and `cleanup`. `minutes` minutes. |
| `hunt-macos <runner> <shard>` | the same, and a macOS system | The macOS rows of `hunt`, with its steps word for word, at most `macos-max-parallel` at once ([macOS runners](#macos-runners)). |
| `gate` | always | Red when `plan` was not green, or when it planned jobs that were not all green, a skipped one included. Green when every hunt job was, or when no test was named. |

A hunt holds some output back in a repository that is neither private nor internal: [go-lib.md](go-lib.md#what-a-hunt-shows).

## Failure messages

| Message | Why | What to do |
|---|---|---|
| `go-flake-hunt: refused: count is not a whole number from 1 to 1000` · `shards is not a whole number from 1 to 10` · `minutes is not a whole number from 4 to 10: a hunt job has 10 minutes at most` · `race is not true or false` · `tags is not a comma-separated list of build tags` · `sha is not a full commit sha` | the setting | Fix the setting. Split a longer hunt into more shards. |
| `go-flake-hunt: refused: systems is not a JSON list of runner labels` · `systems is empty` · `systems names <runner>, which is not a runner the standard uses: …` · `systems names a runner twice` · `systems × shards is <n> jobs; a hunt has 20 at most` | the runners | Name runners of the list, each once, and fewer shards. |
| `go-flake-hunt: refused: packages names <p>, which is not …` · `prepare <path> is not a file of the repository` · `cleanup <path> is not a file of the repository` | a path outside the repository | Name a path inside it. |
| `go-flake-hunt: refused: test and find-task are both set: name the tests one way` · `test is more than one line: it is one go test -run pattern` · `test is over 500 characters` | the tests | Set one, as one line. |
| `go-flake-hunt: refused: find-task is not a task's name` · `find-task: no task runner: …` · `find-task <task> failed: its output is above` · `find-task <task> printed '<line>', which is not a test's name: …` · `find-task <task> printed over 100 tests; a hunt takes 100 at most` | the task | Fix the task so it prints only test names, one per line, and at most 100. |
| `go-flake-hunt: refused: test and task are both set: name the tests one way` · `find-task and task are both set: …` · `task is not a task's name` | the task | Set one of the three, a task by its plain name. |
| `go-flake-hunt: refused: race is set with task: …` · `tags is set with task: …` · `count is <n> with task: …` · `modules is <list> with task: …` | the task runs `go test` itself, so the setting would reach no test | Take the setting out, and set it in the task. For more runs, raise `shards`. |
| `unit: task <task>: no task runner: …` | a hunt job found no `task` | Pin it in `tools.lock` or `tools/task.mod`. |
| `go-flake-hunt: refused: target-repository is only for birdtable/ci's own canary` | a library set the canary's inputs | Leave them empty. |
| `gate: plan: <result>, so no hunt ran` · `gate: hunt: <result>: the failing jobs above name each test and system` | the joined result | Read the red job. A test that fails here and passes on a pull request is the flake. |

## The workflow's own rules

`go-lib/rules.sh` reads go-flake-hunt.yml by go-lib.yml's rules ([go-lib.md](go-lib.md#the-workflows-own-rules)),
with these differences:

- `permissions` is `contents: read`, and nothing else, as in go-lib.yml;
- the planner is `plan`: `hunt` runs only when `plan` is green and its run object names `hunt`,
  and `gate` needs `plan` and `hunt`;
- `hunt` runs test.sh, so its `timeout-minutes` is `matrix.minutes`; every other job's is a
  whole number of at most 10;
- the file's first lines point to this page.

## Tests

`bash tests/run.sh flake-hunt`, in standard-test's go-preset-scripts job:

- **plan:** the jobs, race off on `windows-11-arm`, and each refused setting;
- **find:** `find-task`, including empty output as a green plan of no job;
- **many:** `find-task`'s cap: 100 names is one plan, a name printed twice counts once, and 101 is refused;
- **task-plan, task-one-way, task-name, task-race, task-tags, task-count, task-modules:** `task` plans its jobs,
  on macOS and Windows too, and each setting refused with it;
- **task-events:** a task's events through test.sh and test-counts, `every-package` true and false, and both
  hunt jobs handing the two on;
- **same-plan:** a pattern's plan, word for word as before `task`;
- **gate:** the gate's result for each plan and hunt result;
- **rules:** the workflow's rules.

## macOS runners

An organization has few macOS runners (five on the hosted plan). `strategy.max-parallel` bounds one job, so
the plan splits the hunt's jobs by system (its outputs `hunt-by-os`, with `macos` and `other`, and
`max-parallel`): the macOS rows run in `hunt-macos`, at most `macos-max-parallel` (default `2`) at once, and
the others run in `hunt`, uncapped. A hunt of 5 shards on `macos-latest` takes 2 runners at a time, so it
takes longer. Each job runs only when it has rows. `gate` needs both, and is red when a job the plan ran
was not green. `go-lib/rules.sh` holds the two jobs' `if:` and `needs`; check names are `hunt <runner> <shard>`.
