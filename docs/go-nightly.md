# go-nightly.yml: the nightly workflow for Go libraries

`.github/workflows/go-nightly.yml` is the go-lib preset's nightly (SPEC.md, section 3, "Nightly"). A
library's own `nightly.yml` calls it on a schedule. It finds what is slow, rare or specific to one
system, so it runs the whole tree every night main has moved:

- the unit tests on Linux, and an OS leg on every other runner of `os-pr` and `os-extra`;
- race over every package;
- go test's shuffle, each test `count` times (1 to 3);
- each fuzz target for `fuzztime`;
- the live tests.

The vulnerability scan runs every night, moved or not. The nightly writes the cache, from one job.
It reports nothing itself: the caller's report job runs [nightly-report](nightly-report.md) with its
own token.

```
  caller's nightly.yml (schedule) ──► go-nightly.yml
     changes ─ moved? ─┬─ moved:   unit · os-leg · os-report · race · live · fuzz · deps · cache-write
                       └─ unmoved or scan-only: deps alone (the vulnerability scan)
     gate ◄── every job above ── proof-tree (empty when unmoved)
  caller's nightly-verdict job ── proof: true ──► proved-tree-<tree>
  caller's report job ─── actions/nightly-report ──► the standing issue · the keeper
```

## Contents

- [A caller](#a-caller)
- [When main has not moved](#when-main-has-not-moved)
- [A module that needs cgo](#a-module-that-needs-cgo)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [What the fuzz job shows](#what-the-fuzz-job-shows)
- [The Intel legs](#the-intel-legs)
- [The cache](#the-cache)
- [Failure messages](#failure-messages)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

```yaml caller=tests/docs/callers/go-nightly.yml
# .github/workflows/nightly.yml: the go-lib preset's nightly.
# What each job does and every setting: birdtable/ci docs/go-nightly.md
name: nightly
on:
  schedule:
    - cron: '17 3 * * *'
  workflow_dispatch:
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('nightly-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('nightly-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('nightly-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('nightly-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('nightly-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('nightly-ci-full-{0}', github.ref)
    || format('nightly-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
  actions: read
jobs:
  nightly:
    uses: birdtable/ci/.github/workflows/go-nightly.yml@main
  nightly-verdict:
    if: always()
    needs: nightly
    runs-on: ubuntu-latest
    steps:
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
          proof: true
  report:
    if: always()
    needs: nightly
    runs-on: ubuntu-latest
    permissions:
      issues: write
      actions: write
    steps:
      - uses: birdtable/ci/actions/nightly-report@main
        with:
          result: ${{ needs.nightly.result }}
          moved: ${{ needs.nightly.outputs.moved }}
          unused-skips: ${{ needs.nightly.outputs.unused-skips }}
          vuln: ${{ needs.nightly.outputs.vuln }}
```

The job is `nightly-verdict` and never `verdict`: `verdict` is the required check of a pull request, which
the test caller reports, and GitHub knows a check by its name alone, so a skipped job of that name here
could stand for it ([own-ci.md](own-ci.md#one-file-reports-each-required-check)). Its `proof: true` uploads `proved-tree-<tree>` once
every job it needs is green, and [tree-proof](tree-proof.md) takes that run as a release's proof
(source `nightly`). Only the report job writes, with the caller's own token.

## When main has not moved

`go-lib/moved.sh` answers `moved` first, in the changes job. With [`scan-only`](#the-scan-alone) the
answer is no. Otherwise a night is unmoved when an earlier run
matches all of these:

- it is a run of the same workflow file;
- it ran on a schedule or a dispatch, on main;
- it ran this repository's own code, at this same commit;
- its unit jobs finished, green or red.

That run tested this commit already. An unmoved night runs deps alone (with the Intel legs, when it is
their [day](#the-intel-legs)), so the vulnerability scan
still runs every day. It names no proof tree. Its green says nothing of the tree, so the caller's
report passes `moved` to nightly-report, which writes nothing on the standing issue for it: a red
night's issue stays open until a night tests a moved main.

Anything else is moved:

- no such run;
- a run cancelled before its tests ended;
- an answer from GitHub that cannot be read;
- a list of an earlier run's jobs that is not surely whole, though a unit job is on it.

A question GitHub fails to answer runs the night rather than skipping it. A dispatch, the canary
(`target-repository`) and `only-if-moved: false` always run in full. Only the newest seven earlier
runs at the commit are read, so an unmoved main is tested again about once a week. Their jobs are read
30 a page and 300 at most, as a release's are ([A run's jobs](tree-proof.md#a-runs-jobs)).

### The scan alone

A caller's `scan-only: true` asks for the vulnerability scan and nothing else, such as from a dispatch
input of its own. That input has to reach the same calling job, `nightly`, or a release does not read
its `deps`. `moved.sh` answers `moved=false` before every other question, on any event, and its
line says it is scan-only. The rest is an unmoved night: `deps` and its legs run, for every system of
`vuln-goos`, `gate` judges those, and the run names no proof tree (the `gate` job's log says that
main has not moved). It runs no unit job, so the next night at the same commit does not count it as a
test and runs in full. It does take one of the seven earlier runs that night reads, and one of the
seven a release's `os-proof` reads at a tag's tree. An empty value is
`false`, so a schedule may pass a dispatch input that is not set; anything but `true` or `false` is red.

## Inputs

Every go-lib.yml setting of the same name means the same ([go-lib.md](go-lib.md#inputs)). These
differ or are the nightly's own:

| Input | Type | Default | Notes |
|---|---|---|---|
| `os-pr` | JSON list | `["ubuntu-latest", "windows-latest"]` | The pull request's runners; the night runs these and `os-extra`. |
| `os-extra` | JSON list | `["macos-latest", "macos-15-intel", "ubuntu-24.04-arm", "windows-11-arm"]` | The night's other runners. An Intel macOS runner's legs are report-only (`os-report`) and run [once a week](#the-intel-legs). |
| `split` | JSON object | `''` | As go-lib.yml's ([split](go-lib.md#split-a-systems-legs-on-a-basis)), over the night's runners. |
| `fuzztime` | Go duration or `off` | `1m` | How long each fuzz target runs. `off` runs no fuzz. |
| `fuzz-minutes` | whole number, 10 to 180 | `60` | The `fuzz` job's limit in minutes, set-up included. No target starts that would end past it. Raise it when the summary names targets not reached. |
| `only-if-moved` | `true` or `false` | `true` | `false` runs every night in full. |
| `scan-only` | `true` or `false` | `false` | `true` runs [the scan alone](#the-scan-alone). |
| `race` | `linux` and the rest | `linux` | Race runs over every package, not the race parts. |
| `test-timeout` | Go duration | `30m` | Per test binary. |
| `cache` | `read` or `off` | `read` | The test jobs' cache; cache-write writes regardless. |
| `cgo` | `true` or `false` | `false` | A library with cgo code. Every job that sets up Go sets `CGO_ENABLED=1` for its later steps, and a Windows runner with no gcc gets MinGW (the image's, or 14.2.0 installed) on PATH, while a Windows arm64 runner is red with one line; the same setting as go-lib.yml's, passed to setup-go-lib's `cgo` input. `false` changes nothing. | `cgo: true` |
| `system-packages` | Debian package names, one a line or separated by spaces, each `name` or `name=version` | empty: none | As go-lib.yml's: every Go job's Linux leg installs them before it sets up Go, such as the GTK and WebKitGTK headers a Wails library builds against; passed to setup-go-lib's `system-packages` input. Name the same packages here as in your go-lib.yml call: their versions are in the Linux cache key, so with another list every Linux job of that call starts cold, in every run. Empty changes nothing. | `system-packages: libgtk-3-dev libwebkit2gtk-4.1-dev` |
| `tools-bin` | a folder of the repository, or empty | empty: none | As go-lib.yml's. cache-write runs the caller's `prepare` and then writes the folder, as `prepare` leaves it, as the shared tools' entry that a pull request's jobs read. |
| `tools-key-files` | plain files of the repository, or empty | empty: the lock alone | As go-lib.yml's: the files whose content joins the lock in the entry's key. |
| `target-repository`, `target-ref` | string | empty | The canary's: another repository's tree, run as a dispatch. |
| `domains-file` | path | `.github/ci/domains.txt` | As go-lib.yml's. |
| `race-file`, `live-paths` | path, JSON list | empty | As go-lib.yml's. |
| `modules` | JSON list | `["."]` | Module folders, as in go-lib.yml. |
| `modules-from` | a path: `go.work`, a file, or a glob | empty | The module folders read from the checked-out commit, as in go-lib.yml's [`modules-from`](go-lib.md#inputs), by the same script: `modules-from: 'plugins/*/go.mod'`. Resolved once, in `changes`; set with `modules` it is refused. |
| `no-test-packages` | JSON list | empty | As go-lib.yml's. |
| `allowed-skips` | JSON list | empty: every skip is red | As go-lib.yml's. |
| `vuln-goos` | JSON list | empty | As go-lib.yml's: govulncheck once for each listed system. |
| `extra-checks` | JSON list | `[]` | As go-lib.yml's ([go-lib.md](go-lib.md#extra-checks)): the repository's own tasks, each its own job on a night that ran. An entry may set `repeat`, a whole number from 1 to 10: the task runs that many times on each system, each its own job named `extra-check <task> #n <runner>`, its check held to the entry's timeout; go-lib.yml and go-release-proof.yml refuse it. A system an entry names is a label GitHub hosts, as in go-lib.yml, or a runner of `os-pr` or `os-extra`. A night is the whole tree, so an entry's `paths` do not narrow it. A `timeout` is the check's own, a whole number of minutes from 1 to 60 here, the night's budget (go-lib.yml's stays 10, the pull request's), and its job has 10 more for the set-up; GitHub ends a job on `ubuntu-slim` at 15 whatever is set, so a check still running there then is cut, and red. Refused otherwise as in go-lib.yml, naming the setting. |
| `task` | string | empty | As go-lib.yml's: a Taskfile target, or each job runs `go test -json` itself. |
| `prepare`, `cleanup` | path | empty | As go-lib.yml's. |
| `node-version`, `node-version-file` | a Node release; a path | empty | As go-lib.yml's ([go-lib.md](go-lib.md#node-before-prepare)): the Node each job that runs `prepare` sets up first, with npm's cache read. One or neither. The nightly never saves npm's cache. |
| `leg-script` | JSON object: runner -> path to a script in the caller's repository | empty | As go-lib.yml's ([go-lib.md](go-lib.md#inputs)), over a night's runners: a runner of `os-pr` or `os-extra` with a gating leg (not the Linux one, nor an Intel macOS one, whose legs are report-only). The script runs in the first of that runner's legs, in the macOS chain too, after the suite and its counts are green. A library's own step on one system, such as go-sql's DuckDB cgo test on macOS, runs nightly again. Refused otherwise as in go-lib.yml, naming the setting. |
| `fetch-depth` | number of commits, `0` for all | `1` | As go-lib.yml's: a library whose tests read history or tags sets `0`, for each checkout of the caller. |
| `deadline-scale` | number | `1` | As go-lib.yml's. |
| `count` | `1`, `2` or `3` | `1` | Each test runs this many times in a shuffled order (`go test -shuffle=on -count=N`). `test-timeout` covers all N runs of a package, so raise it with `count`. Not with `task`: a task runs its own tests, so `count` above 1 with a `task` is refused. |
| `intel-day` | `sunday` to `saturday`, or `every` | `sunday` | The day, by the UTC date, whose scheduled night runs the [Intel legs](#the-intel-legs); `every` is each scheduled night of a moved main. Any other word is refused. |
| `intel-now` | boolean | `false` | Runs the Intel legs in this run, whatever the event and the day. A caller wires it to an input of its own dispatch when it wants one. |
| `macos-max-parallel` | number, 1 or more | `2` | At most this many macOS runners in one night at once, across all its jobs, so a night of many domains leaves the organization's other macOS runners to other work ([macOS runners](#macos-runners)). `0` is refused. |
| `live-tags` | comma-separated tags | `live` | As go-lib.yml's. |

A night has no time budget of its own: each job has its limit. A test job's is `test-timeout` plus 5
minutes (on macOS, `test-timeout` times `deadline-scale`, plus 5), and the `fuzz` job's is `fuzz-minutes`.

## A module that needs cgo

govulncheck reads the files a system's build selects, and type-checks them. A module that builds only
with cgo does not type-check with cgo off, and cgo needs that system's own C toolchain. So with
`cgo: true` and `vuln-goos` set, moved or not:

- each listed system is scanned on its own runner (`linux` on `ubuntu-latest`, `darwin` on
  `macos-latest`, `windows` on `windows-latest`), with cgo on, after the same set-up as `deps`: the
  jobs `deps leg <goos>`, of `deps-leg` and, for darwin, `deps-leg-macos` in the
  [macOS chain](#macos-runners). One system's failure cancels no other;
- a `vuln-goos` system but those three is refused, since no runner would scan it;
- `deps` tidies and verifies, scans nothing itself, and is red unless every leg job ended `success`:
  its `vuln` is `success` only then, `vuln-sha` is the commit the legs read, and it uploads the
  [scan's record](#the-scan-across-runs) as before.

A leg reads one build: the one with cgo on, for its runner's own architecture. It does not read a file
built only under `!cgo`, and `darwin` is read as `macos-latest`'s architecture, arm64. No second scan
runs with cgo off: a caller that sets `cgo: true` has said its build is the cgo one.

`deps` needs the leg jobs, and `deps-leg-macos` is the first of the [macOS chain](#macos-runners), so the
scan waits for no other macOS job of the night.

Without `cgo`, or with `vuln-goos` empty, `deps` scans in its own job and no leg runs.

## Outputs

| Output | Value |
|---|---|
| `moved` | `true` when the night ran in full; `false` when main had not moved, or the run was scan-only, and deps ran alone. |
| `vuln` | `success` or `failure`: the vulnerability scan's conclusion; `failure` when it did not run. |
| `vuln-sha` | The commit the scan read; empty when it did not run. |
| `os` | The runners the night tested on, as a JSON list. |
| `gate` | `success` or `failure`, the joined result. |
| `ci-sha` | The commit of birdtable/ci the run used. |
| `proof-tree` | The tree a green night over a moved main proved, for the verdict action; empty otherwise. A night whose `os` holds no macOS runner whose legs `gate` reads proves no tree: a `macos-` or `xcode-` label that is not an Intel one, whose legs are report-only. This preset has no `macos` input, so a night cannot say that a library is never tested on macOS: such a caller's proof comes from its go-lib run. |
| `unused-skips` | The `allowed-skips` entries a green full night saw no leg skip, though their package passed on their system, as a JSON list of `{package, test, system}`. [nightly-report](nightly-report.md) names each, so its owner removes it. Empty when `allowed-skips` is. An `os-report` leg is not counted. |

## Jobs

| Job | Runs when | What it does |
|---|---|---|
| `changes` | always | Settings, `moved`, the night's runners (`os-pr` and `os-extra`), `prepare` when set (its Node first, when named), the changes action over the whole tree, and the plan. |
| `unit`, `os-leg`, `os-report` | moved | As in go-lib.yml, with every package counted (`every-package`). `os-report` holds an Intel macOS runner's legs and never fails the night; it is the last of the [macOS chain](#macos-runners). |
| `race` | moved | Race over every package. |
| `deps-leg-macos`, `cache-write-macos`, `os-leg-macos`, `race-macos`, `extra-check-macos` | as their source, and it has a macOS row | The macOS rows of `cache-write`, `os-leg`, `race` and `extra-check`, with their steps word for word, in the macOS chain with `os-report`: one job after another, each at most `macos-max-parallel` at once ([macOS runners](#macos-runners)). Check names are their source's. |
| `parts` | moved, and a domain has `parts=N` | As go-lib.yml's: a domain a `domains-file` line gives `parts=N` runs in N jobs on each of its unit, os-leg and race jobs, and this job checks that between them they ran every test once ([go-lib.md](go-lib.md#parts-a-domain-in-n-jobs)). With `count`, a test that ran N times in its part counts once. It checks a system's [split](go-lib.md#split-a-systems-legs-on-a-basis) jobs as one, and on a green night of main by schedule or dispatch keeps each runner's test time a package for split's `time` basis. |
| `live` | moved, and live tests exist | The live tests. |
| `extra-check <task> <runner>` | moved, and `extra-checks` names a task | Each task of `extra-checks` on each of its systems, as in go-lib.yml (the checkout, Go and tools, the cache read, `prepare`, the task under the entry's `timeout`, `cleanup`). An unmoved main runs none. |
| `fuzz` | moved, and `fuzztime` is not `off` | Each `Fuzz<Name>` target of each module, alone, for `fuzztime`, on Linux. What it shows and uploads goes by the repository's visibility and owner ([what the fuzz job shows](#what-the-fuzz-job-shows)). Targets the job's limit, `fuzz-minutes`, would cut are named in the summary, not red. |
| `deps leg <goos>` | every night, with `cgo: true` and `vuln-goos` | govulncheck of each module for one system, on its runner, with cgo on ([a module that needs cgo](#a-module-that-needs-cgo)). |
| `deps` | every night | Checksums, tidiness and govulncheck of each module, once for each system of `vuln-goos` (with `cgo: true`, by joining the legs' results); outputs `vuln` and `vuln-sha`. |
| `cache-write` | moved | Warms and writes the cache entry each pull request's test job reads ([the cache](#the-cache)). |
| `gate` | always | `actions/verdict` over every job above (and `extra-check`, which an unmoved night skips); then, when it is green and `allowed-skips` is set, joins the legs' records into `unused-skips`. Last, when all of that is green, it names `proof-tree` if main moved: it checks out the caller for the tree's id and runs none of its files. |

## What the fuzz job shows

It goes by `github.event.repository.visibility`, the visibility of the repository the run is in. No input
changes it.

| | `private` or `internal` | anything else, empty too |
|---|---|---|
| go test's output, stdout and stderr | all of it, as it comes | once the target ends, the lines that are, whole, of a form below |
| the red line | names the target and the folder go test wrote the input to | names the target, and says whether go test saved an input |
| the artifact `fuzz-inputs` | the modules' `testdata/fuzz` folders, on a red | none |
| the artifact `fuzz-inputs-sealed-<check run id>` | none | in a public repository of birdtable's, on a red of a target: [the sealed inputs](#the-sealed-inputs); in any other, none |

The forms, `<pkg>` being the target's own package:

- `fuzz: elapsed: <time>, ` and the counts go test gives with it (baseline coverage, seed corpus, execs, new
  interesting), or `minimizing`;
- `ok`, `<pkg>` and the seconds, with `[no tests to run]` or `[no fuzz tests to fuzz]` or neither;
- `FAIL`, `<pkg>` and the seconds, `[build failed]` or `[setup failed]`;
- `FAIL` or `PASS` alone;
- `testing: warning: no tests to run` and `testing: warning: no fuzz tests to fuzz`.

In both, a target is red by go test's own exit status, and what `go list` prints is shown. `go-lib/fuzz.sh`
holds the forms, as Go 1.27.5 prints them: a line another Go words differently is not shown.

### The sealed inputs

When a target fails in a public repository that birdtable owns, the job uploads one file, `fuzz-inputs.age`, as
the artifact `fuzz-inputs-sealed-<check run id>`, kept 14 days. It is encrypted with [age](https://age-encryption.org)
to the public key in `go-lib/fuzz-recipient.txt`, and has the same size, 8392353 bytes, whether go test saved an
input or not. The holder of the private key opens it. The log gains the two steps' own lines: their settings, among
them how many targets failed, what the upload prints, and one line that says the file was made. None tells more of
an input than the failing target's own lines do.

Inside is a tar, filled with zeros to 8388608 bytes:

- `manifest.json`: `repository` and `commit`, the ones fuzzed, and `inputs`, a list. Each entry has a failing
  target's `package` and `target`, and a `state`: `saved`, with go test's `name` for the input and the `file` it is
  here; `too large`, with its `name`, for an input that did not fit and is left out whole; or `no input`;
- `0001.input`, `0002.input` and so on: each saved input, whole. Only regular files that go test added to the
  target's own `testdata/fuzz` folder while it ran are taken.

`go-lib/fuzz-seal.sh` makes the file, with age 1.4.0 at a sha256 the script holds. If any part fails, nothing is
uploaded and the script prints one line, always the same.

`go-lib/rules.sh` holds the script whole, by its sha256. After a change to the script, its comments too, read the
change for what it does with the key and the inputs, then compute the sum again and put it in `seal_sum` there:

    sha256sum go-lib/fuzz-seal.sh

On macOS it is `shasum -a 256`.

A repository of another owner gets no such file, and the same log: the step runs only for the owner whose number is
in the workflow, and no input, secret or variable names another owner or key. A fork of this repository can put its
own owner's number in `go-nightly.yml` and in `go-lib/rules.sh`, and its own key, of the kind `age1tagpq1`, in
`go-lib/fuzz-recipient.txt`.

## macOS runners

An organization has few macOS runners (five on the hosted plan), and a night of many domains has a macOS
job for each domain on each macOS runner. `macos-max-parallel` (default `2`) is the most macOS runners one
night holds at once, across all its jobs. The rest wait their turn, and the organization's other macOS
runners stay free for other work. A night with many macOS jobs takes longer.

`strategy.max-parallel` bounds one job, so the night runs its macOS rows in a chain of jobs, one job after
another, each capped at `macos-max-parallel` (`os-report` at 1, whatever that says):

1. `deps-leg-macos`
2. `cache-write-macos`
3. `os-leg-macos`
4. `race-macos`
5. `extra-check-macos`
6. `os-report` (Intel macOS)

Each job needs the one before it and runs when that one failed or was skipped, unless the night is
cancelled. So no two macOS jobs run at once, and one night holds at most `macos-max-parallel` macOS
runners.

- **The split:** the plan splits the rows of os-leg, race, extra-check and cache-write by system (its
  outputs `legs-by-os`, `race-by-os`, `extra-by-os` and `cache-by-os`). The Linux and Windows rows stay in
  `os-leg`, `race`, `extra-check` and `cache-write`, uncapped and unchained, as before. A macOS row is
  one whose label starts with `macos-`, or with `xcode-`, which GitHub hosts on macOS too. The cgo scan's
  legs split the same way (`vuln-by-os`): `deps-leg` and `deps-leg-macos`.
- **The copies:** each `-macos` job runs its source's steps word for word, with its name, so the check
  names are unchanged. `go-lib/rules.sh` holds the copies equal, the chain's order, `needs`, `if:` and
  cap, and refuses a job outside the chain that reads a list with macOS rows whole.
- **Who checks what:** `gate` judges the chain's jobs as it judged their sources. `parts` checks
  `os-leg-macos` and `race-macos` with the rest.

## The Intel legs

An Intel macOS runner's legs (`os-report`) are reports: they never fail the night, and `gate` does not read
them. They take the organization's Macs for long, so they don't run every night.

- **A schedule** runs them on one day of the week, `intel-day` (`sunday`), by the UTC date when `changes`
  runs. On that day they run whether main has moved or not, since a library whose main moved and was
  tested on another day would be unmoved on theirs; `scan-only` still runs none. The output `moved` and all
  else about an unmoved night stay as they are. With `intel-day: every` an unmoved main runs none on a
  schedule, since the day comes again the next night.
- **A dispatch, the canary's call and any other event** run none, unless `intel-now` is true.
- **One Mac at a time:** `os-report` has `max-parallel: 1`.
- **On the other runs** the Intel runners are out of the output `os`, which says what the run tested on, and
  the `changes` job's summary says which legs were left out and which day they run. Under `race: all` an
  Intel runner stays: it has `race` legs, which `gate` reads, and those run on every night main has moved.

A night whose only macOS runner is an Intel one tests no macOS on the other six days. Nothing turns red:
such a night proves no tree on any day, and `unused-skips` counts no `os-report` leg.

**What it costs:** a break on Intel Macs alone can stay unseen for up to a week.

## The cache

`cache-write` is the one job in the preset that writes the Go cache; the shared tools' Linux entry alone may be written before it, by [go-tools.yml](go-tools.md) on a push. For each pull request job's entry
(unit on Linux, an OS leg on each `os-pr` runner, race), it builds and compiles the tests with
`-run '^$'`, with `-race` for race, then runs `setup-go-lib/save`. Save writes only from main's own
commit, by schedule or dispatch ([setup-go-lib.md](setup-go-lib.md)), so the canary's call and any
other event save nothing, but for a push to main, on which it writes the shared tools' entry. So call
go-nightly.yml by schedule and dispatch, not from a push: with `tools-bin` set, `cache-write` would write
that entry from a job that has also built every package. [go-tools.yml](go-tools.md) is the one for a push.

An entry is found by its scope, which is the job's id when the setup step names none. So `os-leg` and
`os-leg-macos` both name `scope: os-leg`, and `race` and `race-macos` both name `scope: race`: a macOS copy
has another job id than its source, and by that id it finds nothing. `go-lib/rules.sh` is red when a job asks
for a scope that `cache-write` does not write.

These jobs of go-nightly.yml start cold, and the rule lists them by name (go-lib.yml has a list of its own,
[there](go-lib.md#the-cache)): `changes`, `live`, `fuzz`, `deps-leg`,
`deps-leg-macos`, `deps` and `os-report`. No job writes an entry for them.

**Why the Intel leg (`os-report`) starts cold:** its entry would need a warming job on an Intel Mac every
night, and the logs do not show that it saves more Mac time than that job takes. Read on go-files, December 2026:

| What | macos-latest | macos-26-intel |
|---|---|---|
| build every package and its tests, no entry | 31 s | 138 s at most (another build ran beside it) |
| the same, with the entry | 18 s | not measured: no job has written one |
| the whole warming job, with the entry | 39 s | not measured |

On macos-latest the entry saves a leg 13 s of building and its warming job takes 39 s; there a pull request's
legs read the entry too, and no pull request read so far has an Intel leg. The slowest build of that Intel leg,
a tool one of its tests builds (449 s), would not be in the entry: `cache-write` builds the packages and their
tests, not what a test builds as it runs.

The `parts` job writes one more entry, `go-lib-times-v1-<run>-<attempt>`: each runner's test time a package, summed over its parts, from main's own commit by schedule or dispatch when the check passed. It is kept a runner: a runner whose every unit and os-leg job passed gets this run's times, whatever the other systems, race, fuzz and the extra checks did; any other keeps the times of main's last entry, which `parts` restores first, or is not in the entry when that has none. Each unit and os-leg job writes its own state into its record as its last step, and a job with no parts uploads a record only when it did not pass, or on a re-run. Not seen: a job with no parts that ended before go-lib was checked out, or whose record could not be uploaded; its runner's times are then taken from its other jobs. The save runs when a time of this run went into the entry (the check's output `times`: `hashFiles` sees no file in the runner's temp folder), so a run in which no runner passed saves nothing. It is not setup-go-lib's key, so no test job reads it; the `changes` job of go-lib.yml and of this workflow reads the newest for [split](go-lib.md#split-a-systems-legs-on-a-basis)'s `time` basis. On the same terms, with the output `tests`, it writes `go-lib-test-times-v1-<run>-<attempt>`: each runner's seconds of every top-level test of 1 s and more, its parallel subtests' included, a package, and the sum of the shorter ones, by which `time` deals the tests of a package it cuts. A test that two domains ran has the mean. `go-lib/rules.sh` holds every other save to `cache-write`.

## Failure messages

go-lib.yml's messages hold ([go-lib.md](go-lib.md#failure-messages-and-what-to-do-about-each)). The
nightly adds:

| Message | Why | What to do |
|---|---|---|
| `go-lib: refused: only-if-moved is not true or false` | the setting | Pass `true` or `false`. |
| `go-lib: refused: scan-only is not one of true false` | the setting | Pass `true` or `false`. |
| `go-lib: refused: fuzztime is not off or a Go duration of h, m and s, such as 1m` | the setting | Pass `off` or a duration. |
| `go-lib: refused: fuzz-minutes is '<n>', which is not a whole number from 10 to 180` | the setting | Pass a whole number from 10 to 180. |
| `go-nightly: count is '<n>', which is not 1, 2 or 3` | the setting | Pass `1`, `2` or `3`. |
| `go-nightly: count is <n> and task is set: count needs go-lib's own go test, …` | `count` above 1 with a `task`, which runs its own tests | Leave `count` at 1, or drop `task`. |
| `fuzz: <pkg> <Name> failed: the input is above, and go test wrote it to <pkg>'s testdata/fuzz/<Name>` | a fuzz target failed, in a private or internal repository | Download `fuzz-inputs`, add the input to the package's `testdata/fuzz`, fix the code. |
| `fuzz: <pkg> <Name> failed: an input was saved; go test's other output is not shown` | a fuzz target failed on an input go test found, in any other repository | Run the target in a checkout: `go test -run '^$' -fuzz '^<Name>$' -fuzztime <time> <pkg>`, with a longer time than the night's if it stays green. It prints the failure and writes the input to the package's `testdata/fuzz/<Name>`. Fix the code, and add the input with the fix. |
| `fuzz: <pkg> <Name> failed: no input was saved; go test's other output is not shown` | the same, and go test wrote no input: the package does not build, a seed or an input already in `testdata/fuzz` fails, or the run itself failed | Run `go test -run '^<Name>$' <pkg>` in a checkout, which builds the package and runs the seeds; if it is green, run the target as above. |
| `fuzz: the inputs could not be sealed, and none is uploaded` | in a public repository of birdtable's, a target failed and [the sealed file](#the-sealed-inputs) was not made: age could not be fetched, or a check of the script failed | Run the target in a checkout, as for the target's own line above. Run the job again if the fetch may have failed; report it if it stays. |
| `fuzz: no forms` | in a repository that is not private or internal, the script could not make the forms it shows lines by, so it stopped before the target | Run the job again; report it if it stays. |
| `fuzz: module <m>: go list failed, as above` | the module does not list | Read the log above. |
| `deps: govulncheck: module <m>: the findings are above` · `… GOOS=<goos>: the findings are above` | a known vulnerability is reachable | Update the dependency, or the Go version. |
| `deps: govulncheck: the leg job <job> (<systems>) ended <result>, not success` · `… ended with no result, …` | a leg of the cgo scan failed, was cancelled or did not run | Read that job's log; run the night again if it was cancelled. |
| `deps: govulncheck: the leg for <goos> runs on a '<goos>' runner, so nothing was scanned` | the leg's runner is another system | Report it: go-lib picks the legs' runners. |
| `go-lib: refused: vuln-goos names '<goos>', and with cgo: true …` | no runner scans that system | Drop it from `vuln-goos`. |
| `moved: ...` | not a failure: why the night ran or did not | Nothing. `GitHub did not list run <id>'s jobs, page <n>` or `run <id>'s jobs cannot be judged` on every night: an unmoved main is tested each time; report it. |

## The workflow's own rules

`go-lib/rules.sh` reads go-nightly.yml by go-lib.yml's rules ([go-lib.md](go-lib.md#the-workflows-own-rules)),
with these differences:

- `permissions` holds `contents: read` and `actions: read`, and nothing else;
- a cache save is allowed in `cache-write` and `cache-write-macos`, which must save with `setup-go-lib/save`,
  and in `parts`, whose two saves keep the test times, each under its own key and on a passed check of main's
  own commit ([The cache](#the-cache));
- each unit and os-leg job writes its state into its record, and uploads it, as its last steps before the
  API calls' report, which decides whose times those saves take;
- a job that reads the cache asks for a scope that `go-lib/plan.sh` gives `cache-write`, or is on the rule's
  list of jobs that start cold ([The cache](#the-cache)). A name on that list whose scope is written, or that
  reads no cache, is red too;
- the `fuzz` job's two steps that seal and upload the failing inputs are held word for word, no other line names their
  script, file or key, the script has the sha256 the rule holds, and `go-lib/fuzz-recipient.txt` is one line, a
  public key of the kind `age1tagpq1` that is not age's own test key ([The sealed inputs](#the-sealed-inputs));
- `gate` needs `changes`, `unit`, `os-leg`, `race`, `live`, `fuzz`, `deps-leg`, `deps` and `cache-write`,
  and the macOS chain's jobs;
- the file's first lines point to this page.

## Tests

### The scan across runs

A run reads only its own calls' outputs. For another run, such as a tag's release, the `deps` job
uploads the artifact `vuln-<sha>`, where `<sha>` is `vuln-sha`, holding two files, `vuln` and
`vuln-sha`, each one line with the output of that name. The artifact's name and files are the
contract; the job's name is not. It is kept 30 days, and uploaded when the scan is red too. A reader
takes it from a run of the library's nightly workflow on main, started by schedule or dispatch, and
holds `vuln` to `success`.

`tests/nightly` holds the nightly's cases, each green on the repository and red under its planted
break: `moved`, `moved-pages`, `moved-page-fails`, `moved-not-whole`, `plan`, `fuzz`, `fuzz-forms`, `fuzz-no-forms`, `fuzz-stderr`, `fuzz-status`, `fuzz-saved`, `fuzz-same-red`, `fuzz-visibility`, `fuzz-upload`, `fuzz-notes`, `fuzz-seal`, `fuzz-seal-room`, `fuzz-seal-fails`, `fuzz-seal-size`, `fuzz-seal-sum`, `fuzz-seal-key`, `fuzz-seal-links`, `fuzz-seal-notes`, `fuzz-seal-unread`, `fuzz-seal-cut-note`, `fuzz-seal-when`, `rules-fuzz-sealed`, `rules-fuzz-script`, `rules-fuzz-key`, `rules-fuzz-test-key`, `settings`, `vuln`, `unmoved-proof`, `rules`, `cache-scopes`, `vuln-record`, `plan-vuln-legs`, `settings-vuln-cgo`, `settings-fuzz-minutes`, `plan-fuzz-minutes`, `rules-proof-in-gate`, `rules-proof-env`, `rules-test-times`, `extra-systems`, `scan-only`, `scan-only-proof`, `scan-only-next`, `scan-only-refused` and `scan-first`:
`bash tests/run.sh nightly`. standard-test runs them, and `tests/fuzz-real.sh`, which runs `go-lib/fuzz.sh` with
Go 1.27.5 on a small module whose targets fail. Its jobs `fuzz-sealed` and `fuzz-sealed-opened` run
`tests/fuzz-sealed-real.sh`: a failing input is sealed and uploaded, and the next job opens the artifact with a key
made for the run, finds the input in it, and finds it neither in the first job's log nor in another artifact. The canary calls go-nightly.yml on go-run's
main ([canary.md](canary.md)).
