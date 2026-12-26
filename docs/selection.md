# Selection: the `changes` action

`changes` reads a pull request's diff and decides what the rest of the run tests. It is the first job of
every hosted run, every other job waits for it, and every job it switches off is named in its output with
the reason. This page is its contract: what it reads, what it decides, how it prints the decision, and the
ten rules that make every doubt run more rather than less.

> **Status: design.** This page is the contract the action is built to. Where the action and this page
> disagree once it lands, the action is wrong.

```
  pull request ──▶ changes ──┬──▶ unit <domain>  (one job per domain, over the reached packages)
  (base, head,   (the diff,  ├──▶ race <domain>
   labels)        the graph, ├──▶ static <domain>
                  the rules) ├──▶ os-leg <runner> (the same packages on Windows, macOS)
                             ├──▶ docs · deps · api · build-matrix · live · golden · e2e
                             └──▶ verdict  (red on any skip that changes did not order)
```

## Contents

- [How it decides, in one paragraph](#how-it-decides-in-one-paragraph)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [The domains file](#the-domains-file)
- [How each changed file is sorted](#how-each-changed-file-is-sorted)
- [From files to packages: the selector](#from-files-to-packages-the-selector)
- [Which systems: the `os` output](#which-systems-the-os-output)
- [Labels](#labels)
- [The reason output, line by line](#the-reason-output-line-by-line)
- [The fail-safe rules, each with a worked example](#the-fail-safe-rules-each-with-a-worked-example)
- [Failure messages](#failure-messages)

## How it decides, in one paragraph

`changes` lists the files the pull request changes against its base. It sorts each file into one kind:
tree-wide, Go code, package data, a whole-tree check's input, dependencies, documents, non-code, another
file in a package, or something it cannot place. Any tree-wide or unplaceable file means **everything**
runs. A whole-tree check's input (a lint configuration, an API listing) runs that one check over the whole
tree, and no test. Otherwise the changed packages, and
every package that imports them, tests included, are the **reached** packages. Each reached package is
placed in its domain, and each domain with a reached package gets its own unit job. The same package list
goes to every operating system the preset requires. Documents run the docs job and the tests that read
documents. Non-code runs nothing but the public-text check. Before any of that, ten fail-safe rules can
turn the answer into "everything", and nothing can turn it back.

## Inputs

Every reusable workflow of this repository accepts these settings and passes them to the action unchanged.
A caller sets them in the `with:` block of its workflow file.

**Lists.** A list of globs is a multi-line string: one glob a line, blank lines and lines starting with `#`
ignored. A list of runners or of targets is a JSON list, because it becomes a job matrix. Globs use the
`**` and `*` of `git ls-files ':(glob)…'`: `*` stays inside one folder, `**` crosses folders.

**A caller's list of globs adds to the default; it never replaces it.** No setting can remove a built-in
entry. And a glob a caller adds never takes a file out of its package: a file that has an [owning
directory](#the-owning-directory) and matches a caller's own `docs`, `deps`, `whole-tree-checks` or
`non-code` glob is placed by that row **and** counted as a change to its package (row 8). So no setting can
narrow what the standard treats as tree-wide or as code. The built-in defaults keep their rows: a package's
`README.md` is a document, a `.golangci.yml` a lint input.

The lists of runners, `os-pr` and `macos`, are different: they are defaults a caller may narrow. See [Which
systems](#which-systems-the-os-output).

| Input | Type and allowed values | Default | Who changes it, and why | Example |
|---|---|---|---|---|
| `select` | `auto` · `domain` · `package` · `module` · `paths` · `off` | `auto` | A repository whose tests reach across packages in ways the import graph cannot see sets `module`. `off` is for a repository that wants every run whole. | `select: module` |
| `select-command` | string: a command that prints the reached packages, one import path a line | empty: the built-in selector (`go list` over each module, tests included) | A repository that already has a selector of its own, with policy the import graph cannot see. Its contract is [below](#a-selector-of-your-own). | `select-command: task select` |
| `domains-file` | path to a file of `<domain> <path>` lines, slowest domain first | `.github/ci/domains.txt` | A repository that keeps its domains elsewhere. | `domains-file: gate/domains.txt` |
| `race-file` | path to a file of packages, one a line, relative to the repository root | empty: race runs on every reached package | A repository whose race run is too slow for every package. | `race-file: gate/race.txt` |
| `modules` | JSON list of module folders | `["."]` | A repository with more than one Go module. | `modules: '[".", "tools/gate"]'` |
| `tree-wide` | list of globs | `go.mod`, `go.sum`, `**/go.mod`, `**/go.sum`, `tools/**`, `Taskfile.yml`, `Makefile`, `.github/**`, the domains file, the race file | A repository adds the files every package is built or run through: its own hooks, shared fixtures, a generator's input. A file that only one check reads belongs in `whole-tree-checks` instead. | `tree-wide: \| hooks/**` |
| `whole-tree-checks` | map of check name to globs: one `<check> <glob>` pair a line | `lint .golangci*` and `api api/**` | A repository whose check reads files of its own over the whole tree: a contract file, a schema the code is held to. go-lib adds its own `extra-check:<task>` lines for the `extra-checks` entries with `paths`; such a match places no file. A match runs that check over the whole tree and does not, by itself, run any test. The check `lint` is the static job's lint, `api` the api job; any other name is the repository's own extra job, which reads it from [`checks`](#outputs). | `whole-tree-checks: \| contracts contracts/**` |
| `non-code` | list of globs | `CHANGELOG.md`, `.changes/**`, and images (`**/*.png`, `**/*.jpg`, `**/*.jpeg`, `**/*.gif`, `**/*.svg`, `**/*.webp`, `**/*.ico`); an image under `testdata/` or embedded by a package is package data first | A repository that keeps other files no test reads. A glob that could match code is [refused](#failure-messages). | `non-code: \| docs/brand/**` |
| `docs` | list of globs | `docs/**`, `**/*.md` | A repository whose documents live elsewhere. | `docs: \| guide/**` |
| `docs-tests` | list of packages (`./path`) whose tests read documents | empty | A repository with a test that holds a document to the code (a command reference, a generated table). | `docs-tests: \| ./internal/register` |
| `deps` | list of globs | `go.mod`, `go.sum`, `**/go.mod`, `**/go.sum`, `tools/**` | A repository with another lockfile. | `deps: \| Package.resolved` |
| `live-paths` | list of globs or domain names | empty: the live job type is off | A repository with tests that need a real system (root, accounts, mounted volumes). | `live-paths: \| live` |
| `golden-paths` | list of globs or domain names | empty: off | A repository with golden-file suites. | `golden-paths: \| testdata/golden/**` |
| `e2e-paths` | list of globs or domain names | empty: off | A repository with browser or journey tests. | `e2e-paths: \| web/**` |
| `os-pr` | JSON list of runners | `["ubuntu-latest", "windows-latest"]` | A repository that adds runners (an arm64 runner, say), or one with no system-specific code that narrows the list. A default, not a floor: nothing refuses a shorter list. | `os-pr: '["ubuntu-latest", "windows-latest", "ubuntu-24.04-arm"]'` |
| `os-label` | JSON list of runners | `["macos-latest", "windows-latest"]` | A repository whose `ci:os` should add fewer systems (macOS alone, say) or others. The label only widens: a runner already in `os` stays. | `os-label: '["macos-latest"]'` |
| `label-implies` | JSON object: a `ci:` label to the list of `ci:` labels it also gives | `{}`: none | A repository whose `ci:full` proof should also run macOS and race on every domain. Read once, from the pull request's own labels: a label a mapping gives maps nothing further. A key or a value that is not a `ci:` label, or a shape that is not an object of lists, is refused. | `label-implies: '{"ci:full": ["ci:os", "ci:race-all"]}'` |
| `macos` | `always` · `auto` · `label` · `never` | `always` | Set by the preset: libraries `always`, tools `label`. A caller may set any value; nothing refuses it. | `macos: label` |
| `build-targets` | JSON list of `GOOS/GOARCH` | `[]`: no build matrix | A repository that ships for several systems and wants each built when OS code is reached. | `build-targets: '["linux/amd64", "darwin/arm64", "windows/amd64"]'` |
| `batch-branch` | glob of branch names | empty: no branch is a batch | A repository that lands several pull requests together through a batch branch. | `batch-branch: drain-*` |
| `labels` | JSON list of label names | filled in by the workflow | Nobody. The workflow passes the pull request's labels. Text from the pull request: see [below](#text-from-the-pull-request). | |
| `event` | the event name | filled in by the workflow | Nobody. | |
| `base`, `head` | 40 hex characters | filled in by the workflow | Nobody. `base` is the pull request's base commit, `head` the commit under test. | |
| `head-ref` | branch name | filled in by the workflow | Nobody. Read only against `batch-branch`. Chosen by whoever opens the pull request, a fork included: see [below](#text-from-the-pull-request). | |

### A selector of your own

**The command is the base commit's.** `changes` checks the base commit out into a folder of its own and runs
`select-command` there. So the command, and every script, program or file it runs or reads from its own
folder, is the version the pull request was opened against, as the domains file is ([rule 7](#rule-7)). A
pull request that changes the selector is judged by the old one. The command reads the head through:

- `CI_HEAD_DIR`: the path to the head commit's tree, the checkout every other job tests;
- `CI_BASE`, `CI_HEAD`: the two commits, 40 hex;
- `CI_CHANGED`: the path to a file that holds the changed files, NUL-separated (the same list `changes` read).

It prints the reached packages, one full import path a line, and exits 0. Every line must be an import
path inside one of `modules`. Anything else (a non-zero exit, no line at all while Go code changed, a line
outside the modules) is read as "the selector failed" and runs everything ([rule 2](#rule-2)). A pull
request that adds `select-command` together with its selector runs everything: its workflow file changed,
and the base has no selector to run.

**A selector can only add.** Its answer is joined with the packages that rows 2, 3 and 8 of the sorting
name directly: it can add packages to them, never remove one. A selector that prints only its own package
still leaves every package the pull request changed in the run.

## Outputs

| Output | Type | Meaning | Example |
|---|---|---|---|
| `skip` | `true` · `false` | Nothing runs but public-text. True only when every changed file is non-code and no rule asked for everything. | `false` |
| `full` | `true` · `false` | Everything runs: every domain, every package, every job type the preset has. `reason` names the rule that decided it. | `false` |
| `test` | `true` · `false` | The unit job runs (and its OS legs). | `true` |
| `static` | `true` · `false` | The static job runs: on the reached domains, or on every domain when `checks.lint` is true. | `true` |
| `docs` | `true` · `false` | The docs job runs. | `false` |
| `deps` | `true` · `false` | The deps job runs. | `false` |
| `api` | `true` · `false` | The api job runs (a library's exported API against its last tag). True when a non-test `.go` file changed, when `checks.api` is true, or `full`. | `true` |
| `checks` | JSON object: one key per check in `whole-tree-checks`, each `true` · `false` | The whole-tree checks a changed file switched on. A job reads its own key: `fromJSON(needs.changes.outputs.checks).contracts`. Every check is a key, so a misspelt name reads as missing, not as `false`, and the verdict holds it as a skip `changes` did not order ([rule 8](#rule-8)). | `{"lint": true, "api": false, "contracts": false}` |
| `pkgs` | string of `./path` entries, space-separated | The reached packages. Empty with `full=true` means the whole of each module. | `./internal/clock ./internal/jobs` |
| `domain-pkgs` | JSON object: domain name to `./path` entries, space-separated | Each domain's reached packages, which its unit, os-leg, race and static jobs run over. `{}` on a whole-tree run, and a domain missing from it (or one the paths grain places, whose lines are globs) runs every package it holds. | `{"kernel": "./internal/clock ./internal/jobs"}` |
| `domains` | JSON list of domain names | The matrix of the unit and static jobs, in the domains file's order (slowest first). | `["app", "kernel"]` |
| `domain-parts` | JSON object: domain name to a number above 1 | The domains the file splits with `parts=N`, whether or not this change reaches them. `{}` when none is. | `{"live": 3}` |
| `race-parts` | JSON list of domain names | The matrix of the race job: the domains holding a reached package that is on the race list. | `["kernel"]` |
| `os` | JSON list of runners | The OS legs this change needs. Empty when the diff reaches no code. See [Which systems](#which-systems-the-os-output). | `["ubuntu-latest", "windows-latest", "macos-latest"]` |
| `targets` | JSON list of `GOOS/GOARCH` | The build matrix: `build-targets` when a reached package has OS-specific files, otherwise empty. | `[]` |
| `live` | `true` · `false` | The live job runs: a changed file matches `live-paths`, or a reached package is in a domain it names, or `full`. | `false` |
| `golden` | `true` · `false` | The same, for `golden-paths`. | `false` |
| `e2e` | `true` · `false` | The same, for `e2e-paths`. | `false` |
| `reason` | text, several lines | One line per job: "runs, for …" or "left out". Also written to the job summary. Text from the pull request in it is [escaped](#text-from-the-pull-request). See [the reason output](#the-reason-output-line-by-line). | |

Every job in a shared workflow is switched by exactly one of these outputs, and `verdict` reads them: a job
that was skipped while its output said it should run is red ([rule 8](#rule-8)).

With `full=true`: `test`, `static`, `docs`, `deps` and `api` are all true, `domains` is every domain, `race-parts`
is every domain that holds a race-list package (every domain when there is no race file), `os` is every
runner the preset has, `targets` is `build-targets`, every key of `checks` is true, and each of `live`,
`golden`, `e2e` is true when its paths are set.

### Text from the pull request

Three inputs carry text that whoever opens or labels the pull request chooses: the changed file names (any
byte but NUL, a newline included), `head-ref` (a fork picks its own branch name) and `labels`. None of it
may become a command, or a line of `$GITHUB_OUTPUT` that `changes` did not write:

1. **Every value from the pull request reaches a script through `env:` or a file,** never through `${{ }}`
   inside `run:`. The action reads its inputs as environment variables, and no shared workflow writes
   `${{ github.head_ref }}`, a label or a title into a script.
2. **A multi-line output is written with a delimiter drawn at random for each run,** so no file name can
   close it early and forge a line such as `skip=true`.
3. **A changed path holding a newline or another control character runs everything** ([rule 3](#rule-3)).
   Such a path, a branch name and a label are printed escaped wherever `changes` prints them: a newline as
   `\n`, a tab as `\t`, a backslash as `\\`, any other control byte as `\xHH`.

## The domains file

A domain is a group of packages that test together in one job. The file is small and lives in the
repository, by default at `.github/ci/domains.txt`:

```
# <domain> <path> [parts=N], slowest domain first
live    service/... parts=3
live    sandbox/...
core    ...
```

- One `<domain> <path>` pair a line. `#` starts a comment line. Blank lines are ignored.
- A line may end `parts=N`, N from 1 to 20: [go-lib](go-lib.md#parts-a-domain-in-n-jobs) runs that domain's
  tests as N jobs. One line gives it for the whole domain; two lines of one domain that give different
  numbers are an error. A domain that takes parts is named with letters, digits, `.`, `_` and `-` alone.
  The `package` grain reads no domains file, so it has no parts.
- A path is relative to the repository root, without `./`. A path ending `/...` holds that package and every
  package under it; `...` alone holds every package. A path without `/...` holds that one package.
- **The longest matching path wins.** Above, `service/run` is in `live`, everything else in `core`. Two lines
  with the same path and different domains are an error.
- The order of first appearance is the order the jobs are queued, so the slowest domain goes first.
- **Every package is in exactly one domain.** A repository's own test should fail when a new package is not
  placed ([rule 9](#rule-9)); `changes` itself runs everything when it meets a package no line holds.
- The file is read **from the base commit**, and it is tree-wide: a pull request that changes it runs
  everything ([rule 7](#rule-7)).

With no domains file, `select: auto` means `package`, and every reached package runs in one domain named
`all`.

### The grains

| `select` | What is selected | When to use it |
|---|---|---|
| `auto` | `domain` when the domains file exists at the base commit; otherwise `package` for a Go repository (a `go.mod` in the root or in `modules`) and `paths` for any other. | The default. |
| `domain` | Reached packages, each in its domain, one job per domain. A missing domains file is an error. | A large tree, or one where some packages need expensive set-up. |
| `package` | Reached packages, all in one domain, `all`. | A small tree. |
| `module` | Code or not. Any Go code change runs every package of the modules. | Tests that reach across packages in ways the graph cannot see. |
| `paths` | No graph: the domains file's paths are globs, and a domain runs when a changed file matches one of its globs. A changed file no glob matches runs everything. | A repository that is not Go. |
| `off` | Everything, always, except that a draft still runs only public-text. | A repository that wants no selection. |

## How each changed file is sorted

Each changed file is put in the **first** kind it matches, top to bottom. Then the run is decided by the
widest kind present: one tree-wide or unplaceable file runs everything, whatever the other files are.

| # | Kind | Matches (each list is a setting, with these defaults) | What runs |
|---|---|---|---|
| 1 | Tree-wide | `tree-wide` | Everything. |
| 2 | Go code | any `.go` file, wherever it is | unit and race for its package and every package that imports it, each in its domain; static on those domains; the build matrix if a reached package has OS-specific files; api. |
| 3 | Package data | a file under a `testdata/` folder, or a file a package embeds (`go list`'s `EmbedFiles` and `TestEmbedFiles`, at the base or the head) | As a change to the package that owns it ([the owning directory](#the-owning-directory)). An embedded file: the package that embeds it. |
| 4 | Whole-tree check inputs | `whole-tree-checks` | That check, over the whole tree. No test, no OS leg. |
| 5 | Dependencies | `deps` | The deps job. Its defaults are also tree-wide (row 1), so by default they run everything too. |
| 6 | Documents | `docs` | The docs job, and unit over the `docs-tests` packages. No other test, no OS leg. |
| 7 | Non-code | `non-code` | Nothing but public-text. |
| 8 | Other files in a package or module | any other file that has an [owning directory](#the-owning-directory) | As a change to the package that owns it; for a module root that is not a package, every package of that module. |
| 9 | Anything else | a file no row above places | Everything. |

A file in rows 1 to 3 or 5 to 9 that also matches a `whole-tree-checks` glob switches that check on as
well: a `.go` file under `api/` runs its tests and the api check. Only row 4 places a file by its check
alone.

### The owning directory

A file that is not Go belongs to the nearest package above it, inside its module. To find it, `changes`
walks up from the file's folder, one folder at a time, and stops at the first that:

- holds a `go.mod`: the module root. The file belongs to **that module**, and every package of the module
  runs, whether or not the root is itself a package. A file loose in a module (a script, a shared fixture)
  may be read by any of its tests;
- or, below the module root, holds a `.go` file at the base or the head that Go builds as part of a package
  (not a folder Go ignores: `testdata`, or a name starting with `.` or `_`): the file belongs to **that
  package**.

The walk never leaves the repository. A file outside every module, or under a module that is not in
`modules`, has no owning directory: row 9, everything.

Take a repository with `modules: '[".", "tools/gate"]'` and these folders:

```
go.mod
shell/shell.go
shell/conf/plugins/fish.yaml         ← walks up: conf/plugins, conf, shell; shell holds shell.go
shell/testdata/golden/prompt.txt     ← walks up: golden, testdata (ignored), shell
tools/gate/go.mod
tools/gate/rules/default.yaml        ← walks up: rules, gate; gate holds go.mod
scripts/release.sh                   ← walks up: scripts, the root; the root holds go.mod
```

- `shell/conf/plugins/fish.yaml` belongs to `./shell` (row 8): the package `./shell` and its importers run.
- `shell/testdata/golden/prompt.txt` is package data of `./shell` (row 3).
- `tools/gate/rules/default.yaml` belongs to the module `tools/gate` (row 8): every package of that module
  runs, and nothing of the root module.
- `scripts/release.sh` belongs to the root module (row 8): every package of the root module runs, and
  nothing of `tools/gate`.

A few consequences, each held by a fixture in `tests/changes/`:

- `docs/mark/logo.go` is Go code (row 2), not a document. A folder never decides on its own.
- `internal/clock/testdata/logo.png` is package data (row 3), not a non-code image.
- `internal/clock/README.md` is a document (row 6) unless the package embeds it, when it is package data.
  A test that reads a document from disk without embedding it is what `docs-tests` is for.
- `internal/clock/schema.json`, neither embedded nor a document, is another file in a package (row 8). With
  `whole-tree-checks: | contracts **/schema.json`, it runs the `contracts` check **and** still counts as a
  change to `./internal/clock`: a caller's glob adds a check, it never takes a file out of its package.
- `.golangci.yml` alone runs the lint over every domain (row 4) and no test. `api/clock.txt` alone runs the
  api job and no test.
- `go.sum` alone runs everything (row 1) and the deps job (row 5).
- A file renamed from `internal/clock/x.go` to `docs/x.md` counts under both names: a change to Go code
  and an added document.
- A `testdata/` folder whose parent holds no `.go` file belongs to the next package up, or to the module.

## From files to packages: the selector

The built-in selector, for each module in `modules` (a [selector of your own](#a-selector-of-your-own)
takes the place of steps 1 and 3, and its answer is joined with step 2's):

1. Reads the import graph with `go list -deps -test -json ./...` at the head commit, once for each system
   a run tests, and joins the reads: linux/amd64, windows/amd64 and darwin/arm64, each with cgo on and off,
   and each `build-targets` entry. `go list` keeps only the files that build for its system, so a package
   that imports a changed one from a `_windows.go` file is seen only in the Windows read.
2. Takes the changed packages: those rows 2, 3 and 8 of the sorting name. A file row 8 gives to a module
   names every package of that module.
3. Adds every package that imports a changed package, directly or not, counting test imports.
4. Reports each as `./path` from the repository root.

A changed package that exists at the base and on no system at the head (deleted or moved) cannot be
followed in the head's graph, so it runs everything. A package the graph cannot load runs everything. Then each reached
package is placed in its domain.

## Which systems: the `os` output

`os` is empty when the diff reaches no code (documents, non-code). Otherwise it is `os-pr`, plus
`macos-latest` when:

| `macos` | macOS is in `os` when |
|---|---|
| `always` | always (go-lib's default) |
| `auto` | a reached package has a darwin-specific file (`_darwin.go`, `_unix.go`, or a `//go:build` line naming darwin or unix), or `full` |
| `label` | the pull request carries `ci:os` |
| `never` | never, unless the pull request carries `ci:os` and `os-label` holds `macos-latest` (labels only widen) |

`ci:os` also adds each runner of `os-label` that `os` lacks (by default `macos-latest` and
`windows-latest`). Every entry of `os` tests the same `pkgs`: one
selection for every system.

**The lists are defaults, not floors.** A caller may narrow them (`os-pr: '["ubuntu-latest"]'`,
`macos: label`). Nothing refuses it, the narrowing is in the caller's file where a review sees it, the
`os` reason line prints the list in force, and the nightly still runs every system. The platform's
OS-abstraction libraries (the go-* libraries and hatch) keep all three systems: their own required checks
hold them there, and the weekly sweep flags such a library whose caller narrows its list. Another Go
repository sets its own list.

## Labels

Labels only widen a run. No label, title or commit message narrows one.

| Label | Effect |
|---|---|
| `ci:full` | `full=true`: the whole tree, on the systems the preset already runs. It adds no system, unless the caller's `label-implies` maps it to `ci:os` or `ci:race-all`. |
| `ci:os` | Adds each `os-label` runner missing from `os` (by default macOS and Windows), over the same packages. |
| `ci:race-all` | `race-parts` is every domain with a reached package, whatever the race file says. |

A label is read when a run starts, and adding one starts no run: a test caller does not listen to
`labeled` ([own-ci.md](own-ci.md#the-test-caller)). Put the label on before the last push, or take the
pull request to draft and ready again. A drain is opened as a draft, gets its labels, and is then
marked ready.

## The reason output, line by line

`changes` prints one block, in the run log and in the job summary. Every job of the workflow has a line, so
the run says in one place what was tested and what was left out. An example, for a change to one file:

```
changed: internal/kernel/clock.go
unit kernel, static kernel: runs, for ./internal/kernel
unit app, static app: runs, for ./internal/jobs ./internal/watch
unit cli, static cli: left out
race kernel: runs, for its packages in .github/ci/race.txt
race app: left out
os: runs on ubuntu-latest windows-latest macos-latest, for the same packages
vet and build: left out
api: runs, for internal/kernel/clock.go
docs: left out
deps: left out
live: left out
changes: skip=false full=false test=true static=true docs=false deps=false api=true checks=none
```

| Line | Form | Says |
|---|---|---|
| first | `changed: <file> <file> …` | The changed files, sorted, space-separated, each [escaped](#text-from-the-pull-request). Over 50 files: the first 50 and `… and <n> more`. |
| first, instead, when `full` | `changes: everything runs: rule <n>: <why>` | The rule that decided, with its detail. When several rules decide, each one, `; `-separated. |
| or, when `full` | `changes: everything runs: tree-wide: <file>` | A tree-wide file changed (row 1 of the sorting). Several reasons are `; `-separated, as above. |
| or, when `full` | `changes: everything runs: select is off` | The caller set `select: off`. |
| label | `label <name>: <what it switched on>` | One line per label that changed the answer. |
| unit and static | `unit <domain>, static <domain>: runs, for <pkgs>` or `: left out` | One line per domain, in the domains file's order. With `full`: `runs, for everything`. |
| race | `race <domain>: runs, for its packages in <race file>` or `: left out` | One line per domain. With no race file: `runs, for <pkgs>`. |
| os | `os: runs on <runners>, for the same packages` or `os: left out: no code reached` | |
| vet and build | `vet and build: runs, for <files with OS code>` or `: left out` | Only when `build-targets` is set. |
| api, docs, deps | `<job>: runs, for <the files that switched it on>` or `: left out` | |
| whole-tree checks | `check <name>: runs, over the whole tree, for <files>` or `: left out` | One line per check of the repository's own, in `whole-tree-checks` order. `lint` is reported on the static lines (`static <domain>: runs, for everything (lint: .golangci.yml)`), `api` on the api line. |
| live, golden, e2e | `<job>: runs, for <the file or domain>` or `: left out` | Only for the job types the caller switched on. |
| last | `changes: skip=… full=… test=… static=… docs=… deps=… api=… checks=<the names switched on, or none>` | The switches, for a reader who wants them in one line. |

## The fail-safe rules, each with a worked example

A wrong "left out" is the one mistake selection can make that matters, so every rule fails toward running
more. The backstop is the nightly whole-tree run: a package selection wrongly left out is found within a
day, and the miss becomes one more fixture here.

<a id="rule-1"></a>
### 1. The diff cannot be read, or is empty: everything runs

`changes` runs `git diff --name-only --no-renames -z <base> <head>` into a file, then reads the file. It
never reads the diff through a pipe, so a large diff cannot be cut short by a closed pipe.

> The base commit is missing from a shallow checkout, so `git diff` exits 128.
>
> ```
> changes: everything runs: rule 1: the diff could not be read (git diff exited 128)
> ```

An empty diff (a pull request that changes nothing, or a base equal to the head) is treated the same:
`rule 1: the diff is empty`.

<a id="rule-2"></a>
### 2. The selector fails, or prints nothing that can be read: everything runs

> `go list` fails because a changed file does not parse.
>
> ```
> changes: everything runs: rule 2: the selector exited 1
> ```
>
> A selector of the repository's own prints `example.com/other/pkg`, which is in no module of this
> repository: `rule 2: the selector printed a path outside the modules (line 3)`. It prints nothing while Go
> code changed: `rule 2: the selector printed no package`.

<a id="rule-3"></a>
### 3. A file no rule places, or a package no domain holds: everything runs

> In a repository whose only module is `lib/`, a pull request adds `scripts/release.sh`, which is in no list
> and under no module.
>
> ```
> changes: everything runs: rule 3: no rule places scripts/release.sh
> ```
>
> A pull request adds a file whose name holds a newline, `internal/a` then `skip=true`:
> `rule 3: the path internal/a\nskip=true holds a control character`.
>
> A pull request adds the package `internal/newthing`, and the domains file has no line for it:
> `rule 3: no domain holds ./internal/newthing`. A pull request deletes the package `internal/old`:
> `rule 3: ./internal/old is gone from the head, so its importers cannot be read`.

<a id="rule-4"></a>
### 4. Not a pull request, a batch, or `ci:full`: everything runs

Selection narrows only an ordinary pull request. A push, a schedule, a dispatch, the merge queue, a pull
request whose branch matches `batch-branch`, and a pull request labelled `ci:full` all run everything.

> A pull request from the branch `drain-0412` in a repository with `batch-branch: drain-*`:
>
> ```
> changes: everything runs: rule 4: a batch (drain-0412)
> ```
>
> A nightly: `rule 4: the event is schedule`. A labelled pull request: `rule 4: labelled ci:full`.

<a id="rule-5"></a>
### 5. A tool that exits with an error is never read as "no match"

Every tool's exit status is checked on its own. `grep` exits 1 for "no match" and 2 for an error, and only 1
may switch a job off. No status is lost in a pipe: every command whose answer decides something runs on its
own, with its output in a file.

> A broken `grep` on the runner's `PATH` exits 2 for every call. With `macos: auto`, `grep` reads a reached
> package's `.go` files for a build line naming darwin or unix:
>
> ```
> changes: everything runs: rule 5: grep exited 2 while reading internal/watch/watch.go
> ```

<a id="rule-6"></a>
### 6. A file is judged by its kind and place, never by its folder alone

Anything under `testdata/` is code. A `.go` file is code wherever it is. A renamed file counts under both its
old and its new name.

> A pull request adds `docs/mark/mark.go`. It is under `docs/`, but it is Go code:
>
> ```
> changed: docs/mark/mark.go
> unit marks, static marks: runs, for ./docs/mark
> ```
>
> A pull request moves `internal/clock/clock.go` to `docs/clock.md`: both names count, so the package
> `./internal/clock` is changed as well as the document. If that was the package's last `.go` file, the
> package is gone from the head, and rule 3 runs everything.

<a id="rule-7"></a>
### 7. The settings are read from the base commit, and a change to them is tree-wide

The domains file and the race file are read from the base commit, and `select-command` runs in a checkout
of the base commit ([its contract](#a-selector-of-your-own)). The caller's workflow file, which holds the
`with:` block, is under `.github/`, so changing it runs everything. A selector's answer can only add to the
packages the pull request changes. A pull request cannot talk its way out of its own tests.

> A pull request moves `internal/kernel` from the domain `kernel` to a new domain `fast`, and changes
> `internal/kernel/clock.go` in the same diff.
>
> ```
> changes: everything runs: rule 7: the domains file changed (.github/ci/domains.txt)
> ```

<a id="rule-8"></a>
### 8. The verdict is red when a job was skipped that `changes` did not order skipped

A skip is never taken on trust from GitHub. The verdict compares each job's result with the output that
switches it.

> `changes` said `test=true` and `domains=["kernel"]`, but the `unit` job shows as skipped because a
> condition in the workflow was wrong.
>
> ```
> verdict: red: unit was skipped, but changes said test=true
> ```

<a id="rule-9"></a>
### 9. Every package is in exactly one domain

A repository with a domains file keeps a test that fails while any package is unplaced or placed twice.
`changes` holds the same rule at run time (rule 3).

> A pull request adds `internal/cache` and no domains line. The repository's own domains test fails:
>
> ```
> --- FAIL: TestEveryPackageIsInOneDomain: internal/cache is in no domain
> ```

<a id="rule-10"></a>
### 10. Labels only widen a run

No label, title, commit message or branch name narrows a run. The only inputs that can narrow are the
settings, which are read as rule 7 says.

> A pull request labelled `skip-tests` and titled `[skip ci] docs only` that changes `internal/clock/clock.go`:
>
> ```
> changed: internal/clock/clock.go
> unit kernel, static kernel: runs, for ./internal/clock ./internal/jobs
> ```

## Failure messages

`changes` fails its own job, which turns the verdict red, only when its settings are wrong. A wrong diff,
a failed selector or an unplaced file never fail it: those run everything.

| Message | Cause | What to do |
|---|---|---|
| `changes: refused: non-code glob <glob> matches <path>, which is code` | A `non-code` glob matches a `.go` file, package data, a tree-wide file or a workflow, at the base or the head. | Narrow the glob, for example `docs/brand/*.png` in place of `docs/**`. |
| `changes: refused: <domain> and <domain> both hold <path>` | Two lines of the domains file have the same path. | Keep one. |
| `changes: refused: select is domain, and <file> does not exist at the base commit` | `select: domain` with no domains file. | Add the file in one pull request (it runs everything), or use `auto`. |
| `changes: refused: <input> is not one of <values>` | A setting has a value it does not allow. | Use one of the listed values. |
| `changes: refused: whole-tree-checks line <n> is not "<check> <glob>"` | A line of `whole-tree-checks` has no name, or no glob, or a name that is not lowercase letters, digits and `-`. | One check name and one glob a line. |
| `changes: refused: <input> is not a JSON list` | `os-pr`, `modules`, `build-targets` or `labels` does not parse. | Quote the JSON in YAML: `os-pr: '["ubuntu-latest"]'`. |
| `changes: refused: base is not 40 hex characters` | The workflow passed a short or empty base. | A caller never sets `base`; report it as a bug in this repository. |
