# go-lib.yml: the shared workflow for Go libraries

`go-lib.yml` is the pull-request workflow of the `go-lib` preset. A Go library calls it from a thin caller,
sets only what differs from the defaults, and gets the whole pull-request stage: selection, the unit tests
of the reached packages on Linux, Windows and macOS by default, race, static checks, the API check and the rest, joined
into one result.

> **Status: design.** This page is the contract the workflow is built to. Where the workflow and this page
> disagree once it lands, the workflow is wrong.

```
 caller's test.yml                         go-lib.yml (this repository, at main)
 ─────────────────                         ───────────────────────────────────────────────
 on: pull_request, labeled …               changes ─┬─▶ unit <domain> ──▶ os-leg <runner> <domain>
 concurrency: (the caller's)                        ├─▶ race <domain>
 jobs:                                              ├─▶ static <domain>
   ci:  uses: …/go-lib.yml@main ──────────▶         ├─▶ workflow-lint · deps · docs · api
   (extra jobs of its own)                          ├─▶ build-matrix <target> · live
   verdict: needs [ci, …] ◀──────────────── gate ◀──┘
```

## Contents

- [A caller](#a-caller)
- [What it needs from the caller](#what-it-needs-from-the-caller)
- [Settings](#settings)
- [Outputs](#outputs)
- [Jobs, and when each runs](#jobs-and-when-each-runs)
- [The cache](#the-cache)
- [The 10-minute job budget, and how a caller meets it](#the-10-minute-job-budget-and-how-a-caller-meets-it)
- [Variables each job hands to the repository's task](#variables-each-job-hands-to-the-repositorys-task)
- [Failure messages, and what to do about each](#failure-messages-and-what-to-do-about-each)

## A caller

A library with two modules and nothing else particular:

```yaml caller=tests/docs/callers/go-lib.yml
# .github/workflows/test.yml: the go-lib preset, one override.
# What each job does and every setting: birdtable/ci docs/go-lib.md
name: test
on:
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review, labeled]
  workflow_dispatch:
concurrency:
  group: test-${{ github.ref }}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
    with:
      modules: '[".", "tools/gate"]'
  verdict:
    if: always()
    needs: [ci]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
```

A library with a domains file, a set-up script and one job of its own:

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
    with:
      select: domain
      live-paths: |
        live
      prepare: .github/ci/prepare.sh
  contained:                      # the repository's own job, selected like the shared ones
    needs: [ci]
    if: needs.ci.outputs.test == 'true'
    runs-on: ubuntu-latest
    steps: [ … ]
  verdict:
    if: always()
    needs: [ci, contained]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
```

## What it needs from the caller

- **The triggers and the concurrency group.** `go-lib.yml` declares no `concurrency:` of its own: inside a
  called workflow, `github.workflow` is the caller's name, so a group set there could cancel its own caller.
  The caller sets `cancel-in-progress: true` so a newer push cancels the older run.
- **`labeled` among the pull request types,** so adding `ci:full` or `ci:os` starts a run.
- **`permissions: contents: read`.** Nothing more. `go-lib.yml` declares the same, asks for no secret, and
  takes no `contents: write`, `id-token: write` or `packages: write`. Labels are read from the event, not the
  API.
- **A required job of its own,** named `verdict` in these examples (any name the caller likes), that needs
  `ci` and any extra job and runs the `verdict` action. It is the required check, so a repository can add,
  rename or split jobs without editing its ruleset. A caller whose `ci` job has an `if:` passes the same
  condition, negated, as `call-skipped`, so a pull request it skips whole is green
  ([SPEC §3](../SPEC.md#3-the-required-checks)). In a run that proves a tree, the required job uploads
  `proved-tree-<tree>` (`proof: true`), so the caller's own jobs gate the proof too. Inside the call, a final `gate`
  job turns an unexpected skip or a cancellation into a failure; the caller's verdict reads that.
- **The task it runs:** a `ci` target in the repository's Taskfile (or the one `task` names), which tests the
  packages in `CI_PKGS` ([below](#variables-each-job-hands-to-the-repositorys-task)).
- Nothing else. No repository or organisation variable is read, so every setting is in a file a pull request
  can review.

The check names a ruleset requires are the caller's: its required job, and `public-text / public-text` from the
public-text workflow. Jobs inside the call show as `ci / <job>`.

## Settings

Every selection setting of [the `changes` action](selection.md#inputs) is accepted and passed through:
`select`, `select-command`, `os-label`, `domains-file`, `race-file`, `tree-wide`, `whole-tree-checks`, `non-code`, `docs`, `docs-tests`,
`deps`, `live-paths`, `golden-paths`, `e2e-paths`, `build-targets`. These are go-lib.yml's own:

| Setting | Type and allowed values | Default | Who changes it, and why | Example |
|---|---|---|---|---|
| `modules` | JSON list of module folders | `["."]` | A library with more than one Go module: each is tested in its own folder. | `modules: '[".", "tools/gate"]'` |
| `os-pr` | JSON list of runners | `["ubuntu-latest", "windows-latest"]` | A library that adds runners, such as `ubuntu-24.04-arm`, or one with no system-specific code that narrows the list. A default, not a floor: nothing refuses a shorter list. The OS-abstraction libraries (the go-* libraries and hatch) keep the default; see [systems](#which-systems-a-library-runs). | `os-pr: '["ubuntu-latest"]'` |
| `macos` | `always` · `auto` · `label` · `never` | `always` | A library with no system-specific code that wants macOS only when a pull request is labelled `ci:os` sets `label`. Nothing refuses another value. | `macos: label` |
| `race` | `linux` · `all` · `off` | `linux` | `all` runs race on every `os` leg; `off` only for a library whose race run cannot work (say why in a comment). | `race: all` |
| `lint-scope` | `changed` · `all` | `changed` | `all` lints every package of each reached domain, not only new findings in the changed lines. | `lint-scope: all` |
| `api` | boolean | `true` | `false` only before a library's first tag. | `api: false` |
| `task` | string: the Taskfile target the unit job runs | `ci` | A library whose target has another name. | `task: test` |
| `checks-os` | JSON list of runners | `["ubuntu-latest"]` | A library whose static checks must also run on Windows. | `checks-os: '["ubuntu-latest", "windows-latest"]'` |
| `prepare` | path to a script in the caller's repository | empty | A library whose tests need set-up first: accounts, a sysctl, a mounted volume, a web install. It runs before every job that runs the repository's code (unit, os-leg, live and `extra-check`), on each system. | `prepare: .github/ci/prepare.sh` |
| `cleanup` | path to a script | empty | Undoes `prepare` where a runner is reused. | `cleanup: .github/ci/cleanup.sh` |
| `gragas` | `off` · `advisory` · `blocking` | `advisory` | Whether the repository's rule checks fail the run (`blocking`) or only report (`advisory`). | `gragas: blocking` |
| `cache` | `read` · `off` | `read` | A pull request reads the module and build caches and never writes them; the merge to main or the nightly is the only writer. `off` builds cold. See [the cache](#the-cache). | `cache: off` |
| `draft` | `public-text` · `full` | `public-text` | A draft pull request runs nothing but public-text. `full` treats a draft as ready. | |
| `test-timeout` | Go duration | `10m` | The `go test -timeout` of the unit and os-leg jobs. | `test-timeout: 15m` |
| `deadline-scale` | number, 1 or more | `1` | Multiplies `test-timeout` on hosted macOS runners, which are slower, and each such job's `timeout-minutes` with it ([the budget](#the-10-minute-job-budget-and-how-a-caller-meets-it)). A test that runs past the scaled deadline is reported as a deadline failure, not as a test failure. | `deadline-scale: 2` |
| `proof-from-label` | boolean | `false` | `true` lets a green `ci:full` run name its tree as a proof; a release still accepts it only when its `proof-sources` lists `label` ([SPEC §8](../SPEC.md#8-batch-landing-and-the-release-proof)). | |
| `run`, `count`, `hunt-os`, `until` | strings | empty | A flake hunt by dispatch: one test (`run`), many times (`count`), on one system (`hunt-os`), until a date (`until`, `YYYY-MM-DD`, after which the hunt refuses to start). A hunt's verdict is always red, so it is never taken for proof. | |
| `target-repository`, `target-ref` | string | the caller | Only this repository's own canary, which runs a candidate `go-lib.yml` against a library at its main. Refused from any other caller, so no verdict is ever green on another repository's tree. | |

The commit of this repository that runs is written in the caller's `uses:` line: `@main` by default, or
`@<40-hex commit>` for a caller that pins (every feature works the same pinned: [an
example](presets.md#a-caller-pinned-by-commit)). GitHub allows no expression there, so a freeze or a pin
move is always a one-line change to the caller.

### Which systems a library runs

`os-pr` and `macos` are defaults. A caller may narrow them, and nothing refuses it: the narrowing is in its
own file where a review sees it, the `os` line of the reason output prints the list in force, and the
nightly still runs every system. The platform's OS-abstraction libraries, the go-* libraries and hatch,
keep all three systems on every pull request that reaches code: their own required checks hold them there,
and the weekly sweep flags such a library whose caller narrows its list. Any other library sets the list
its code needs.

## Outputs

`go-lib.yml` exposes every output of [`changes`](selection.md#outputs) (`skip`, `full`, `test`, `static`,
`docs`, `deps`, `api`, `checks`, `pkgs`, `domains`, `race-parts`, `os`, `targets`, `live`, `golden`, `e2e`), so an
extra job in the caller is selected the same way as the shared ones, and:

| Output | Type | Meaning |
|---|---|---|
| `gate` | `success` · `failure` | The joined result of every job in the call. |
| `ci-sha` | 40 hex | The commit of this repository the run used. |

## Jobs, and when each runs

Every job checks out this repository at the commit the workflow file was loaded from (`job.workflow_sha`)
and prints it as its first log line, `birdtable/ci at <sha>`. So a workflow and its scripts are always one
version, and a result that changed with no change in the library can be traced to a change here.

| Job | Runs when | What it does | Runner |
|---|---|---|---|
| `public-text` | always, from the caller's own public-text workflow | Private names, secrets and wording in the title, the body and the diff. | Linux |
| `changes` | the pull request is ready (or `draft: full`) | Reads the diff and decides the rest: [selection.md](selection.md). | Linux, under a minute |
| `unit <domain>` | `test`, one job per entry of `domains` | `task <task>` over the domain's reached packages, `go test -json` underneath. A skipped test, or a package with no passing test, is red. | Linux |
| `os-leg <runner> <domain>` | `test`, for each runner of `os` other than Linux | The unit job on that system, over the same packages. On an Intel macOS runner, report-only: printed, never read by `gate`. | Windows, macOS, and any runner added to `os-pr` |
| `race <domain>` | `test`, one job per entry of `race-parts`, unless `race: off` | The same packages under `-race`. | Linux (every `os` leg with `race: all`) |
| `static <domain>` | `static`, one job per entry of `domains` | `gofmt` on the changed files, `go vet` over the domain's reached packages, `golangci-lint` (only new findings with `lint-scope: changed`). When `checks.lint` is true (the lint configuration changed), every domain and whole files, and by itself no unit job. | `checks-os` |
| `workflow-lint` | `full` (a file under `.github/` is tree-wide, so it sets `full`) | `actionlint` and `zizmor` over the workflow files. | Linux |
| `deps` | `deps` | Known vulnerabilities (`govulncheck`), licences, `go mod tidy` and `go mod verify`. | Linux |
| `docs` | `docs` | Links, generated text against its source, and the `docs-tests` packages. | Linux |
| `api` | `api`, and the `api` setting is true | The exported API compared with the last tag. | Linux |
| `build-matrix <target>` | `targets` is not empty | `go vet` and `go build` for each `GOOS/GOARCH`, cross-compiled. | Linux |
| `live` | `live` | The tests that need a real system, after `prepare`. | as `prepare` needs |
| `gate` | always, last | Red when any job failed, was cancelled, or was skipped while `changes` said it should run. | Linux, seconds |

A draft pull request runs `public-text` alone. A pull request whose diff reaches no code runs
`public-text`, and `changes` to say so, and nothing that builds, lints or tests: with only non-code
(`skip=true`), `gate` is green on `changes`' word; with documents, the `docs` job also checks their
links on Linux, and a test runs only when the repository named it in `docs-tests`.

## The cache

The cache is the largest fixed cost a pull request pays that selection cannot shrink. A cold Windows runner
spends 4 to 8 minutes downloading modules and building the standard library and the dependencies before the
first test, and on a small change that step is most of the run.

- **A pull request reads the cache by default** (`cache: read`): the module cache and the build cache, keyed
  by the runner's system, the Go version and `go.sum`, falling back to the newest entry of the same system
  and Go version.
- **A pull request never writes the cache.** The only writer is the `cache-write` job, on the merge to main
  or the nightly, so a pull request cannot poison what the next one reads, and branches do not fill the
  repository's cache quota.
- `cache: off` builds cold, for a library that suspects its cache.

This default is part of the design under review. Until it is confirmed it stays as stated here, and the
`cache-write` job is built so it can be switched off in this repository without changing any caller: it has
no caller setting. `cache` is the only cache setting a caller has, and it is the reader's.

## The 10-minute job budget, and how a caller meets it

Each job in a pull request's run has a budget of 10 minutes. A job over it is split, because the slowest job
is the run's wall-clock. The budget is reported, not enforced: each job prints its time, and one over
budget adds `budget: <job> took <duration> (budget 10m)` to the summary, which the weekly sweep lists. It
does not fail the run.

What stops a job is its `timeout-minutes`: the test timeout, scaled, plus a margin for set-up,
`ceil(test-timeout × deadline-scale) + 5` minutes. With the defaults that is 15 on Linux and Windows, and
`10m × 2 + 5` = 25 on macOS with `deadline-scale: 2`. So one slow test binary reaches its own deadline
first and reports `unit: deadline: …` with the scale it used. `go test -timeout` is per binary, though,
and a domain with more packages than run at once runs its binaries in turns, so a job can run out of
time with no binary past its own deadline. So go-lib.yml also gives `go test` the job's remaining time:
the unit, os-leg and race steps hand the task a deadline two minutes short of `timeout-minutes`
(`CI_JOB_DEADLINE`, an absolute time), and when it passes, go-lib.yml stops `go test` and the step fails
with `unit: deadline: <job> ran out of job time`, naming the packages still running. A job is never
cancelled by its timeout with no reason line.
Jobs that run no tests (`changes`, `static`, the required job) keep a fixed `timeout-minutes` of their
own. Built with go-lib.yml. Fixture `tests/deadline/timeout-minutes`: the rendered jobs of a call with
`test-timeout: 12m` and `deadline-scale: 2` carry 17 on Linux and 29 on macOS. Planted break: the scale
left out of `timeout-minutes`, macOS reads 17 and the fixture goes red. Fixture
`tests/deadline/job-time`: a task that runs past the job deadline with no test past its own fails with
the job-time line. Planted break: the job deadline removed, the step runs on and the fixture goes red.

- **Unit and race** meet it through domains. A domain whose job runs long is split into two lines of the
  domains file, and the two halves run side by side. The `unit` and `race` jobs print their own time in
  the summary, so a domain that grows past the budget is seen.
- **The OS legs** run the same domains, so a split helps every system at once.
- **A repository's own long job** (a UI race suite, one system's whole test) is split by the repository
  into named extra jobs, each under the budget, each joined at the caller's `verdict`. This repository
  does not split a caller's job for it.
- `test-timeout` (`10m` by default) is the per-package deadline inside a job, not the job's budget.

## Variables each job hands to the repository's task

The standard says when and where the task runs, and over which packages. What the task does with them is the
repository's.

| Variable | Values | Meaning |
|---|---|---|
| `CI_STAGE` | `pr` · `batch` · `nightly` · `tag` · `dispatch` | Lets one task behave by stage without reading GitHub's event. |
| `CI_FULL` | `true` · `false` | Whether the whole tree is being run. |
| `CI_PKGS` | space-separated `./path` entries; empty means `./...` | The packages this job tests. |
| `CI_DOMAIN` | a domain name, or empty | This job's domain. |
| `CI_BASE` | 40 hex | The commit the change was read against. |
| `CI_TARGET` | `GOOS/GOARCH`, or empty | The target of a build-matrix job. |
| `CI_TEST_TIMEOUT` | Go duration | `test-timeout`, scaled by `deadline-scale` on macOS. |
| `CI_JOB_DEADLINE` | RFC 3339 time | When the job's time runs out: two minutes short of `timeout-minutes` from the job's start. go-lib.yml stops `go test` at it; a task that runs other long steps may read it too. |

## Failure messages, and what to do about each

Every message starts with the job's name, so a search of the log finds it.

| Message | Cause | What to do |
|---|---|---|
| `go-lib: refused: target-repository is only for birdtable/ci's own canary` | A caller other than this repository set `target-repository` or `target-ref`. | Remove both. A caller tests its own tree. |
| `go-lib: refused: <setting> is not one of <values>` | A setting has a value it does not allow. | Use a listed value. |
| `go-lib: refused: prepare script <path> does not exist` | `prepare` or `cleanup` names a missing file. | Fix the path; it is relative to the repository root. |
| `changes: refused: …` | A selection setting is wrong. | See [selection.md, Failure messages](selection.md#failure-messages). |
| `unit: <package>: no test passed` | A reached package ran no passing test (only skips, or no tests). | Add a test, or, if the package truly has none, a test that asserts that. |
| `unit: <package>: <TestName> was skipped` | A test called `t.Skip`. | A skip on a pull request is red. Make the test run on this system, or move the skip to a build constraint. |
| `unit: deadline: <job> passed <duration> (<test-timeout> × <scale> on <runner>)` | `go test` hit its timeout. | Find the slow test in the log above. If the system is simply slower, raise `deadline-scale`; otherwise fix the test. |
| `unit: deadline: <job> ran out of job time (<minutes>m): <packages still running>` | The job reached its own deadline, two minutes short of `timeout-minutes`, while its packages ran in turns. | Split the domain: its packages together take longer than one job. |
| `static: gofmt: <file>` | A file is not formatted. | `gofmt -w <file>`. |
| `api: <symbol>: <change>` | An exported symbol changed incompatibly since the last tag. | Restore it, or plan the next tag as a major version. |
| `gate: <job> was skipped, but changes said <output>=true` | A job did not run that selection ordered. | A condition in a workflow is wrong; report it here with the run's link. |
| `gate: <job> was cancelled` | A newer push cancelled the run, or a runner was lost. | A newer run is on its way; if not, re-run the job. |
| `gate: hunt: a hunt's verdict is always red` | The run was a flake hunt (`run` set). | Read the hunt's counts in its summary. A hunt never proves a change. |
