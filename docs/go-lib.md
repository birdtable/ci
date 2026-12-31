# go-lib.yml: the shared workflow for Go libraries

`go-lib.yml` is the pull-request workflow of the `go-lib` preset. A Go library calls it from a thin caller,
sets only what differs from the defaults, and gets the whole pull-request stage: selection, the unit tests
of the reached packages on Linux, Windows and macOS by default, race, static checks, the API check and the rest, joined
into one result.

This page is the workflow's contract: where `.github/workflows/go-lib.yml` and this page disagree, the
workflow is wrong. What is not built yet is listed [at the end](#not-built-yet).

```
 caller's test.yml                         go-lib.yml (this repository, at main)
 ─────────────────                         ───────────────────────────────────────────────
 on: pull_request, merge_group, push …     changes ─┬─▶ unit <domain> ──▶ os-leg <runner> <domain>
 concurrency: (the caller's)                        ├─▶ race <domain>
 jobs:                                              ├─▶ static <domain>
   ci:  uses: …/go-lib.yml@main ──────────▶         ├─▶ workflow-lint · leaks · deps · docs · api
   (extra jobs of its own)                          ├─▶ build-matrix <target> · live
   verdict: needs [ci, …] ◀──────────────── gate ◀──┘
```

## Contents

- [A caller](#a-caller)
- [What it needs from the caller](#what-it-needs-from-the-caller)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Jobs, and when each runs](#jobs-and-when-each-runs)
- [The cache](#the-cache)
- [The 10-minute job budget, and how a caller meets it](#the-10-minute-job-budget-and-how-a-caller-meets-it)
- [parts: a domain in N jobs](#parts-a-domain-in-n-jobs)
- [split: a system's legs on a basis](#split-a-systems-legs-on-a-basis)
- [Variables each job hands to the repository's task](#variables-each-job-hands-to-the-repositorys-task)
- [What a hunt shows](#what-a-hunt-shows)
- [Failure messages, and what to do about each](#failure-messages-and-what-to-do-about-each)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)
- [Not built yet](#not-built-yet)

## A caller

A library with two modules and nothing else particular:

```yaml caller=tests/docs/callers/go-lib.yml
# .github/workflows/test.yml: the go-lib preset, one override.
# What each job does and every setting: birdtable/ci docs/go-lib.md
name: test
on:
  pull_request:
    types: [ready_for_review, synchronize]
  merge_group:
  push:
    branches: [main]
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('test-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('test-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('test-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('test-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('test-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('test-ci-full-{0}', github.ref)
    || format('test-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  ci:
    if: ${{ !github.event.repository.private && (github.event_name == 'merge_group' || github.event_name == 'pull_request' && (contains(github.event.pull_request.labels.*.name, 'ci:full') || startsWith(github.head_ref, 'drain-') && github.event.pull_request.draft != true && github.event.action != 'synchronize')) }}
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
    with:
      modules: '[".", "tools/gate"]'
  verdict:
    if: ${{ !github.event.repository.private && always() && github.event_name != 'push' }}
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
          own-ci: false           # `contained` has steps of its own (docs/own-ci.md)
```

## What it needs from the caller

- **The triggers and the concurrency group.** `go-lib.yml` declares no `concurrency:` of its own: inside a
  called workflow, `github.workflow` is the caller's name, so a group set there could cancel its own caller.
  The caller sets birdtable/ci's standard block (`docs/own-ci.md`, "The concurrency block"), so a newer
  push to a pull request, or a newer dispatch on a branch, cancels the older run, and a run on main, a
  `drain-*` batch or a tag is never cancelled.
- **No `labeled` among the pull request types,** so a label alone starts no run: `ci:full` or `ci:os`
  is read by the next push, or when the pull request goes to draft and ready again
  ([own-ci.md](own-ci.md#the-test-caller)).
- **`permissions: contents: read`.** Nothing more. `go-lib.yml` declares the same, asks for no secret, and
  takes no `contents: write`, `id-token: write` or `packages: write`. Labels are read from the event, not the
  API.
- **A required job of its own,** named `verdict` in these examples (any name the caller likes), that needs
  `ci` and any extra job and runs the `verdict` action. It is the required check, so a repository can add,
  rename or split jobs without editing its ruleset. A caller whose `ci` job has an `if:` passes the same
  condition, negated, as `call-skipped`; a pull request it skips whole is red (no suite ran), a run on the
  merge queue or a push is judged as before ([SPEC §3](../SPEC.md#3-the-required-checks)). In a run that proves a tree, the required job uploads
  `proved-tree-<tree>` (`proof: true`), so the caller's own jobs gate the proof too. Inside the call, a final `gate`
  job turns an unexpected skip or a cancellation into a failure; the caller's verdict reads that.
- **Go tests, and nothing to run them by default.** With `task` empty (the default), each test job runs
  `go test -json` itself over its packages of each module. A library whose tests need more than that sets
  `task: <name>`: the job runs that target of its Taskfile instead, which tests the packages in `CI_PKGS`
  and appends its `go test -json` events to the file `CI_TEST_JSON` names
  ([below](#variables-each-job-hands-to-the-repositorys-task)); `actions/test-counts` reads that file
  either way ([test-counts.md](test-counts.md)). The task runner is the repository's own: `task` on
  `PATH` from its tools lock, or pinned in `tools/task.mod`.
- Nothing else. No repository or organisation variable is read, so every setting is in a file a pull request
  can review.

The check names a ruleset requires are the caller's: its required job, and `public-text / public-text` from the
public-text workflow. Jobs inside the call show as `ci / <job>`.

## Inputs

Every selection setting of [the `changes` action](selection.md#inputs) is accepted and passed through,
as the first row says. The rest are go-lib.yml's own:

| Setting | Type and allowed values | Default | Who changes it, and why | Example |
|---|---|---|---|---|
| `select`, `select-command`, `os-label`, `label-implies`, `domains-file`, `race-file`, `tree-wide`, `whole-tree-checks`, `non-code`, `docs`, `docs-tests`, `deps`, `live-paths`, `golden-paths`, `e2e-paths`, `build-targets` | as [`changes`](selection.md#inputs) | as `changes` | Passed to `changes` as they are: what each selects, and who changes it, is on [its page](selection.md#inputs). | `tree-wide: \| hooks/**` |
| `modules` | JSON list of module folders | `["."]` | A library with more than one Go module: each is tested in its own folder. | `modules: '[".", "tools/gate"]'` |
| `modules-from` | a path of the repository: `go.work`, a file, or a glob | empty: `modules` is read | The module folders read from the checked-out commit instead of listed in `modules`, so a new module needs no workflow edit. `go.work`: its `use` lines (one line or a block, `./` stripped). Any other file: one folder a line, blank lines and `#` comments skipped. A glob, such as `plugins/*/go.mod`: the folder of each matched `go.mod`, sorted, with `.` only when the glob matches `go.mod` itself (`*` and `?` only: no `**` or `{}`). Resolved once, in `changes`, and every job reads that one list. Setting it with `modules` is refused, and so are an empty match, a folder that is not there, a go.work that does not parse, and a path that is absolute or holds `..`. | `modules-from: 'plugins/*/go.mod'` |
| `os-pr` | JSON list of runners | `["ubuntu-latest", "windows-latest"]` | A library that adds runners, such as `ubuntu-24.04-arm`, or one with no system-specific code that narrows the list. A default, not a floor: nothing refuses a shorter list. The OS-abstraction libraries (the go-* libraries and hatch) keep the default; see [systems](#which-systems-a-library-runs). | `os-pr: '["ubuntu-latest"]'` |
| `macos` | `always` · `auto` · `label` · `never` | `always` | A library with no system-specific code that wants macOS only when a pull request is labelled `ci:os` sets `label`. Nothing refuses another value. Every value but `never` says macOS is part of the proof, so a whole-tree run with no macOS runner whose legs `gate` reads names no [`proof-tree`](#outputs): under `label`, a `ci:full` run names one only with `ci:os` too. A caller that has macOS in its nights may set `never` when macOS is no part of its release proof, and says so in a comment beside the line; `ci:os` still adds what `os-label` lists. | `macos: label` |
| `split` | JSON object, system to basis | `''` | A library whose legs on one system are too slow by domain packs them by test time, size or count, or by folders: [split](#split-a-systems-legs-on-a-basis). | `split: '{"macos": {"by": "time", "parts": 4}}'` |
| `unit` | `true` · `false` | `true` | `false` runs no unit job: for a caller whose own jobs run its tests on Linux, each of them a need of its `verdict`. The proof then rests on those jobs. With `os-pr: '[]'`, `os-label: '[]'`, `macos: never` and `race: off`, the call runs no test at all. | `unit: false` |
| `race` | `linux` · `all` · `legs` · `off` | `linux` | `all` runs race on every `os` leg; `legs` runs the unit job and every leg under `-race` and no race job, one job per system; neither asks it of a `windows` arm runner, where Go has no race detector; `off` only for a library whose race run cannot work (say why in a comment). | `race: all` |
| `lint-scope` | `changed` · `all` | `changed` | `all` lints every package of each reached domain, not only new findings in the changed lines. | `lint-scope: all` |
| `no-test-packages` | JSON list of import paths, each a package of `modules` | empty: none | A package with no tests by design, such as a `main` or a tool. A package with no test files is red in the test jobs unless it is listed here. Each entry must be a package that exists, or the call is refused, and the weekly sweep lists every entry. | `no-test-packages: '["example.com/lib/cmd/probe"]'` |
| `package-line` | seconds, or a JSON object of runner label to seconds with an optional `default` | empty: no line | A library that holds each package's `go test` to a time. A package over its line fails the unit, os-leg, os-report, race or live job that ran it ([test-counts.md](test-counts.md#inputs)); os-report blocks nothing. A hunt has no line. The line holds under `-race` too, which is several times slower, so size it from a `-race` run where the caller has one. | `package-line: '{"default": 45, "macos-latest": 15}'` |
| `allowed-skips` | JSON list of `{"package", "test", "system", "why"}`, `system` one of `linux`, `darwin`, `windows` | empty: every skip is red | A test that has nothing to run on one system, as [test-counts.md](test-counts.md) describes. Every other skip stays red, and the weekly sweep lists every entry. | `allowed-skips: '[{"package": "example.com/lib/x", "test": "TestUnixSocket", "system": "windows", "why": "unix sockets only"}]'` |
| `lint-new-from-rev` | a full commit sha of the library | empty: every line | A library whose own lint reports from a baseline commit, older findings standing. Where `golangci-lint` would report every finding (a whole-tree run, or `lint-scope: all`), it reports only those newer than this commit. The weekly sweep lists every caller that sets it. | `lint-new-from-rev: 965ff36b5a5e4d88508b2211d3e67c72a6fd65b7` |
| `lint-modules` | JSON list of module folders, each listed in `modules` | empty: every module | A module that golangci-lint does not read, such as a tool module of its own that is vetted and tidied but held to no lint configuration. `go vet` and `gofmt` still read it. | `lint-modules: '["."]'` |
| `lint-task` | a Taskfile target's name, or empty | empty | Empty: the static job runs `golangci-lint` itself. A library that lints with a golangci-lint it builds, or with steps of its own, names its target; the target replaces the `golangci-lint` step and runs once in each static job, while `gofmt` and `go vet` still run. It reads `CI_PKGS` and `CI_LINT_NEW_FROM_REV`. `prepare` runs before it in each static job, as in every job that loads the packages. `lint-modules` and `lint-goos` cannot be set with it. | `lint-task: lint` |
| `lint-goos` | JSON list of GOOS values go knows, each once | empty: the runner's own system | A library with code for more than one system: the Linux static job runs `golangci-lint` once for each listed system, with `CGO_ENABLED=0` for all but `linux`, so a finding in a `_windows.go` or `_darwin.go` file is red on the pull request. A static job on another runner of `checks-os` lints its own system only. | `lint-goos: '["linux", "darwin", "windows"]'` |
| `lint-summary` | boolean | `false` | `true`: the static job also runs `golangci-lint` over the whole of each linted module, on each system `lint-goos` lists, with no `new-from-rev`, and its summary counts the findings by linter, in one table with an `all` row. A finding that several systems or modules report counts once. The run gates nothing, since findings (exit 1) leave the job green, and it is separate from the gating lint; any other exit is red. Nothing is counted when `lint-task` lints. | `lint-summary: true` |
| `vuln-goos` | JSON list of GOOS values go knows, each once | empty: the runner's own system | A library with code for more than one system: the `deps` job runs govulncheck in each module once for each listed system, from Linux, with `CGO_ENABLED=0` for all but `linux`, since govulncheck reads only the files the GOOS selects and a standard-library advisory can reach one system alone. A govulncheck run through `go tool` or `go run` is built for the runner first, so the GOOS reaches the scan alone. go-nightly.yml takes it too. A module that builds only with cgo does not type-check with cgo off, so its non-Linux scan is the nightly's, which with `cgo: true` scans each system on its own runner ([go-nightly.md](go-nightly.md#a-module-that-needs-cgo)). | `vuln-goos: '["linux", "darwin", "windows"]'` |
| `secrets-range` | boolean | `true` | As content.yml's: `false` leaves out [the leak scan](#leaks) for a repository that runs one of its own. Say why in a comment. | `secrets-range: false` |
| `secrets-config` | a slash path below the repository's top | `.gitleaks.toml` | As content.yml's ([content.md](content.md#secrets-config)): the rules file [the leak scan](#leaks) reads at the base alone, for a repository that keeps its rules elsewhere than a root `.gitleaks.toml`. A range that changes it is red, but for one that changes it alone, which [only review holds](content.md#rules-change), and a named file the base lacks is red. | `secrets-config: gate/leaks-plugins.toml` |
| `api` | boolean | `true` | `false` only before a library's first tag. | `api: false` |
| `api-next` | a tag: `v0.8.0`, or `<folder>/v0.8.0` for a module in a folder | empty | The tag the next release will carry, for a change that breaks the API on purpose. The `api` job then passes a module whose `api-next` is a new major version after its newest tag, or, for a v0 module, a new minor version, and says so; it is red for any other `api-next` as before. [`go-release-proof.yml`](go-release-proof.md) refuses a release of that module under any other tag, so take `api-next` out once the tag is out. | `api-next: v0.8.0` |
| `extra-checks` | JSON list: a task's name, or `{"task", "timeout"?, "systems"?, "paths"?}` | `[]` | A repository's own checks, which are neither a test job nor a lint: each runs as its own job, [`extra-check`](#extra-checks). A name, or an object with no `systems`, runs on `ubuntu-latest`; each of `systems` is a label GitHub hosts, in `checks-os` or not, or a runner that `checks-os` or `runner` names ([its systems](#extra-checks)). `timeout` is the check's own limit in minutes, its job's set-up apart: a whole number from 1 to 10, and 10 when absent. go-nightly.yml takes up to 60, the night's budget. `paths` is a list of [globs](selection.md#inputs): a pull request runs the entry only when it changes a file that matches one. | `extra-checks: '["gate-lists", {"task": "databases", "timeout": 5}]'` |
| `task` | string: a Taskfile target, or empty | empty | Empty: each test job runs `go test -json` itself. A library whose tests need its own steps names its target; the target tests `CI_PKGS` and appends its `go test -json` events to `CI_TEST_JSON`. | `task: ci` |
| `checks-os` | JSON list of runners | `["ubuntu-latest"]` | A library whose static checks must also run on Windows. | `checks-os: '["ubuntu-latest", "windows-latest"]'` |
| `fetch-depth` | number of commits, `0` for all | `1` | A library whose tests read history: tags, a merge base, commits past main. It applies to every checkout of the caller that does not already take the whole history (`changes`, `static`, `docs` and `api` always do). At `0`, a job that checks that checkout refuses a shallow one. | `fetch-depth: 0` |
| `prepare` | path to a script in the caller's repository | empty | A library whose tests need set-up first: accounts, a sysctl, a mounted volume, a web install. It runs after Go is set up in every job that loads or builds the repository's packages: unit, os-leg, os-report, race, live, a hunt, each `extra-check`, static, gragas, deps, api and build-matrix, so a package that `go:embed`s a file `prepare` writes loads in each. `changes` runs it too, before it reads the package graph; the base's graph is read unprepared, and a base whose packages do not load there makes it test everything. `api` runs it on the head's tree alone, not on the tag it compares against. | `prepare: .github/ci/prepare.sh` |
| `cleanup` | path to a script | empty | Undoes `prepare` where a runner is reused. | `cleanup: .github/ci/cleanup.sh` |
| `node-version` | a Node release: `24`, `24.11` or `24.11.1` | empty | A library whose `prepare` runs npm, such as a Wails library that builds its frontend before `go:embed` reads it: every job that runs `prepare` first sets up this Node with [setup-node-npm](setup-node-npm.md) and restores npm's cache. Never a range or an alias. Not with `node-version-file`, which the settings refuse. Both empty, the default, sets up no Node. See [Node before prepare](#node-before-prepare). | `node-version: 24` |
| `node-version-file` | a path in the caller's repository | empty | As `node-version`, the release read from the first word of a file git tracks (`.nvmrc`, `.node-version`; a `v` allowed). | `node-version-file: .nvmrc` |
| `leg-script` | JSON object: runner -> path to a script in the caller's repository | empty | A library with a step of its own on one system, such as memory tests under Rosetta on macOS, that would otherwise be a second caller job on that runner. The script runs in the first of that runner's os legs, after the suite and its counts are green, so once per run on the leg's runner. Only a runner with an os leg that gate reads: not `ubuntu-latest`, nor an Intel macOS runner. It must also be a runner that some run of this call gives an os leg: one in `os-pr` or `os-label`, or `macos-latest` unless `macos` is `never`. Where `os` leaves the runner out, its script does not run either. With `macos: auto` or `label`, a macOS script runs only on the pull requests whose `os` holds macOS. A job moved here that ran on every pull request keeps that coverage only with `macos: always`. | `leg-script: '{"macos-latest": ".github/ci/rosetta.sh"}'` |
| `gragas` | `off` · `advisory` · `blocking` | `advisory` | Whether the repository's rule checks fail the run (`blocking`) or only report (`advisory`). A rulebook whose lint preset needs gragas's lint plugin names it in `.gragas/plugins`, one `golangci-lint@<version> sha256:<digest>` a line: it is added from the gragas module `tools/gragas.mod` pins and approved at that digest before the check, and gragas is given the golangci-lint `tools/golangci-lint.mod` pins. | `gragas: blocking` |
| `cache` | `read` · `off` | `read` | A pull request reads the module and build caches and never writes them; the merge to main or the nightly is the only writer. `off` builds cold. See [the cache](#the-cache). | `cache: off` |
| `cgo` | `true` · `false` | `false` | A library with cgo code (a C library through cgo, such as DuckDB). Every job that sets up Go sets `CGO_ENABLED=1` for its later steps, so the build, the tests and the vet compile the C code on each system; on a Windows leg whose image has no gcc, MinGW 14.2.0 is installed and put on PATH (a gcc the image keeps is used as it is). A Windows arm64 leg (`windows-11-arm`) with `cgo: true` is red with one line saying MinGW has no arm64 build here. `false` changes nothing: no toolchain is set up, and Go decides `CGO_ENABLED` as it does on the runner. Set by setup-go-lib's `cgo` input. | `cgo: true` |
| `system-packages` | Debian package names, one a line or separated by spaces, each `name` or `name=version` | empty: none | Debian packages each Go job installs on a Linux leg before it sets up Go, with `apt-get install --no-install-recommends`, such as the GTK and WebKitGTK headers a Wails library builds against. Pin the list in the caller, never here: this workflow installs exactly what the caller names and nothing else. A name that is not a Debian package name (an option, a path, a pattern, a release suffix) is red before apt runs, and so is a failed install. macOS and Windows legs install nothing and say so. Empty changes nothing. Set by setup-go-lib's `system-packages` input. See "System packages". | `system-packages: libgtk-3-dev libwebkit2gtk-4.1-dev` |
| `runner` | one runs-on label, `[A-Za-z0-9._-]` | `ubuntu-latest` | The Linux runner: every job that names no system of its own, the unit and race jobs, and `ubuntu-latest` wherever `os-pr`, `checks-os` or an extra check's `systems` name it, so no Linux job runs twice. A caller on a larger runner names its label, such as an 8-vCPU arm64 Linux runner for a full run on main. `changes` runs on this runner too, so a label no runner carries (a typo, a list, an expression) leaves the run queued, not red. On another label some jobs start cold: see [the cache](#the-cache) and "Runner and legs at once". | `runner: linux-8core-arm64` |
| `max-jobs` | a whole number, 0 to 256 | `0`: no cap | The most legs of one matrix job that run at once. `1` runs them in turn and stops at the first red, as a small runner wants; above 1 the legs run that many at a time, each to its end. See "Runner and legs at once". | `max-jobs: 1` |
| `fail-fast` | boolean | `false` | `true`: every matrix job stops at its first red leg, whatever `max-jobs` is. `false`: only `max-jobs: 1` does, as before. See "Runner and legs at once". | `fail-fast: true` |
| `failure-log-days` | empty, or a whole number, 0 to 90 | empty: 3 in a repository that is not public, none in a public one | The days a failed test job (unit, os-leg, os-report, race, live, hunt) keeps its `go test -json` events as the artifact `go-lib-failure-…`. A public repository's run serves its artifacts to anyone, so there it keeps none and may set only 0. 0 keeps none anywhere. | `failure-log-days: 7` |
| `tools-key-files` | plain files of the repository, one per line or separated by spaces, or empty | empty: the lock alone | With `tools-bin`: files whose content joins `tools-lock` in the shared tools' cache key ([setup-go-lib](setup-go-lib.md), `shared-tools-key-files`), so a change to a pin file or a module's sums that the lock's tools are held to misses the entry, and [go-tools.yml](go-tools.md) on main's push, or the nightly, writes a new one; the same files give the same key whatever their order. | `tools-key-files: tools.yaml tools/go.sum` |
| `tools-bin` | a folder of the repository, or empty | empty: none | A library whose `prepare` builds its tools from source in every job, 80 to 95 seconds each: the folder (such as `.tools/bin`) gets `task` and every tool of `tools.lock` that has a release-binary line for the runner, checked against its sha256 and put on PATH, from one cache entry the nightly writes, and on Linux [go-tools.yml](go-tools.md) on a push that changes a pin ([setup-go-lib](setup-go-lib.md), `shared-tools`); a build line of the lock is left to the job's own tools step. `prepare` finds them there and builds what is missing. A pull request that misses the entry installs them and does not save them. Each download is checked against its sha256 when it is installed, which is when the entry is made; a restored entry is not checked again by the action, so a caller's `prepare` holds each tool to its pin on every run. | `tools-bin: .tools/bin` |
| `draft` | `public-text` · `full` | `public-text` | A draft pull request runs nothing but public-text. `full` treats a draft as ready; so does the label `ci:full`, whatever the draft input and the base branch. | |
| `test-timeout` | Go duration | `10m` | The `go test -timeout` of the unit and os-leg jobs. | `test-timeout: 15m` |
| `deadline-scale` | number, 1 or more | `1` | Multiplies `test-timeout` on hosted macOS runners, which are slower, and each such job's `timeout-minutes` with it ([the budget](#the-10-minute-job-budget-and-how-a-caller-meets-it)). A test that runs past the scaled deadline is reported as a deadline failure, not as a test failure. | `deadline-scale: 2` |
| `live-tags` | comma-separated build tags | `live` | The build tags of the `live` job's `go test -tags`: a library whose real-system tests sit behind another tag. | `live-tags: integration` |
| `proof-from-label` | boolean | `false` | `true` lets a green `ci:full` run name its tree as a proof; a release still accepts it only when its `proof-sources` lists `label` ([SPEC §8](../SPEC.md#8-batch-landing-and-the-release-proof)). | |
| `batch-branch` | string | `''` | Space-separated globs of branch names whose pull requests are batches (`drain-*`): `changes` answers everything for one, and a green batch from the caller's own repository names its tree as a proof, unlabelled. A fork's branch is never a batch. Only a `pull_request` run is a batch. A release accepts it when its `proof-sources` lists `batch`, and its tree-proof reads its own `batch-branch`, one glob whose `*` crosses `/`: set both to the same single glob with no `?`, or a batch proved here is not one the release takes ([SPEC §8](../SPEC.md#8-batch-landing-and-the-release-proof)). | |
| `run`, `count`, `hunt-os`, `until` | strings | empty | A flake hunt by dispatch: one test (`run`), many times (`count`), on one system (`hunt-os`), until a date (`until`, `YYYY-MM-DD`, after which the hunt refuses to start). A hunt's verdict is always red, so it is never taken for proof. | |
| `private-modules` | JSON list | `[]` | The repositories of the caller's organization whose private modules `go.mod` requires, by name: [private modules](#private-modules). `[]` runs no `modules` and no job reads a secret. | `'["corelib"]'` |
| `target-repository`, `target-ref` | string | the caller | Only this repository's own canary, which runs a candidate `go-lib.yml` against a library at its main. Refused from any other caller, so no verdict is ever green on another repository's tree. | |
| `canary-visibility` | `public` · `private` · `internal` | the repository's own | Only this repository's own canary: the visibility the jobs act on in place of the repository's, so the canary runs go-lib as a private caller over a public tree. The modules job never reads it, so no public run mints a modules token. Refused from any other caller. | |

The commit of this repository that runs is written in the caller's `uses:` line: `@main`, or
`@<40-hex commit>` of main to hold still while a break is fixed. GitHub allows no expression there, so a
freeze is always a one-line change to the caller.

### Which systems a library runs

`os-pr` and `macos` are defaults. A caller may narrow them, and nothing refuses it: the narrowing is in its
own file where a review sees it, the `os` line of the reason output prints the list in force, and the
nightly still runs every system. The platform's OS-abstraction libraries, the go-* libraries and hatch,
keep all three systems on every pull request that reaches code: their own required checks hold them there,
and the weekly sweep flags such a library whose caller narrows its list. Any other library sets the list
its code needs.

### Runner and legs at once

`runner` names go-lib's Linux runner, one runs-on label, and `max-jobs` caps the legs of one matrix job
that run at once. With neither set a run is as before: every Linux job on `ubuntu-latest`, every leg
at once.

```yaml
    with:
      runner: ${{ github.ref == 'refs/heads/main' && 'linux-8core-arm64' || 'ubuntu-latest' }}
      max-jobs: ${{ github.ref != 'refs/heads/main' && 1 || 0 }}
```

- **runner** moves every job fixed on Linux (modules, changes, parts, workflow-lint, leaks, deps, docs,
  api, build-matrix, gate, proof) and the unit, race and static jobs. `ubuntu-latest` in `os-pr`,
  `checks-os` or an extra check's `systems` means this runner, so a Linux job never runs twice; any
  other label there (`ubuntu-24.04-arm`) is its own leg. So an extra check on `ubuntu-latest` and on this
  runner's own label is one job, and two entries that give it two timeouts are refused. A job whose name
  carries its runner (an os-leg, race, static or extra check) carries this one, so a verdict's required
  names follow it; the unit job's name carries none. A runner group is reached through its runners' label.
- **A label no runner carries** is never red: every job, `changes` first, waits for a runner that has
  it, and the run stays queued until GitHub drops it. A queued run whose jobs all wait on `runner` is a
  misspelled label: cancel it and fix the label.
- **A public repository names GitHub-hosted labels only**, larger runners included: each job gets a
  fresh machine. `runner` also names the machine of `gate` and of the main-only cache writes, so a
  persistent self-hosted runner would let a fork's pull request leave state behind for main's run.
- **max-jobs** is each matrix's `max-parallel`. At `1` a matrix also stops at its first red leg
  (`fail-fast`), so a narrow push on a small runner spends no minutes past a failure; above 1 every leg
  runs to its end, as at 0.
- **fail-fast** `true` gives every matrix the same stop at its first red leg at any `max-jobs`
  (unit, os-leg, os-report, race, static, gragas, build-matrix and extra-check: each matrix whose
  `fail-fast` was tied to `max-jobs`; live and hunt set none). `false`, the default, leaves the tie as it was, so no caller changes.
  It cannot turn the stop off at `max-jobs: 1`.
- **GOPROXY** is `https://proxy.golang.org` in every job, set once for the workflow, so a job fetches the
  caller's public modules through the public proxy alone, whatever the runner's own environment holds. A
  private module (`private-modules`) still comes from the modules job's copy, and a caller's `GOPRIVATE` and
  `GONOPROXY` still send a path past the proxy. `tests/go-lib/goproxy.sh` fails when a job sets it otherwise.
- content.yml takes the same three settings, bar GOPROXY (docs/content.md).

### Private modules

A private repository whose `go.mod` requires modules of private repositories of its own organization
names those repositories in `private-modules` and passes a GitHub App's id and key by name:

```yaml
    with:
      private-modules: '["corelib"]'
    secrets:
      modules-app-id: ${{ secrets.BIRDTABLE_APP_ID }}
      modules-app-key: ${{ secrets.BIRDTABLE_APP_KEY }}
```

It is go-release.yml's input exactly (its page: [private modules](go-release.md#private-modules): the
app, the token's one use, the copy and why the repository must be private), with these differences:

- The `modules` job runs first, at the commit the call tests, and `changes` needs it: every other job
  runs after it, and none holds a token. A failed `modules` skips `changes`, and `gate` is red naming it.
  A draft that `changes` skips skips `modules`.
- No planner runs before it, so `modules` judges each name itself, before its token step
  (`go-lib/release-modules.sh` with `STEP: check`, by the same check as go-release's `guard`):
  `go-lib: modules: private-modules names "<name>", which is not a repository name: …` and the
  rest of [go-release's messages](go-release.md#failure-messages).
- The copy is the artifact `go-lib-private-modules`, one day's retention. `setup-go-lib` puts it into
  each job's module cache, and the listed repositories are `GOPRIVATE`, `GONOPROXY` and `GONOSUMDB`.
  One call per workflow run may set `private-modules`: a second upload of the name fails.
- A job that saves the cache (`cache-write` in go-nightly) writes what `setup-go-lib` restored, the
  private modules among it, to the repository's Actions cache: the repository is private.
- The caller sets `secrets:` on a call at `@main` or a full commit: own-ci refuses any other ref.
- A pull request from a fork has no secrets: `modules` is red, saying so. That holds while the repository's "Send secrets to workflows from fork pull requests" setting stays off; with it on, a fork's author controls both `private-modules` and `go.mod`, so leave it off.
- `modules` runs `go mod download` at the pull request's own `go.mod`: a pull request that changes
  `go.mod` names what is fetched, the token holding `contents: read` on the listed repositories alone.

### System packages

A library that builds against C libraries the runner image lacks, such as a Wails library on Linux,
names them in `system-packages`, and every Go job's Linux leg installs them before it sets up Go.
The list lives in the caller, so the library pins what it needs and go-lib holds no list of its own:

```yaml
    with:
      cgo: true
      system-packages: |
        libgtk-3-dev
        libwebkit2gtk-4.1-dev
```

A pinned version (`libwebkit2gtk-4.1-dev=2.48.1-0ubuntu0.24.04.1`) installs that version or is red.
Each name is held to a Debian package name, with or without `=version`, so the input can pass no
option or file to apt. The install runs `apt-get update` first and `--no-install-recommends`.

The installed versions of these packages, and of every `-dev` package on the runner, are in the cache's key, so
no job reuses a build made with other headers. After such a package changes, jobs start cold until the next
nightly on main ([setup-go-lib](setup-go-lib.md#inputs)).

Both read the system's own apt sources alone: `/etc/apt/sources.list`, and
`sources.list.d/ubuntu.sources` or `debian.sources`. Any other list in `sources.list.d`, such as the
`packages.microsoft.com` one a hosted runner comes with, is in neither, so its outage does not turn the
job red and no package comes from it; the update leaves that list's files as they were, for a later step.
A package that only a third-party source has is not installed: install it in a step of your own.
A system with none of those sources is red before apt runs.

A slow package mirror gives apt no error to move on from, so the update and the install are one try,
cut after 100 s, and a cut try is followed by a second. Between the two, `dpkg --configure -a` mends what
was left half set up, and on a GitHub-hosted runner whose sources use the image's mirror list that list
becomes Ubuntu's main mirror (`archive.ubuntu.com` and `security.ubuntu.com`, over https); anywhere
else the second try goes to the same mirror. apt's signature check is not touched. When the clock cuts
both, the job is red with `the package mirrors were too slow`. A try that fails by itself is red at once,
with the call that failed. The worst case is 272 s, inside the 5 minutes a test job has beside its test
time.

### Node before prepare

A library whose tests read what npm builds, such as a Wails library whose `go:embed` reads its
frontend's `dist`, builds it in `prepare` and names its Node:

```yaml
    with:
      prepare: .github/ci/prepare.sh   # npm ci, then npm run build, in frontend/
      node-version-file: .nvmrc
```

Every job that runs `prepare` (changes, unit, os-leg, os-report, race, live, each `extra-check`, a hunt, static,
gragas, deps, api and build-matrix) then runs [setup-node-npm](setup-node-npm.md) just before it: Node
at the release `.nvmrc` names, and npm's download cache restored, keyed by the system and the hash of
every `package-lock.json` outside `node_modules`. `cache: off` restores nothing. The jobs that run no
`prepare` (those that set up no Go) set up no Node. With `node-version` and `node-version-file` both empty, the
default, no job sets up Node, as before; the image's own Node, if any, is what `prepare` finds.

npm's cache is the one cache go-lib.yml writes. Each of those jobs saves it after `prepare`, from
setup-node-npm's own path and key, only on a push of the caller's default branch, in its own run (not
the canary's `target-repository`), and only when the entry read was not already that key's. A pull
request reads it and never writes it, as for Go's caches. `go-lib/rules.sh` holds that save to exactly
that condition. go-nightly.yml and go-release-proof.yml take the same two inputs and never save
npm's cache; a release proof reads none.

### User namespaces on Ubuntu

Ubuntu 24.04 refuses an unprivileged account a user namespace in which it maps itself
(`kernel.apparmor_restrict_unprivileged_userns=1`, AppArmor's rule), which a stock Linux allows. A test
that makes one, as go-testkit's `NoNetwork` does to hold a test to loopback, cannot run there. So every
job that runs the caller's tests (unit, os-leg, os-report, race, live, each `extra-check`, a hunt; in
go-nightly.yml fuzz too, go-flake-hunt.yml's hunt, go-release-proof.yml's `extra-check` and
go-golden-update.yml's `go test -update`) runs `go-lib/userns.sh` just before them, and it
runs `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0` only when all three hold:

- the job runs on Linux;
- `RUNNER_ENVIRONMENT` is `github-hosted`: GitHub made the machine for this job and throws it away after;
  the step sets it, and `RUNNER_OS`, from the `runner` context in its own `env`, so nothing an earlier step
  (the caller's `prepare`) writes to `GITHUB_ENV` decides it;
- the job's `runs-on` label is one of GitHub's standard Ubuntu labels with the setting: `ubuntu-latest`,
  `ubuntu-24.04`, `ubuntu-24.04-arm`.

Anywhere else, a self-hosted runner or a `runner` label of the caller's own (even a larger runner GitHub
hosts), it changes nothing and says so: there the setting may be a real machine's, and its owner decides.
Where it does change it, it reads the setting back and makes a user and network namespace with
`unshare`; a failure of any of the three is red, never skipped, as the tests after it would fail on it.
There is no setting to turn it off: the tests still run as the runner's own account, with no root, and
the change ends with the machine.

Why go-lib does it and not each caller's `prepare`: every library's tests on Ubuntu meet the same rule,
and a `prepare` that sets a sysctl runs on whatever runner the caller names, a self-hosted one included;
go-lib can tell a GitHub-hosted runner from another, and does it once. `go-lib/rules.sh` holds each test
job to the step. The canary runs a real `NoNetwork` test on `ubuntu-latest` after it (canary.md,
`userns`). go-release.yml does not run it: it runs its `os-command` as the caller wrote it, so a caller
whose `os-command` runs such tests on Ubuntu keeps the setting there.

### Private and internal callers

go-lib runs the same jobs for a private or internal repository as for a public one, and a caller from
another organization passes its own secrets by name, nothing of birdtable's. What differs:

- A fetch go-lib makes from the caller's repository after the checkout (the changes base, the lint's
  `new-from-rev` base) is anonymous for a public repository. For one that is not public it sends the
  job's own token, in git's environment alone and in a step that runs none of the caller's code, so
  the repository's tasks never hold it.
- `private-modules` needs a private repository, as above.
- A failed test job keeps its `go test -json` events 3 days in a repository that is not public, none
  in a public one (`failure-log-days`).
- public-text.yml is a public repository's check, and a private or internal caller does not call it:
  its job keeps no `if`, as a required check reads a skip as passed, so a private caller's run would
  be red on its anonymous clone. go-module-live.yml's jobs are skipped in a private or internal
  caller; a caller's verdict that lists its job names it in `may-skip`.

## Outputs

`go-lib.yml` exposes every output of [`changes`](selection.md#outputs), the first row, so an extra job
in the caller is selected the same way as the shared ones, and its own:

| Output | Type | Meaning |
|---|---|---|
| `skip`, `full`, `test`, `static`, `docs`, `deps`, `api`, `checks`, `pkgs`, `domain-pkgs`, `domains`, `race-parts`, `os`, `targets`, `live`, `golden`, `e2e`, `reason` | as [`changes`](selection.md#outputs) | `changes`' own output, passed up as it is; `reason` gets one more line for each file of test times that [split](#split-a-systems-legs-on-a-basis) ignores. |
| `gate` | `success` · `failure` | The joined result of every job in the call. |
| `ci-sha` | 40 hex | The commit of this repository the run used. |
| `proof-tree` | 40 hex, or empty | The tree a green whole-tree run proved: set when `gate` is green, `full` is true, the run is no hunt, and the event is a proof source (a push, the nightly, a dispatch, a merge-queue run, a batch: a pull request from the caller's own repository whose branch matches `batch-branch`, or a `ci:full` pull request with `proof-from-label: true`). The call uploads nothing: the caller's required job uploads `proved-tree-<tree>` through the verdict action's `proof: true` once every job it needs is green ([verdict.md](verdict.md)). Unless `macos` is `never`, it is also empty when the run had no macOS runner whose legs `gate` reads (a `macos-` or `xcode-` label in `os` that is not an Intel one, whose legs are report-only), or when `os` cannot be read; the run stays green, and the `gate` job's log says why, and for a pull request under `macos: label` that `ci:os` adds `macos-latest`. Empty in every other run, and always in the canary. |

## Jobs, and when each runs

Every job checks out this repository at the commit the workflow file was loaded from (`job.workflow_sha`)
and prints it as its first log line, `birdtable/ci at <sha>`. So a workflow and its scripts are always one
version, and a result that changed with no change in the library can be traced to a change here.

| Job | Runs when | What it does | Runner |
|---|---|---|---|
| `public-text` | always, from the caller's own public-text workflow | Private names, secrets and wording in the branch name, the title, the body and the diff. | Linux |
| `changes` | the pull request is ready (or `draft: full`, or labelled `ci:full`) | Runs `prepare` when set (its Node first, when named), so the package graph sees what it writes, then reads the diff and decides the rest: [selection.md](selection.md). The base's graph is read unprepared, and a base whose packages fail to load sends the run to everything. | Linux, under a minute |
| `unit <domain>` | `test`, one job per entry of `domains` | `go test -json -shuffle=on` over the domain's reached packages of each module (`domain-pkgs`), or the `task` target when one is named. Then `actions/test-counts`, at `job.workflow_sha`, over its events and exit status: a failed or skipped test, a package with no passing test, a package that failed with no test failed, a non-zero exit with every package green, or no test at all is red. | Linux |
| `os-leg <runner> <domain>` | `test`, for each runner of `os` other than Linux | The unit job on that system, over the same packages (under `-race` with `race: all` or `legs`, a `windows` arm runner apart). The first leg of a runner that `leg-script` names then runs that script. | Windows, macOS, and any runner added to `os-pr` |
| `os-report <runner> <domain>` | an Intel macOS runner is among `os` | The unit job there, report-only: it prints `os: <runner> is report-only`, never fails the call (`continue-on-error`), and is not among `gate`'s needs. | Intel macOS |
| `race <runner> <domain>` | `test`, one job per entry of `race-parts`, unless `race: off` or `legs` | The domain's packages under `-race`. The race file chooses which domains race; within a domain, every reached package races. | Linux (every `os` runner with `race: all`) |
| `parts` | a test job of this run is one of a domain's [parts](#parts-a-domain-in-n-jobs) | Red unless the parts of each job ran every listed test exactly once. | Linux, seconds |
| `static <runner> <domain>` | `static`, one job per entry of `domains` and runner of `checks-os` | `gofmt` on the changed Go files (every tracked one on a whole-tree run; not on Windows), `go vet` over the domain's reached packages, `golangci-lint` over the modules of `lint-modules` (only findings new since the base with `lint-scope: changed`), on the Linux job once per system of `lint-goos`. Run through `go tool` or `go run`, golangci-lint is built for the runner first and then run with the GOOS set, so only the lint reads it. When `checks.lint` is true (the lint configuration changed), whole files and every package, and by itself no unit job. | `checks-os` |
| `gragas <runner>` | `gragas`, one job, on the first system of `checks-os` | The repository's rule checks, as its `.gragas/pin.yaml` names them, on every change that is more than the changelog, `.changes` or images: a pull request of documents alone runs it too, since a rulebook reads documents. Not with `gragas: off`. With `advisory` the job's red does not fail the call. | `gragas`, `checks-os` |
| `workflow-lint` | `full` (a file under `.github/` is tree-wide, so it sets `full`) | `actionlint`, with `shellcheck` over each `run:` block, over the caller's workflows, and `zizmor --offline` over `.github/workflows/`. A caller with no `zizmor.yml` of its own gets go-lib's (`go-lib/zizmor.yml`): birdtable's own workflows and actions may be used by branch, every other action by commit. The pins are standard-test.yml's. | Linux |
| <a id="leaks"></a>`leaks` | a pull request or a push, whatever `changes` answered (a secret in a file that reaches no code is still out), unless `secrets-range: false`; never in a hunt or the canary, whose run has no range of its own | hatch and gitleaks over the commits the pull request or the push brings, by the rules file (`secrets-config`, `.gitleaks.toml` by default) of the base the pull request goes into, so a pull request cannot loosen its own scan. `go-lib/leaks.sh` runs the content preset's own scripts, `content/tools.sh` (the pinned tools, each checked) and `content/secrets.sh`, at `job.workflow_sha`: one scan, in one form, for both presets ([content.md](content.md)). | Linux |
| `deps` | `deps`, or `test` (a pull request that tests code) | In each module, `go mod tidy -diff`, `go mod download` and `go mod verify`, in that order, then `govulncheck ./...`, once for each system of `vuln-goos`. The `go.mod` and `go.sum` judged are the commit's: where `prepare` changed one, it is put back first, and the log says so. The modfiles of `tools/` (`tools/<tool>.mod`) are not judged: `go mod tidy` reads the whole repository as such a file's module, and would ask it to require what the library imports. The download is there because `go mod verify` passes over a module that is not in the cache; it and the verify run with `GOWORK=off`, so they read the modules that module's own `go.mod` requires: a version that only the workspace (`go.work`) selects is not checked. Licences are not checked yet. When only `test` is true, a code change that touched no dependency, the job runs `govulncheck` alone, so a vulnerability found in the code a library already has is red on the next code pull request, on every system `vuln-goos` lists. | Linux |
| `docs` | `docs` | The relative links of the changed Markdown files (every tracked one on a whole-tree run) lead to a file; a link with a URI scheme is not relative and is passed over; a link inside a fenced block or a code span is code, and is not read. A Markdown file under a `testdata/` folder is a test's input and is not read. A file under changie's `changesDir` (from `.changie.yaml`) is copied into its changelog, so its links lead from the changelog's folder. The `docs-tests` packages run in the `unit` job, which `docs-tests` selects. | Linux |
| `api` | `api`, and the `api` setting is true | Each module's exported API (`apidiff -m -incompatible`) against its newest tag by version that HEAD does not hold: `v*` for the root module, `<folder>/v*` for a module in a folder, so a release run at a tag compares it with the tag before. A package that was `package main` at that tag is left out, since its exports cannot be imported: the job says so on a line and stays green for it. A module with no such tag says so and passes; at a release (`RELEASE_TAG`, go-release-proof.yml's) of a new major version, the API is new by design and passes. With `api-next` set to the module's next tag, a new major version after the newest tag, or a new minor version of a v0 module, is new by design before it is tagged, and passes, saying so. | Linux |
| `build-matrix <target>` | `targets` is not empty | `go vet` and `go build` of the reached packages for each `GOOS/GOARCH`, cross-compiled with `CGO_ENABLED=0`. A library whose own task vets and builds for each system (`GOOS=… go vet ./...` over a list of targets) passes that list as `build-targets` and drops the loop: this job is that check, over every module `modules` names. | Linux |
| `live` | `live` | After `prepare`, `go test -tags <live-tags>` over the whole of each module (or the `task` target, with `CI_PKGS` empty). | Linux |
| `extra-check <task> <runner>` | `test`, one job per task of `extra-checks` and system of it, whatever domains the change reaches; for an entry with `paths`, a changed file matching one | After `prepare`, the repository's task of that name: [extra-checks](#extra-checks). | `ubuntu-latest`, or the entry's `systems` |
| `hunt <runner>` | a dispatch with `run` set | `run`, `count` times, on `hunt-os`, and nothing else runs. | `hunt-os` |
| `gate` | always, last | Red when any job failed, was cancelled, or was skipped while `changes` said it should run. Green, it then names the `proof-tree` output, and uploads nothing: it checks out the caller for the tree's id, after its answer is given, and runs none of its files. | Linux, seconds |

Each job also prints its time, as [the budget](#the-10-minute-job-budget-and-how-a-caller-meets-it) says.

### extra-checks

A check that is the repository's own (it reads the product's rules, or needs a database or a browser) is a
task in its Taskfile, named in `extra-checks`. The caller holds no job for it. Each task and system is one
job, on every run that reaches code (`test` true: a ready pull request, a batch, a tested push), and `gate`
reads them all, so a red one means no proof. A hunt runs none. The nightly, the release proof and content.yml take the same setting and run the entries too: [go-nightly.md](go-nightly.md#jobs), [go-release-proof.md](go-release-proof.md#jobs) and [content.md](content.md#extra-checks).

An entry with `paths` is gated by them instead: a pull request runs it when it changes a file that
matches one, whether or not it reaches code, and leaves it out of the matrix otherwise. A run that is
not narrowed (a push to main, a tag, a schedule, a dispatch, `ci:full`, a batch branch) always runs it.
`changes` answers it as the whole-tree check `extra-check:<task>`, and the match places no file: unlike a
`whole-tree-checks` line, it takes nothing from, and adds nothing to, the other jobs. Two entries of one
task name the same `paths`.

Each job takes the checkout (`fetch-depth`), Go and the tools of `tools.lock`, go-lib's cache (the entry
of the unit job on Linux, of the os leg on another system), then `prepare`, the task, and `cleanup`. The
task runs with the task runner on PATH, else `tools/task.mod`, and reads the [variables](#variables-each-job-hands-to-the-repositorys-task) `CI_STAGE`, `CI_FULL`, `CI_BASE`,
`CI_TEST_TIMEOUT` and `CI_JOB_DEADLINE`. Its exit status is the job's. test-counts does not read it: tests
belong in the `unit`, `race` and `live` jobs.

Before the task, a job fetches the commit that the repository's `.golangci.yml` (or `.golangci.yaml`) names as `new-from-rev` (40 hex), at depth 1, when the checkout lacks it: a shallow checkout, as the release proof takes, has no such commit, and golangci-lint then drops its diff and reports every finding from before it. Where origin cannot give it, the job is red and says so. In a repository that is not public, a step before any of the caller's code fetches it with the job's token (`go-lib/lint-base.sh`), since origin refuses an anonymous fetch there.

A check has at most the entry's `timeout` in minutes, else 10: the `timeout-minutes` of the step `the check`.
Its job has 10 minutes more, for the set-up before the check (the checkout, Go and the tools, the caches,
`system-packages`, `prepare`) and `cleanup` after it, so a slow download takes nothing from the check's time.
Neither `test-timeout` nor `deadline-scale` moves either limit. A check that does not fit is split into more
tasks.

An entry's `systems` may name any label GitHub hosts, whatever `checks-os` lists, and it brings that one
job alone: `checks-os` keeps its own meaning, a `static` job for each domain on each of its systems, and
`gragas` on its first. A label GitHub does not host is refused in `changes`, unless `checks-os` or `runner`
names it (in go-nightly.yml, `os-pr` or `os-extra`): no runner has a mistyped label, so its job would wait
and never be red. The labels are in `go-lib/hosted-runners.txt`, one list for go-lib.yml and go-nightly.yml,
taken from [GitHub's page](https://docs.github.com/en/actions/reference/runners/github-hosted-runners); a
new one gets in by a line there. Larger runners are not on that page, so `checks-os` or `runner` names one.
On `ubuntu-slim` GitHub ends the job at 15 minutes whatever is set, its set-up included, so a check that is
still running then is cut, and red.
content.yml allows `ubuntu-latest` alone, and go-release-proof.yml the runners of its `os`.

A job on any label but `ubuntu-latest` reads the os leg's cache entry of its own system and architecture.
The nightly writes one for each runner of its `os-pr` and `os-extra`, Intel macOS apart; with none, the job
starts cold, and its `timeout` has to hold that.

A draft pull request runs `public-text` alone, unless it is labelled `ci:full`, which reads it as ready. A pull request whose diff reaches no code runs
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
- **A pull request never writes the cache.** The only writer is the nightly's `cache-write` job
  ([go-nightly.md](go-nightly.md#the-cache)), on main by schedule or dispatch, so a pull request cannot
  poison what the next one reads, and branches do not fill the repository's cache quota.
- **Each job reads an entry the nightly writes.** `unit`, `os-leg` and `race` read their own. `static`,
  `gragas`, `extra-check` and `hunt` read `unit`'s on `ubuntu-latest` and the os leg's on any other label;
  `deps`, `api`, `build-matrix` and `live` read `unit`'s. The entry holds the modules, the test jobs' builds
  and the tools go-lib builds from source, so a job builds again only what its own flags change.
- **On another `runner`, some jobs start cold.** An entry's key holds the system and the architecture, not the
  label. `static`, `gragas` and `extra-check` on another label, and `hunt` when `hunt-os` names one, read the os
  leg's entry, and the nightly writes that for Linux only when its `os` names a Linux label besides
  `ubuntu-latest`, of the same architecture. Without one these four build cold.
- **Two jobs start cold.** `changes`: every other job waits for it, it compiles no test, and with a large
  entry the restore takes longer than the job. On a caller with a 2 GB entry the restore took 50 s and the
  whole job, without one, 31 s (December 2026). `os-report`: the nightly writes no entry for Intel macOS
  ([why](go-nightly.md#the-cache)).
- `cache: off` builds cold, for a library that suspects its cache.
- **Test times** for [split](#split-a-systems-legs-on-a-basis)'s `time` basis are a separate entry,
  `go-lib-times-v1-…`: the nightly's `parts` job writes each runner's test time a package from a run
  of main by schedule or dispatch, new for a runner whose own jobs passed
  ([which](go-nightly.md#the-cache)), and the `changes` job reads the newest when a system splits by `time`. A
  stale or missing entry only makes the jobs less even; the `parts` job still checks that every test ran once.
  The entry is data, never code: split takes it only as a JSON object of runner to `./folder` to a
  non-negative number of seconds, at most 1 MiB. Any other is ignored whole, `time` weighs by size, and a
  line in the reason output says why.
- **The times of single tests** are one more entry, `go-lib-test-times-v1-…`, written and read by the same
  rules: for each runner and `./folder`, `tests`, the seconds of each top-level test of 1 s and more, its parallel subtests' included, and
  `rest`, the sum of the shorter ones. split deals a cut package's tests by it. A stale or missing entry, or one
  that is ignored for its size or shape, leaves the dealing to the hash.

This default is part of the design under review. Until it is confirmed it stays as stated here, and the
`cache-write` job is built so it can be switched off in this repository without changing any caller: it has
no caller setting. `cache` is the only cache setting a caller has, and it is the reader's. No run of
`go-lib.yml` writes Go's caches; npm's download cache is the one it writes, on a push of the default
branch alone ([Node before prepare](#node-before-prepare)).

## The 10-minute job budget, and how a caller meets it

Each job in a pull request's run has a budget of 10 minutes. A job over it is split, because the slowest job
is the run's wall-clock. The budget is reported, not enforced: each job prints its time, and one over
budget adds `budget: <job> took <duration> (budget 10m)` to the summary, which the weekly sweep lists; every
job also adds `minutes: <job> <duration>` to its summary, over budget or not, so a run's minutes are read
off its summary. It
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

## parts: a domain in N jobs

A domain too slow for one job is split by its line in the domains file
([selection.md](selection.md#the-domains-file)), `parts=N` with N from 2 to 20:

```
journeys internal/journeys/... parts=3
```

Each of its unit, os-leg, os-report and race jobs then runs as N jobs, named `... 1/3`, `2/3` and `3/3`.
Each lists the tests of the domain's reached packages with `go test -list`, and runs with `-run` the
top-level tests (`Test`, `Fuzz` and `Example`) that a hash of package and test name gives it. A test
added or removed moves no other test. A package with no test to list runs whole, in one part, so
`actions/test-counts` still judges it. A part with no test of its own runs nothing and is green.
`parts=1`, and a line with no `parts`, are one job, as before.

The `parts` job then reads what each part listed and ran, and is red when a test ran in no part or more
than once, when the parts listed different tests, or when a part left no record. A test run twice in one
job is red too, counted over `count`'s rounds, and the line says how often it ran; in a job with a `task`,
whose count is not known, it is not seen. So a `-cpu` list in a caller's `GOFLAGS`, which runs each test once
for each value, is red. It prints each domain's
passed, failed and skipped counts summed over its parts. os-report stays report-only and is not checked.

What to know before splitting:

- `go test -list` builds the test binaries and runs `TestMain`, so each part pays for the build, and a
  `TestMain` with slow set-up runs for the list and again for the run.
- The split is by count of names, not by time, so one slow test is still slow in its part.
- With `task`, a part is a share of the domain's *packages*: the task runs a package whole, so a package is in
  one part, by a hash of its import path, and the task's `CI_PKGS` is the part's packages. A task that
  ignores `CI_PKGS` runs every test in every part, and the `parts` job is red for it. A domain of one
  package cannot be split with a task, and a part that draws no package runs nothing, so keep `parts` at or
  below the domain's number of packages. A flake hunt (`run`) runs domains whole; go-nightly.yml runs the parts.
- `static` and the other jobs are not split. `leg-script` runs in part 1.
- Each part is a job of the run. `tree-proof` reads 300 jobs of a run, so a run with more is no proof.
- The records are artifacts named `go-lib-parts-…`, kept one day.

## split: a system's legs on a basis

`split` sets how one system's test jobs are cut, in place of one job a domain. It is a JSON object from a
system (`linux`, `macos`, `windows`, or `*` for every system not named) to a basis. A system with no key
runs as without `split`, and the default `''` changes nothing. `macos` holds every runner whose label starts
with `macos-` or `xcode-`. On Linux it cuts the unit jobs; on the
others, the os-leg and os-report jobs. Race keeps `race-parts` and its domains.

```yaml
split: '{"macos": {"by": "time", "parts": 4}}'
```

| Basis | Takes | Its jobs |
|---|---|---|
| `domains` | `jobs`, optional: an object from a job name to a list of domains | One job a domain, as now; a domain's `parts=N` still splits it. `jobs` puts listed domains in one job, which takes the most parts of its domains; a domain no job lists runs alone. |
| `time` | `parts`, 1 to 20 | The reached packages packed by test time into `parts` jobs of near-equal weight. The time is each package's from main's last nightly that kept that runner's times, which it does for a runner whose nightly jobs passed and run split or in parts (see [the cache](#the-cache)), so a caller sets the same `split` on its nightly; a package with none weighs its size, scaled to time by the packages that have both. With no entry of main's for a runner, a line in the `changes` job's summary says what it was split by instead. An Intel macOS runner has no times, as `os-report` uploads no record, so the line shows on each of its runs. |
| `size` | `parts`, 1 to 20 | As `time`, by the bytes of each package's `_test.go` files. |
| `packages` | `parts`, 1 to 20 | As `time`, each package weighing one. |
| `folders` | `groups`: an object from a job name to a list of paths, as the domains file writes them (`eng/...` a folder and those under it, `eng` the one package) | One job a group, holding each reached package whose folder the group's paths hold longest (the domains file's rule). A reached package no group holds runs in a job named `rest`. |

What holds for every basis:

- Only reached packages run: a domain's reached packages, or on a whole-tree run every package the domains
  file gives the run's domains, listed with that system's GOOS.
- Jobs are named `os-leg <runner> <job>` (`unit <job>` on Linux), with `k/N` when there are N jobs of parts:
  `os-leg macos-latest time 2/4`.
- Packing takes the heaviest package first and gives it to the lightest job. A package heavier than a job's
  share is cut into shares, in jobs of their own, each running the top-level tests that a hash of package
  and test name gives it, as `parts=N` does. With `task` no package is cut: the task runs a package whole.
- `time` deals the slow tests of a cut package first, by their seconds on main's last green nightly
  ([the cache](#the-cache)): the slowest first, each to the share with the least so far. A share then weighs the
  seconds it was dealt. The hash gives out the rest: a test with no time, one under 1 s, one whose name is not
  letters, digits and `_`, and the lightest ones past the limit. The limit is on the lists of names a plan
  carries: 24576 bytes in all, shared evenly by the runners `time` splits. It leaves room for each copy the `gate`
  job is handed, two in go-nightly. The lists only say which share a test is in. What runs is what
  `go test -list` gives, so a test added since runs by the hash and one that is gone is not asked for.
- A job makes one `go test` call a module where it can, so its packages build and run beside each other. With no
  shared package the call has no `-run`; with one, `-run` names the job's share of it and the whole packages'
  tests too. A whole package runs in a call with no `-run` instead when it holds a test named as one of another
  share, which one `-run` would pick in both, when its names don't fit in the call, or when `go test -list` did
  not surely give all its tests: it printed a line of the package's own, or neither a test nor a benchmark of a
  package that has test files. The `go test` calls of a job run one after another, and each one's packages and
  `-run` take at most 20000 bytes on Windows and 100000 on Linux and macOS, so a longer list is two calls or
  more. A part of `parts=N` without `split` has the same limit. What is listed still comes from `go test -list`,
  so the `parts` job finds a test that did not run in a whole package too.
- The `parts` job checks each system's packed jobs as one: every reached package in a job, whole once or in
  shares that cover it once; each job's record of its own packages; every listed test run once. Its line
  names the jobs, the reached packages, and the tests listed and run.
- The `changes` job logs each job's packages, weight and shares, and for `time` how many tests it dealt, how many
  timed ones it left to the hash, and the bytes of the lists. A bad shape is refused there, with the
  reason, before any job runs: a key that is not a system, a basis that does not exist, `parts` outside 1
  to 20, a key a basis does not take, a name that is not `[A-Za-z0-9][A-Za-z0-9._-]*`, a domain in two
  jobs or that the domains file does not have, a job named as a domain that no job holds (that domain
  runs alone under its own name), or a folder that leaves the repository or is in no module.
- The cache is read as before. Each job builds only its packages, so a packed job reads the same cache
  entry as the system's other jobs.

## Variables each job hands to the repository's task

The standard says when and where the task runs, and over which packages. What the task does with them is the
repository's.

| Variable | Values | Meaning |
|---|---|---|
| `CI_STAGE` | `pr` · `batch` · `nightly` · `tag` · `dispatch` | Lets one task behave by stage without reading GitHub's event. |
| `CI_FULL` | `true` · `false` | Whether the whole tree is being run. |
| `CI_PKGS` | space-separated `./path` entries; empty means `./...` | The packages this job tests. |
| `CI_DOMAIN` | a domain name, or empty | This job's domain. |
| `CI_BASE` | 40 hex, or empty | The commit the change was read against: a pull request's base, empty in any other run. |
| `CI_TARGET` | `GOOS/GOARCH`, or empty | The target of a build-matrix job. |
| `CI_TEST_TIMEOUT` | Go duration | `test-timeout`, scaled by `deadline-scale` on macOS. |
| `CI_TEST_JSON` | a file path | Where the job reads the `go test -json` events from. A `task` target appends its events there. |
| `CI_JOB_DEADLINE` | RFC 3339 time | When the job's time runs out: two minutes short of `timeout-minutes` from the job's start; in an `extra-check` job, two minutes short of the entry's `timeout` from the start of the check's step. go-lib.yml stops `go test` at it; a task that runs other long steps may read it too. |
| `CI_LINT_NEW_FROM_REV` | 40 hex, or empty | A static job's `lint-task` alone: report only findings newer than this commit, as the `golangci-lint` step would have (the base with `lint-scope: changed`, else `lint-new-from-rev`). Empty means every finding. |

## What a hunt shows

`hunt` here, and go-flake-hunt.yml's `hunt` and `hunt-macos`, hold some output back in a repository
whose visibility is neither `private` nor `internal`. An empty or unknown visibility counts as public.
No input of a workflow changes it, and every other job shows its output as before.

Held back, from the log and the summary:

- the output of every package in which a fuzz target ran, also one that ran its stored seeds alone;
- with a `task`: everything the task prints, on either stream and into the job summary, and the output
  of every package in its events;
- what `go test` writes to stderr, when a fuzz target ran.

A held test is named by its top-level name, and only when that is an identifier, else `?`; a seed's or a
subtest's name is not shown. In such a run a package is named only when its name, the part before the
first space, has the shape of an import path (`A-Z a-z 0-9 . _ ~ / + -`), else `?`. The list by name of
[test-counts](test-counts.md) follows the same rules; outside a held package it lists a test as in any run.
A deadline line gives the job's `timeout` instead of the duration go quoted. Exit statuses, package names of that shape and
counts of tests are as in any run. The output of `prepare` and `cleanup` is shown. So are, in the log of go-flake-hunt.yml's `plan`,
`find-task`'s stderr and a line of its output that is not a test's name.

The log says that output was held back, and how to see it: run the `go test -run` line it gives, or
`task <name>`, in a checkout. `hunt`'s failure artifact holds the events, so it is uploaded in a
private or internal repository alone.

The value comes to each step by an expression: the `test` step's own `env`, and
[test-counts](test-counts.md)'s inputs `hunt` and `task-events`. A line an earlier step writes to
`GITHUB_ENV` does not reach them.

## Failure messages, and what to do about each

Every message starts with the job's name, so a search of the log finds it.

| Message | Cause | What to do |
|---|---|---|
| `go-lib: refused: target-repository is only for birdtable/ci's own canary` | A caller other than this repository set `target-repository` or `target-ref`. | Remove both. A caller tests its own tree. |
| `go-lib: refused: canary-visibility is only for birdtable/ci's own canary` | A caller other than this repository set `canary-visibility`, the canary's seam for a private caller. | Remove it. go-lib reads the repository's own visibility. |
| `go-lib: refused: runner is '<value>', which is not a runs-on label` | `runner` is not one label: a list, an expression, or words with spaces. A call of go-lib.yml never shows it: `changes` runs on `runner`, so the run stays queued instead (see `runner`). `go-lib/settings.sh` run on its own refuses it. | Name one label, such as `ubuntu-latest` or a larger runner's own. |
| `go-lib: refused: node-version and node-version-file are both set: set one` | Both Node inputs are set. | Keep one. |
| `go-lib: refused: node-version is '<value>', which is not a release such as 24 or 24.11.1` | A range (`24.x`), an alias (`lts/*`), a `v` or a word. | Name the release, or point `node-version-file` at a file that holds it. |
| `go-lib: refused: node-version-file, <path>, is not a path inside the repository` | An absolute path, a `..` or a `\`. | Write it from the repository's root. |
| `setup-node-npm: node-version-file, <path>, ...` | The file is untracked, a link, or holds no release on its first line ([setup-node-npm.md](setup-node-npm.md#failures)). | Commit the file, holding the release. |
| `go-lib: refused: max-jobs is '<value>', which is not a whole number from 0 to 256` | `max-jobs` is negative, a fraction or above a matrix's most legs. | Use 0 for no cap, or the legs at once. |
| `go-lib: refused: failure-log-days is <n>, but the repository is public: its run serves its artifacts to anyone` | A public repository asked to keep a failed job's test events. | Remove it: a public run keeps none. |
| `go-lib: refused: failure-log-days is '<value>', which is not a whole number from 0 to 90` | The days are not a whole number, or past GitHub's 90. | Use 0 to 90, or leave it empty for the default. |
| `go-lib: refused: <setting> is not one of <values>` | A setting has a value it does not allow. | Use a listed value. |
| `go-lib: this pull request's tree predates the repository's move (<file> is on <base>, not here): merge <base> into the branch` | The pull request was cut before the repository moved onto go-lib. Its caller comes from the merge with the base, but go-lib tests the head's own tree, which lacks a file the call reads: `prepare`, `cleanup`, a `leg-script`, the domains file or `tools.lock`. | Merge the base branch into the pull request's branch. |
| `go-lib: refused: prepare script <path> does not exist` | `prepare` or `cleanup` names a missing file. | Fix the path; it is relative to the repository root. |
| `go-lib: refused: lint-new-from-rev is not a full commit sha` · `static: lint-new-from-rev: this checkout holds no commit <sha>` | The baseline is a branch, a tag or a short sha, or no commit of the library. | Give the 40-character sha of a commit on main. |
| `go-lib: refused: <setting> is not a JSON list of strings` · `checks-os is empty` · `lint-modules names <m>, which modules does not list` | `modules`, `lint-modules`, `no-test-packages`, `os-pr` or `checks-os` is not a list, `checks-os` lists nothing, or `lint-modules` names a module `modules` does not. | Write a JSON list, such as `'["ubuntu-latest"]'`. |
| `go-lib: refused: modules and modules-from are both set` · `modules-from's glob <g> matches no go.mod` · `modules-from names <path>, a path outside the repository` · `modules-from names the folder <d>, which is not there` · `<file> does not parse` | `modules-from` is set with `modules`, its glob matches nothing, it names an absolute path or one with `..`, a folder it lists is missing at the commit, or a go.work holds a line other than `go`, `toolchain`, `godebug`, `replace` and `use`. | Set one of the two; fix the glob or the file; a go.work's `use` lines name folders of this repository. |
| `go-lib: refused: package-line is not a number of seconds above 0, or a JSON object of such numbers` | The setting holds something else. | Write seconds, or an object such as `'{"default": 45, "macos-latest": 15}'`. |
| `go-lib: refused: allowed-skips is not a JSON list of {package, test, system, why} objects, system one of linux, darwin or windows` | An entry of `allowed-skips` lacks a key, holds another, or names another system. | Give each entry the three keys and no other. |
| `go-lib: refused: no-test-packages names <path>, which is no package of modules` | No module of `modules` holds that import path as a folder with a `.go` file that is not a test: the package is gone, holds tests alone, or the path is misspelt, or holds an empty, `.` or `..` element, which go test never names. | Remove the entry, or fix the path. |
| `go-lib: refused: test-timeout is not a Go duration of h, m and s, such as 10m` · `test-timeout is zero` · `deadline-scale is not a number of 1 or more` · `live-tags is not a comma-separated list of build tags` | The setting's value is not of its type. | Fix the value, as the message says. |
| `go-lib: refused: <prepare or cleanup> script <path> is not a path inside the repository` | The path is absolute, climbs out with `..`, or holds a backslash. | Give a path from the repository root. |
| `go-lib: refused: leg-script is not a JSON object of runner to script` · `leg-script names <runner>, which is not a runner label` · `leg-script names <runner>, which has no os leg that gate reads` · `leg-script names <runner>, which no os leg of this call runs on` · `leg-script script <path> is not a path inside the repository` · `leg-script script <path> does not exist` | `leg-script` is not an object of strings, names `ubuntu-latest` or an Intel macOS runner, names a runner that is in neither `os-pr` nor `os-label` (nor `macos-latest` with `macos` other than `never`), or gives a path that is absolute, climbs out, holds a backslash or names no file. | Name a runner of `os` with a gating leg, and a script's path from the repository root. |
| `go-lib: refused: count is not a whole number of 1 or more` · `hunt-os is not a runner label` · `until is not a date, YYYY-MM-DD` · `the hunt's until date <date> has passed` | A hunt's settings are wrong, or the hunt is over. | Fix the dispatch's inputs; a hunt past its date is not run. |
| `go-lib cannot name its own commit: …` | `job.workflow_repository` is not birdtable/ci, or `job.workflow_sha` is not a commit. | The workflow was loaded from another repository, or GitHub gave no commit: report it here with the run's link. |
| `changes: refused: …` | A selection setting is wrong. | See [selection.md, Failure messages](selection.md#failure-messages). |
| `test-counts`: `failed (N): …` · `skipped (N), …` · `package with no passing test (N), …` · `go test exited <n>, and every package reads green: …` · `no test passed: …` and the rest | The test step's events or exit status are red. A package with no test files is red unless `no-test-packages` names it. A hunt (`run` set) passes `every-package: false`, so a package that holds none of the hunted tests is not red there. | [test-counts.md, failure messages](test-counts.md#failure-messages). |
| `<job>: jq did not read modules <list> as a list of strings, so no test ran` | The runner's `jq` is missing or failed; its own message is the line above. | Read that line; report it here with the run's link. |
| `<job>: no module had a package to test (modules <list>, packages <packages>), so no test ran` | The job reached no `go test` call. | Check `modules` and the domain's packages. |
| `<job>: the test run ended with status <n>, which neither go test nor go-lib answers` | The shell running the tests died; its message is above. | Report it here with the run's link. |
| `<job>: module <m>: go test -list failed, so this part ran no test` | A package does not build, or its `TestMain` fails. | Read the output above it. |
| `parts: <job>: ran in no part` · `ran more than once` · `ran and was not listed` · `its parts listed different tests` | The parts did not run the list exactly once: a test whose name depends on the system or the run, or a fault in go-lib. | Give the test one name; otherwise report it to birdtable/ci. |
| `parts: <job>: no record of part <i> of <n>` | That part did not reach the end of its tests. | Read that part's job. |
| `unit: task <task>: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod` | `task` is set and the repository pins no task runner. | Pin one, or leave `task` empty. |
| `unit: deadline: <job> passed <duration> (<test-timeout> × <scale> on <runner>): <packages>` | `go test` hit its timeout: a package that failed or never ended printed `panic: test timed out after <duration>`, at the start of a line or after text a test left with no line end. A package that passed is never named, whatever its tests print. | Find the slow test in the log above. If the system is simply slower, raise `deadline-scale`; otherwise fix the test. |
| `unit: deadline: <job> ran out of job time (<minutes>m): <packages still running>` | The job reached its own deadline, two minutes short of `timeout-minutes`, while its packages ran in turns. | Split the domain: its packages together take longer than one job. |
| `os: <runner> is report-only: gate does not read this job` | Not a failure: the line an Intel macOS leg prints first. | Nothing; read its result if it matters to you. |
| `static: gofmt: <file>` | A file is not formatted. | `gofmt -w <file>`. |
| `go-lib: refused: extra-checks is not a JSON list of task names and … objects` · `extra-checks holds an entry that is not a task's name` · `extra-checks names the system "<label>", which is not a label GitHub hosts: only checks-os or runner can name one that GitHub does not host` (go-nightly.yml: `only os-pr or os-extra`) · `extra-checks names a task twice on one system` · `extra-checks holds a timeout that is not a whole number of minutes from 1 to 10` (to 60 in go-nightly.yml) · `extra-checks holds paths that are not a list of globs without spaces` · `extra-checks names one task with two different paths` · `extra-checks gives <task> two timeouts on <runner>` | An entry is of the wrong shape, is a flag or holds a space or `=`, names a system that is mistyped or not one GitHub hosts, repeats a task on a system, has a timeout such as `0`, `11`, `5.5` or `"5m"`, has `paths` that are empty or hold a space, or gives one task two sets of `paths`; or two entries of one task, on `ubuntu-latest` and on `runner`'s own label, which are one job, have two timeouts. | Fix the entry. A runner GitHub does not host has to be in `checks-os` or `runner` too; a new label of GitHub's goes into `go-lib/hosted-runners.txt` ([extra-checks](#extra-checks)). |
| `go-lib: refused: extra-checks holds artifact, which only content.yml takes` | An entry names a folder to upload. | Drop the field: go-lib.yml and go-nightly.yml, which refuses it too, upload nothing of an extra-check. |
| `extra-check <task> <runner>: task <task> failed: its output is above` | The task exited non-zero. | Read its output above the line; `task <task>` runs it on any machine. |
| `extra-check <task> <runner>: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod` | The repository pins no task runner. | Pin one. |
| `the caller's tree holds files git does not track: they are listed above` · `gofmt -l . over the caller's tree lists the files above` | On the canary: something wrote into the target's tree before its tests, or a file there is not gofmt's. | Write it under `$RUNNER_TEMP`; if go-run's main is itself unformatted, fix go-run. |
| `static: lint-task <task>: the findings are above` | The `lint-task` target exited non-zero. | Read its output above the line; `task <target>` runs it on any machine. |
| `static: lint-task <task>: no task runner: put task on PATH (tools.lock) or pin it in tools/task.mod` | `lint-task` is set and the repository pins no task runner. | Pin one, or leave `lint-task` empty. |
| `go-lib: refused: lint-task is not a task's name` · `lint-modules and lint-goos are the golangci-lint step's, which lint-task replaces` | The value is a flag or holds a space or `=`, or a setting of the replaced step is set with it. | Name one target, and unset the other two. |
| `static: go vet: module <m>: the findings are above` · `static: golangci-lint: module <m>: the findings are above` · `static: golangci-lint: module <m>: GOOS=<goos>: the findings are above` | vet or lint found something in the domain's packages; with a GOOS, in that system's build of them (`lint-goos`). | Fix the findings above the line. `GOOS=<goos> golangci-lint run` shows a system's findings on any machine. |
| `static: golangci-lint: <command> could not be built for this system: the error is above` · `static: golangci-lint: <module@version> could not be installed: the error is above` | With `lint-goos` set, the pinned golangci-lint could not be built before the lint. | Read the go error above the line; it is the same build `go tool` runs. |
| `static: lint-goos is read by the Linux job of <domain>: this job lints its own system` | A note, not a failure: a static job on a runner of `checks-os` other than Linux. | Nothing. |
| `leaks: gitleaks and hatch could not be fetched: the error is above` · the messages of `content/secrets.sh` | The leak scan's tools did not check out, or the scan found a secret, or the range could not be read. | The messages, and what to do about each, are on [content.md](content.md): the scan is the same one. |
| `static: gragas: the findings are above (gragas: <mode>)` · `static: gragas: gragas fetch failed` | The repository's rule checks found something, or could not fetch their rulebook. With `advisory`, the step is red and the job is not. | Fix the findings, or set `gragas: advisory`. |
| `static: gragas: .gragas/plugins: want 'golangci-lint@<version> sha256:<digest>', got '<line>'` · `.gragas/plugins needs gragas pinned in tools/gragas.mod and golangci-lint in tools/golangci-lint.mod` · `the pinned gragas ships no plugin <plugin>` · `<plugin> could not be added: the error is above` · `<plugin> could not be approved: the error is above` | The repository's plugin list, its pins, or the digest it gives do not fit the pinned gragas. | Fix the line the message names; the digest is the one gragas's `tools.yaml` lists. |
| `static: gragas: gragas is blocking, and the repository pins no gragas (tools.lock or tools/gragas.mod)` | `gragas: blocking` with nothing to run. | Pin gragas, or set `gragas: advisory` or `off`. |
| `workflow-lint: actionlint: the findings are above` · `workflow-lint: zizmor: the findings are above` | A workflow file has a finding. | Fix it; a zizmor finding the repository accepts goes in its own `zizmor.yml`. |
| `deps: go mod verify: module <m>: a module's files differ from its checksum` | A module in the cache was changed after it was fetched. | Re-run with `cache: off`, which fetches every module again, each checked against `go.sum`. If it stays, report it. |
| `deps: go mod download: module <m>: a module could not be fetched, so none was verified: the error is above` | The proxy did not serve a module, or what it served is not what `go.sum` holds, or the restored cache holds a hash for it that is not `go.sum`'s, with nothing fetched. | Read go's error above the line. An outage: run the job again. A checksum mismatch: a run with `cache: off` tells the last two apart. Green there, the cache held the wrong hash; red again, the proxy serves it. Either way do not change `go.sum` to fit; report it. |
| `deps: go mod tidy: module <m>: tidy would change go.mod or go.sum, as above` | The commit's `go.mod` or `go.sum` is not tidy, whatever `prepare` made of it. | `go mod tidy` in that module, and commit both files. |
| `deps: module <m>: the commit could not be read, …` · `deps: module <m>: <file> could not be put back as the commit holds it, …` | `git` could not read the checkout, or `prepare` left it so that a file cannot be written (a lock, say), so what the commit holds is not judged. | Read git's error above the line, and what `prepare` does to the checkout. |
| `deps: govulncheck: module <m>: the findings are above` · `deps: govulncheck: module <m>: GOOS=<goos>: the findings are above` | A dependency, or the Go version, has a known vulnerability the code reaches; with a GOOS, in that system's build of it (`vuln-goos`). | Update it, as govulncheck says. `GOOS=<goos> govulncheck ./...` shows a system's findings on any machine. |
| `deps: govulncheck: <command> could not be built for this system: the error is above` · `deps: govulncheck: <module@version> could not be installed: the error is above` | With `vuln-goos` set, the pinned govulncheck could not be built before the scan. | Read the go error above the line; it is the same build `go tool` runs. |
| `docs: <file>: the link <target> leads nowhere` | A relative link points to no file, read from the file's folder (from the changelog's folder for a changie source). | Fix the link. |
| `api: <symbol>: <change>` | An exported symbol changed incompatibly since the newest tag. | Restore it, or plan the next tag as a major version. |
| `api: module <m>: <tag> is released, but api-next is <next>` | go-release-proof.yml released a tag of the module that `api-next` does not name. | Release `api-next`, or take it out of the caller when the release is another one. |
| `api: module <m>: api-next <tag> is neither a new major version nor a new minor version of a v0 module after <tag>` | A line, not an error: `api-next` allows no change, so the module is compared as before. | Name the tag the next release will carry, or take `api-next` out once it is released. |
| `api: module <m>: <tag> could not be checked out` · `apidiff could not read …` | The tag's tree or the head's could not be read. | Read the log above; a module that does not build at its tag cannot be compared. |
| `build-matrix: target '<t>' is not GOOS/GOARCH` | `build-targets` holds something else. | Use `GOOS/GOARCH`, such as `linux/arm64`. |
| `build-matrix: <target>: go vet: module <m>: …` · `go build: module <m>: …` | The packages do not vet or build for that system. | Fix the code for that system, or its build constraints. |
| `gate: <job> was skipped, but changes said <output>=true` | A job did not run that selection ordered. | A condition in a workflow is wrong; report it here with the run's link. |
| `gate: <job> was cancelled` | A newer push cancelled the run, or a runner was lost. | A newer run is on its way; if not, re-run the job. |
| `gate: <job> failed` | A job of the call failed. | Read that job's message. |
| `gate: <job> is among gate's needs, and changes' plan does not name it` | The plan's run object has no key for a job gate needs, so that job's `if:` read null and it was skipped unjudged. | The plan and the workflow disagree: report it here with the run's link. |
| `gate: changes was skipped, and the pull request is not a draft` · `gate: changes failed` · `gate: changes gave no plan` | changes did not run, or gave nothing to read. | Read the changes job's log. |
| `gate: hunt: a hunt's verdict is always red` | The run was a flake hunt (`run` set). | Read the hunt's counts in its summary. A hunt never proves a change. |
| `budget: <job> took <duration> (budget 10m)` | Not a failure: a job ran over its budget (summary only). | Split the job, as [the budget](#the-10-minute-job-budget-and-how-a-caller-meets-it) says. |

## The workflow's own rules

`go-lib/rules.sh` reads a workflow's text and is red when it breaks one of these, so a change to the
workflow that breaks one is red in this repository before any caller runs it. It reads `go-lib.yml`
by the rules below, and `go-nightly.yml`, `go-release-proof.yml`, `go-release.yml`,
`go-flake-hunt.yml`, `go-golden-update.yml` and `go-tools.yml` by the same rules with the differences their pages list
([go-nightly.md](go-nightly.md#the-workflows-own-rules),
[go-release-proof.md](go-release-proof.md#the-workflows-own-rules),
[go-release.md](go-release.md#the-workflows-own-rules),
[go-flake-hunt.md](go-flake-hunt.md#the-workflows-own-rules),
[go-golden-update.md](go-golden-update.md#the-workflows-own-rules),
[go-tools.md](go-tools.md#the-workflows-own-rules)); the profile is the file's name.

In each of them, and in every other workflow beside them, a key is written plain: with no quotes, no `?` before
it, no space before its colon and not in a `{...}` mapping (its `{` last on the line or not), and with no dash alone on its line, anchor, alias or
tag. A `[...]` closes on the line it opens on. GitHub reads `"if": false` and `if : false` as `if: false`; a rule that reads the text sees no `if:`. The lines
of a script or of a folded `if:` are text, and are not read this way.

For `go-lib.yml`:

- no `concurrency:` (a group set in a called workflow can cancel its caller);
- `permissions: contents: read`, once, at the top; no job sets its own, nothing is `write`, no secret is read (the text `secrets.` or a `secrets:` key, anywhere in the file: so the leak scan's job is `leaks` and its step runs `go-lib/leaks.sh`, which names `content/secrets.sh` where this rule does not read), but for the two of `private-modules`, `modules-app-id` and `modules-app-key`, declared by the file and read by job `modules` alone, as is the app token they mint (go-release-proof.yml keeps the same rule);
- each job's first step refuses a commit it cannot name (its `if` line and `exit 1`) and prints
  `birdtable/ci at <sha>`, and each checkout of go-lib is at `job.workflow_sha`;
- no cache save but npm's, and every setup-go-lib is given `cache: ${{ inputs.cache }}`. npm's save takes
  `steps.node.outputs.path` and `.key`, where its job's `id: node` step is setup-node-npm from go-lib's own
  checkout, and its `if` is exactly the five conditions of
  [Node before prepare](#node-before-prepare) (`steps.node.outcome == 'success'`, a hit that is not
  `exact`, no `target-repository`, a `push`, the default branch), joined by `&&` and nothing else;
- a job that reads the cache asks for a scope that `go-lib/plan.sh` gives go-nightly.yml's `cache-write`, or
  is on go-lib.yml's list of jobs that start cold, `changes` and `os-report` ([The cache](#the-cache)). A
  name on that list whose scope is written, or that reads no cache, is red too;
- in go-lib.yml, go-nightly.yml and go-release-proof.yml, every step that runs `prepare` follows at once
  the setup-node-npm step (`id: node`, from go-lib's own checkout, given `node-version` and
  `node-version-file`), whose `if` is the prepare step's own `&& (inputs.node-version != '' ||
  inputs.node-version-file != '')`;
- in those three, every job that sets up Go with setup-go-lib but the planner (`changes`; `proof` in
  go-release-proof.yml) runs `prepare` after it, `if: inputs.prepare != ''` alone (go-nightly's
  `cache-write` and `cache-write-macos`, `&& inputs.tools-bin != ''` too), so a package that `go:embed`s
  what `prepare` writes loads in each;
- in go-lib.yml, go-nightly.yml, go-flake-hunt.yml, go-release-proof.yml and go-golden-update.yml, every
  job that runs `test.sh`, `extra-check.sh`, `fuzz.sh` or `golden-test.sh` runs `go-lib/userns.sh` in a
  step before it, with no `if`, `LABEL` its job's own `runs-on`, and `RUNNER_OS: ${{ runner.os }}` and
  `RUNNER_ENVIRONMENT: ${{ runner.environment }}` in its `env`
  ([User namespaces on Ubuntu](#user-namespaces-on-ubuntu));
- a job that runs the tests takes its `timeout-minutes` from its matrix entry, as the budget computes it;
- a job that runs the tests runs `actions/test-counts` from go-lib's own checkout after them, and,
  but for `hunt`, gives it `package-line: ${{ inputs.package-line }}` and `runner: ${{ matrix.runner }}`;
- each step that uses `actions/test-counts` gives it `names: ${{ inputs.target-repository == '' }}`, so the log
  lists the tests by name ([test-counts.md](test-counts.md#find-a-test-by-name)), but never another repository's;
- every job but `changes`, `gate` and `os-report` runs when, and only when, the plan's run
  object names it: `if: needs.changes.result == 'success' && fromJSON(needs.changes.outputs.run).<job>`,
  with `always() && ` before it on `parts`, which follows test jobs that may be skipped;
- `gate` has `if: always()` and needs every job but itself and `os-report`;
- `gate` gives its answer before it checks out the caller, and only when `changes` answered everything; the step
  `proof` comes next, with no `if:`, and after it the API call count alone, so no file of the caller's is run there;
- each step that keeps the API call count, known by its name or its `api-calls-` artifact, is the step of
  [api-calls.md](api-calls.md#in-a-job) word for word, `continue-on-error: true` in it, in each workflow read
  here: a count that cannot be uploaded turns no job red;
- the file's first lines point to this page;

- in every workflow and every action of this repository, each `uses:` is plain: `uses: <name>@<ref>` on one line,
  with no quotes and no `{...}`, and in lower case where it names `actions/`. The rules read that form alone;
- in every workflow of this repository, exactly one line is `jobs:` and nothing more, not a comment either. The rules
  by job start there;
- in every workflow of this repository, each job's id is plain: two spaces, a-z, 0-9 and dash, a colon and nothing
  after it, not a comment either. A job with another id is one no rule sees, and the gate would not have to need it;
- in every workflow of this repository, not `go-lib.yml` alone, each `actions/checkout` step sets
  `persist-credentials: false`, so no checkout leaves the token in the clone;
- in every workflow but `public-text.yml`, which checks out no caller's tree, the checkout of birdtable/ci
  is at `.birdtable-ci`, the next step moves it to `$RUNNER_TEMP/birdtable-ci`, and nothing is read from
  `.birdtable-ci/`. A file of ci's in the caller's tree is read by a caller's test that walks it.

A local action is then used by its path from the workspace, `./../../_temp/birdtable-ci/actions/<name>`:
a hosted runner's temp is `_temp` beside the folder that holds the workspace. On the canary,
`go-lib/tree.sh` also holds, on each system the tests run on, that the tree they start in has no file git
does not track and that `gofmt -l .` lists none.

## Tests

Each script under `go-lib/` has cases in `tests/go-lib` (and `tests/deadline`, `tests/proof`,
`tests/os`), each green on the repository and red under its planted break: `bash tests/run.sh go-lib`.
standard-test runs them on every pull request; `tests/go-lib/api.sh` holds a release's cases (the tag before, a new major version). The canary calls `go-lib.yml` on go-run's main
([canary.md](canary.md)), so the workflow itself runs on a real caller before it merges, with
`lint-goos` set to go-run's three systems, and once more with `lint-task: lint`. The canary's run has no range, so `leaks` does not run there;
its scripts are content.yml's, which standard-test's `content` job runs red and green with the real
tools.

## Not built yet

- **Licences** in `deps`.
- **Generated text against its source** in `docs`.
- **Stopping a Windows job's tests at the job deadline** (`taskkill /T`) is untested until it runs on a
  Windows runner.
