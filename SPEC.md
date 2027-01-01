# The CI standard

This repository holds the CI that every birdtable repository calls: reusable workflows, the actions they
are built from, and their tests. This page is the standard those pieces implement. It is written for a
reader who has never seen the repositories that call it.

> **Status: design, under review.** Only the pieces under [What is here today](#what-is-here-today) are
> built. Each other piece is built to this page; a piece that disagrees with it is wrong, and a change to the
> standard changes this page first.

## What is here today

- `.github/workflows/public-text.yml`: a called workflow that reads the text a pull request would publish and is red on a home folder path, a personal email address, an internal id, a private repository's link or a secret. Its patterns are `public-text/patterns.json`. Its page: `docs/public-text.md`.
- `actions/setup-go-lib/`: Go, a cache read on every run and written only from main, and tools pinned by sha256. Its page: `docs/setup-go-lib.md`.
- `actions/verdict/`: the run’s one red or green, from its `needs`. Its page: `docs/verdict.md`.
- `actions/test-counts/`: one red or green for a `go test -json` file, red on a failed or skipped test, a build failure, a test or package that never ended, a package with no passing test (a package with no test files included, unless `no-test-packages` names it), a non-zero `go test` exit with every package green, or no test passed. Its page: `docs/test-counts.md`.
- `actions/validate-sha/`: checks out a full commit sha an input names, refusing anything else, and by default a commit not on main, before anything is fetched. Its page: `docs/validate-sha.md`.
- `actions/tree-proof/`: the `release-proof` lookup. It finds the green whole-tree run that proves a commit's tree among the repository's own runs of `workflow-paths` (a batch, a push to main, the nightly or a merge queue's run, and a `label` run only when listed, holding `proved-tree-<tree>`), refuses a `sha` whose tree is not the tag's, and answers in named outputs. Its page: `docs/tree-proof.md`.
- `.github/workflows/content.yml`: the `content` preset, a called workflow for a repository of rules, configuration or documents. It runs the repository's prepare script and validate command, checks its Markdown links offline with lychee, and scans the commits a run brings for secrets with hatch and gitleaks, by the base's rules. Its scripts are `content/`. Its page: `docs/content.md`.
- `.github/workflows/make-lib.yml`: the called workflow for a repository built with make, whatever its language. It runs the repository's make targets, each row of them in order on the GitHub-hosted runner it names, with at most `macos-max-parallel` macOS runners at once, and scans its lockfiles with OSV-Scanner on every run. Its scripts are `make-lib/`. Its page: `docs/make-lib.md`.
- `.github/workflows/go-nightly.yml`: the go-lib preset's nightly. It runs the whole tree on every runner, with race over every package, shuffle, fuzz and the vulnerability scan, and is skipped when main has not moved, except for the scan. Its page: `docs/go-nightly.md`.
- `actions/nightly-report/`: the nightly's red nights on one standing issue, and the keeper of its schedule. It is called at `@main` and checks it was loaded at main, or at a full commit. Its page: `docs/nightly-report.md`.
- `.github/workflows/go-release-proof.yml`: the go-lib preset's release proof. It runs validate-sha on main, tree-proof for the tag's tree and `os-proof`, then build and api, with no test run and nothing written. Its page: `docs/go-release-proof.md`.
- `.github/workflows/go-release.yml`: a Go program's release build from a tag. It runs validate-sha on main and tree-proof for the tag's tree, builds the release twice to the same bytes (a macOS or Windows engine the caller declares is built once on a tag, and twice in the caller's nightly dry run), runs it on each system named (a Windows engine built on Linux is started on Windows in a dry run alone, and a tag's `check` says so), and hands the assets and the notes back as one artifact. Where the caller sets `attest`, its `sign` job signs the assets on a release's tag, and nothing is published unsigned. On the tag itself, once every job before it is green, its `publish` job creates the release from them and reads it back (section 9 says what each may write). Its scripts are `go-lib/release-*.sh`. Its page: `docs/go-release.md`.
- `.github/workflows/go-golden-update.yml`: a Go program's golden files, written by hand at a branch's head on Linux. It refuses a branch, package or pattern that is not plain, resolves the branch on the caller's repository to exactly one commit, runs `go test -count=1 -run <pattern> <package> -update` there, and uploads each changed file and one diff as an artifact. It pushes nothing: `contents: read`, and no credential kept. Its scripts are `go-lib/golden-*.sh`. Its page: `docs/go-golden-update.md`.
- `.github/workflows/go-tools.yml`: a Go repository's shared tools, written to its cache on Linux by a push to main that changed a pin, so the pull requests after it need not build them until the night. It runs the caller's `prepare` and nothing else of its code, only when the entry is a miss, with `contents: read`, and never writes the Go cache. Its page: `docs/go-tools.md`.
- `.github/workflows/standard-test.yml`: this repository's own tests and lint, and its `verdict`.
- `.github/workflows/canary.yml`: this repository's shared units, as a pull request leaves them, run against the public callers at their main. Its page: `docs/canary.md`.
- `.github/workflows/tag-push.yml`: the tags a caller's Taskfile tasks made, pushed without the tasks holding a write token. `make` runs the tasks with `contents: read` and bundles the tags they made (and the records files the caller names) with each artifact's sha256 as an output; `push` checks the digest, that each tag is at the source or past it and not on the remote, and pushes `refs/tags/<tag>` alone, no force; `records-pr` puts the records on a new branch and opens a pull request, never pushing the default branch. It refuses a `pull_request` run. The caller carries the `concurrency:` block (section 9). Its scripts are `go-lib/tag-push-*.sh`. Its page: `docs/tag-push.md`.
- `.github/workflows/proof-join.yml`: the files a commit's own green run proved it with, joined into one file for a release, so the release does not run the proof again. `source` names the commit, by a script of the caller's or as the run's own; `fetch` finds the one run that proves it (the pull request's, when its head had the commit's tree and base, or one by hand on the commit), takes the artifacts the caller names, each held to the sha256 GitHub recorded, and runs none of the caller's code; `join` holds the files to the sums `fetch` gave out and runs the caller's script, which leaves one file, handed on with its sha256. It refuses a `pull_request` run. Its scripts are `go-lib/proof-join-*.sh`. Its page: `docs/proof-join.md`.
- `.github/workflows/npm-release.yml`: a release's npm packages, published by npm's trusted publishing with no stored secret. `guard` holds the inputs, then the run to the tag, the tag to the run's commit and its GitHub release to a public one; `pack` runs the caller's command with `contents: read` and no cache; `publish`, the one job with `id-token: write`, runs in the caller's environment, holds the archives to `pack`'s digest and runs the caller's command. Its script is `go-lib/npm-release.sh`. Its page: `docs/npm-release.md`.
- `.github/workflows/canary-release.yml`: this repository's go-release.yml on a tag it never has, tag-push.yml on a source it never has, and npm-release.yml as a dry run, on a push to main and by hand, never on a pull request, since its calls grant writes. Its page: `docs/canary.md`.

## Contents

1. [Principles](#1-principles)
2. [Stages](#2-stages)
3. [The required checks](#3-the-required-checks)
4. [Job types](#4-job-types)
5. [Selection](#5-selection)
6. [Settings](#6-settings)
7. [Presets](#7-presets)
8. [Batch landing and the release proof](#8-batch-landing-and-the-release-proof)
9. [Permissions and what may write](#9-permissions-and-what-may-write)
10. [How a change reaches main, rollback and freezing](#10-how-a-change-reaches-main-rollback-and-freezing)
11. [How the standard tests itself](#11-how-the-standard-tests-itself)
12. [What is not standardised](#12-what-is-not-standardised)

The reference pages: [selection.md](docs/selection.md) (the `changes` action), [go-lib.md](docs/go-lib.md)
(the Go library workflow), [presets.md](docs/presets.md) (every preset's defaults).

## 1. Principles

- **A check runs at the earliest stage where it can find something, and nowhere after it.** Each tree is
  proven once.
- **A pull request whose diff reaches no code runs only public-text, in every preset.** A change of
  documents, images or a changelog builds, lints and tests nothing. (`changes` runs to decide this, and a
  documents change also has its links checked by the `docs` job; neither builds Go, except the `docs-tests`
  packages a repository names.) A document reaches code
  only when the repository names a test that reads it.
- **Every job has a 10-minute budget.** The slowest job is the run's wall-clock, so a job over its budget is
  split (into domains, or by the repository into named jobs). The budget is reported, not enforced: a job's
  `timeout-minutes` is its test timeout, scaled, plus a margin ([the budget](docs/go-lib.md#the-10-minute-job-budget-and-how-a-caller-meets-it)),
  so a slow system reaches its own deadline and says so instead of being cancelled.
- **Any doubt runs everything.** Selection narrows a run only when every one of its rules is satisfied, and
  each rule fails toward running more.
- **One required check.** A repository requires one job of its own, `verdict` in every example here (and
  `public-text / public-text` where it is public). Jobs can be added, renamed or split without touching a
  ruleset.
- **Callers use `main`,** for every workflow and action, the ones that write or take a secret included. A
  change merged here reaches every caller on its next run. So main is protected (section 9), a change that
  would break callers ships behind a setting, and rollback is a revert. A full commit of main works the same.
- **No secret and no write token in a shared workflow, at any ref,** but the exceptions of section 9:
  go-release.yml's `publish`, `sign` and `modules` jobs, tag-push.yml's `push` and `records-pr`, and
  npm-release.yml's `publish`.
- **Every setting is in a file a pull request can review.** No organisation or repository variable is read.

## 2. Stages

| Stage | Where | Purpose | What may run | Required | Time budget |
|---|---|---|---|---|---|
| Commit | local hook | Stop what one second of checking can find. | Format; a secret scan of the staged lines. | The hook itself. | 2 s |
| Push | local hook | Stop a leak before it leaves the machine. | Leak check: secrets, private names, public wording. A repository may add tests and lint of the packages the push reaches. | The hook itself. | 10 s; with local tests, the repository sets its own. |
| Draft pull request | hosted Linux | Let work be pushed and reviewed without spending runners. | `public-text` only. | `public-text` | 1 min |
| Ready pull request | hosted | Prove the change: everything it reaches, on the systems where the result can differ. | `changes`, then only the jobs it names: unit and race over the reached packages, static on the changed Go, docs, deps, the build matrix, the OS legs of the preset, and live, golden and e2e jobs when their paths are reached. | `verdict`, `public-text` | Verdict within 10 min at the median and 15 at the 90th percentile. A 10-minute budget for each job, reported: a job over it is split into domains. |
| Batch landing | hosted Linux; optional | Prove the tree that will become main, once, where several pull requests land together. | The whole tree, one job per domain; static over everything; the build matrix; the repository's `extra-checks`; a proof artifact named for the tree. | `verdict` | 10 min of wall-clock whatever the size of the tree: more domains, not longer jobs. |
| Merge | push to main | Nothing: the tree was proven before it merged. | No test, by default. A repository whose nightly keeps shared tools may call `go-tools.yml` on a push that changes a pin: it writes the shared tools' entry on Linux and no Go cache (the nightly writes that). A repository that lands single pull requests may add `push` to its own caller's `on:`; `changes` then answers everything (fail-safe rule 4), and that run can be a release's proof. | None | No test job, unless the repository adds one. |
| Nightly | hosted, every system and architecture | Find what is slow, rare or specific to one system. | The whole tree on every runner; race on every package; shuffle; fuzz; golden suites in full; the vulnerability scan every day. | Nothing. A red night is reported on one standing issue. | 60 minutes; `fuzz-minutes` gives the `fuzz` job another limit, 10 to 180 minutes. Skipped when main has not moved, except the vulnerability scan. |
| Dispatch | by hand | Chase one thing. | A flake hunt, one fuzz target, a golden update, a whole-tree run of a named commit. | Never. A hunt's verdict is always red, so it cannot be taken for proof. | Each hunt carries the date it ends. |
| Tag | hosted | Release what was already proven. | No test. A lookup of a green whole-tree run of this exact tree (from a batch, the nightly, or a push to main that ran the whole tree), accepted only when it holds `proved-tree-<tree>`; the other systems' results as `os-proof` says; the build for every target; the API gate; for tools, build twice (a macOS or Windows engine declared so: once here, twice in the nightly dry run), compare, install, publish. | The release proof. | 15 min for a library. |

**Which systems a pull request runs.** By default a library runs Linux, Windows and macOS on every pull
request whose diff reaches code, each over the reached packages. The lists (`os-pr`, `macos`) are defaults,
not refusals: a caller may narrow them, and the narrowing is in its own file where a review sees it. The
platform's OS-abstraction libraries, the go-* libraries and hatch, keep all three systems, since they exist
so their callers need not care which system they run on. Their own required checks hold them there, and
the weekly sweep flags such a library whose caller narrows its list. Any other Go repository sets its own
list. A pull request that changes only documents or images runs no OS leg. Every system runs the whole tree
nightly.

## 3. The required checks

A repository's ruleset requires two checks, both jobs of the repository's own workflow files:

- **The required job**, a small job in the caller that needs the shared call and any extra job, and runs
  the `verdict` action. It is green only when every job it needs succeeded, or was skipped because
  `changes` ordered the skip, or because the caller skipped the whole call (below). Its name is the
  caller's: `verdict` in every example, any other where the name is taken (a repository whose `verdict`
  job already means something else names it, say, `required`). No shared workflow, action or test here
  reads the name; the ruleset names it.

**A caller may skip the whole call.** A caller that runs nothing on some pull requests (a bot's, say) puts
an `if:` on its `ci` job, and passes the verdict action the same condition, negated, as `call-skipped`.
When `call-skipped` is true and the required job needs at least one job, every one of them skipped, the skip
counts as ordered:
the required job is green and prints `verdict: the caller skipped the whole call`, except on a
`pull_request` event, where it is red (`no suite ran on this pull request: label it ci:full, then push or mark it
ready again, or land it through a drain or the merge queue`; a test caller does not listen to
`labeled`, so a label alone starts no run), so a green verdict on a pull request means the suite ran at that
head. When any need ran, the ordinary rules apply, so the input never turns a red or a cancelled job
green. Fixtures: `tests/verdict/event/merge-group-skip` and `push-skip`: every need skipped with
`call-skipped: true`, green; `event/pull-request-skip`, the same on a pull request, red; the same with
`false`, red; `true` with one need failed, red; `true` with an empty needs object, red. Planted breaks:
the every-need-skipped check removed, the fourth goes green; the at-least-one check removed, the fifth
goes green; the pull-request rule removed, `pull-request-skip` goes green. Built with the verdict action.
- **`public-text / public-text`**, the public-text workflow's job, on public repositories.

The ruleset also requires a branch to be up to date with main before it merges, and allows squash merges
only. Proving each tree once depends on both.

## 4. Job types

Every job in every shared workflow is one of these. A repository does not write them; it switches them on,
off or wider through its settings.

| Job type | What it does | Stages | Settings |
|---|---|---|---|
| `changes` | Reads the diff; names the jobs that run, the packages each tests and the systems, and prints the reason for each. | Ready PR, batch | the selection settings ([selection.md](docs/selection.md#inputs)) |
| `public-text` | Private names, secrets and public wording in the branch name, the title, the body and the diff. | Draft and ready PR, batch | none |
| `unit` | `go test -json` over the packages `changes` names, one job per domain, or the repository's task when `task` names one, which appends its events to `CI_TEST_JSON`. A failed or skipped test, a package with no passing test (one with no test files included), or no test at all is red. | Ready PR (the selection), batch and nightly (the whole tree) | `task` (empty: go test itself), `modules`, `no-test-packages`, `prepare`, `test-timeout` |
| `race` | The same packages under the race detector, or those on the race list. | Ready PR, batch; every package nightly | `race`, `race-file` |
| `static` | gofmt, go vet, golangci-lint. On a pull request, new findings in the changed code; over the whole tree when the lint configuration changed. | Ready PR, batch (everything) | `lint-scope`, `lint-modules`, `checks-os`, `whole-tree-checks` |
| `workflow-lint` | actionlint and zizmor over the workflow files. | Ready PR, when `.github/` changes | none |
| `deps` | Known vulnerabilities, licences, module tidiness and checksums. | Ready PR when the `deps` files change; every night | `deps` |
| `docs` | Links, generated text against its source, the tests that read documents. | Ready PR, when the `docs` files change | `docs`, `docs-tests` |
| `api` | The exported API compared with the last tag. | Ready PR when a library's Go or its API listing changed; tag | `api`, `whole-tree-checks` |
| `build-matrix` | vet and build for each target, cross-compiled. | Ready PR when a reached package has OS-specific files; batch; tag | `build-targets` |
| `os-leg` | The unit job on another system, over the same packages. | Ready PR per `os-pr` and `macos`; nightly over the tree | `os-pr`, `macos`, `os-label`, `deadline-scale`; label `ci:os` |
| `live` | Tests that need the real system: set-up as root, accounts, mounted volumes, a database. | Ready PR when `live-paths` are reached; nightly | `live-paths`, `prepare`, `cleanup` |
| `golden` | Golden-file suites, split into shards by measured time. | Ready PR when `golden-paths` are reached; in full nightly; update by dispatch | `golden-paths`, `shards-file` |
| `e2e` | Browser or journey tests of the built program. | Ready PR when `e2e-paths` are reached; batch; nightly | `e2e-task`, `e2e-paths` |
| `extra-check` | One named check of the repository's own. | Ready PR that reaches code; batch; a tested push | `extra-checks` |
| whole-tree check | A check of the repository's own over the whole tree, switched on when one of its input files changes (a contract file, a schema), with no test. An extra job in the caller that reads its key of `checks`. | Ready PR | `whole-tree-checks` |
| `fuzz` | Every fuzz target for a set time. | Nightly; one target by dispatch | `fuzztime` |
| `hunt` | One test many times, to find a flake. | Dispatch | `run`, `count`, `hunt-os`, `until` |
| `cache-write` | Saves the module and build caches. The only writer. | Merge or nightly | none: switched in this repository, not by a caller (a caller's `cache` setting is the reader's) |
| `gate` | Inside a shared workflow, joins every job: red on a failure, a cancellation, or a skip `changes` did not order. Its answer given, it names the tree a whole-tree run proved, as the call's `proof-tree` output, only when `changes` answered everything, the run is a proof source (section 8) and every job of the call is green. It uploads nothing: the caller's required job does, once every job it needs is green (section 8). | Every hosted run; a tree is named in a batch, a nightly, a tested push to main | `proof-artifact`, `proof-from-label`, `batch-branch` |
| `release-proof` | Finds the green whole-tree run of the tag's tree, then runs the tag checks. Its answer is named outputs, not job names. It never runs a test. | Tag | `sha`, `proof`, `proof-sources`, `workflow-paths`, `os-proof` |

## 5. Selection

`changes` is the first job of every ready pull request, and every other job waits for it. It works at one of
three grains for Go: **module** (code or not; any code change runs every package), **package** (the changed
packages and every package that imports them, read from the import graph, tests included) and **domain**
(the same packages, grouped by a small file in the repository into named domains, each its own job). For a
repository that is not Go, **paths** maps folders to jobs with no graph. A repository with a selector of its
own, one that knows what the import graph cannot see, brings it with `select-command`; no preset assumes a
repository already selects. That command runs from the base commit, as the other settings are read, and its
answer can only add to the packages the pull request changes.

Every changed file is sorted into one kind, first match wins, and "everything" beats every other answer:

| Kind | Default match | What runs |
|---|---|---|
| Tree-wide | what every package is built through: `go.mod`, `go.sum`, `tools/**`, `Taskfile.yml`, `Makefile`, `.github/**`, the domains and race files | Everything. |
| Go code | any `.go` file | Its package and every package that imports it, each in its domain. |
| Package data | `testdata/`, embedded files | As a change to that package. |
| Whole-tree check inputs | `whole-tree-checks`: by default the lint configuration (`.golangci*`) for the lint, and `api/**` for the API check | That check, over the whole tree. No test. |
| Dependencies | `go.mod`, `go.sum`, `tools/**` | The deps job (and, being tree-wide too, everything). |
| Documents | `docs/**`, `**/*.md` | The docs job, and the packages named as reading documents. No other test. |
| Non-code | `CHANGELOG.md`, `.changes/**`, images | Nothing but public-text. |
| Other files in a package or module | any other file: it belongs to the nearest package above it, or to its module when the walk reaches the module root first (plugin configuration, a fixture) | As a change to that package, or to every package of that module. |
| Anything else | a file no rule above places | Everything. |

### The fail-safe rules

A wrong "leave it out" is the one mistake selection can make that matters. So every rule fails toward
running more:

1. The diff cannot be read, or is empty: everything runs.
2. The selector fails, or prints nothing that can be read: everything runs.
3. A changed file that no rule places, or a selected package that no domain holds: everything runs.
4. The run is not a pull request (a batch, the merge queue, a schedule, a dispatch), or the pull request
   carries `ci:full`: everything runs.
5. A tool that exits with an error is never read as "no match". Only a clean "no match" may switch a job off.
6. A file is judged by its kind and place, never by its folder alone. Anything under `testdata/` is code. A
   renamed file counts under both names.
7. The selection reads its own settings from the base commit, and a change to those settings is tree-wide.
   A selector of the repository's own runs from the base commit too, and can only add packages. A pull
   request cannot talk its way out of its own tests.
8. The verdict is red when a job was skipped that `changes` did not order skipped, unless the caller skipped
   the whole call and said so (section 3). A skip is never taken on trust.
9. Every package is in exactly one domain. A self-test in the repository fails until a new package is
   placed.
10. Labels only widen a run. No label, title or commit message narrows one.

The backstop is the nightly whole-tree run on main: a package selection wrongly left out is found within a
day, and the miss becomes a fixture in this repository's tests. A tag needs a green whole-tree run of its
exact tree, so a miss can never be released.

Every input, every output, the reason format line by line and a worked example of each rule:
[docs/selection.md](docs/selection.md).

## 6. Settings

Settings live in three places only:

1. **The `with:` block** of a caller's call to a shared workflow.
2. **Small files in the repository:** the domains file, the race list, and an optional `prepare` script.
3. **Labels** on a pull request, which only widen.

| Label | Effect |
|---|---|
| `ci:full` | Selection is off for this pull request: the whole tree, on the systems the preset already runs. |
| `ci:os` | Adds each runner of `os-label` missing from `os` (by default macOS and Windows) for the selected packages. A repository with no Windows support sets `os-label: '["macos-latest"]'`. |
| `ci:race-all` | The race detector on every reached package, not only the race list. |

A list of globs adds to its default and never removes an entry, and a glob a caller adds never takes a file
out of its package. The lists of systems (`os-pr`, `macos`) are the exception: they are defaults a caller
may narrow (section 2). A new setting always has a default that keeps behaviour.

**A selector that outputs more than packages** (named flags that switch a repository's own legs) stays the
repository's: it runs as an extra job beside the call and feeds the legs that read it. `select-command`
prints packages only. The extra job keeps one rule: when the call's `full` output is true, every leg it
feeds runs, so the call's fail-safe rules reach it too. An extra selector that turns up in three
repositories is proposed for the standard (below).

**The escape hatch,** in order of preference: a setting (if the need is common to a project type, it becomes
one); a `prepare` script (set-up a shared job needs); an extra job in the caller, joined at its `verdict`,
which may read the outputs of `changes` and so is selected like a shared job. A repository does not paste a
shared workflow into itself.

## 7. Presets

A preset is a reusable workflow whose defaults are right for one kind of project: `go-lib`, `go-tool`,
`go-service`, `swift-app`, `content` and `meta`. A repository picks its preset by the workflow it calls and
writes down only what differs. The rule that a pull request reaching no code runs only public-text holds
in every preset, whatever else differs. Each preset's defaults in one table, and how to override:
[docs/presets.md](docs/presets.md). The Go library workflow: [docs/go-lib.md](docs/go-lib.md).

## 8. Batch landing and the release proof

A repository may land several pull requests together: a batch branch collects them, is proven whole once,
and becomes main. A tag then looks that proof up instead of testing again. Each piece below is a named
setting, job or artifact, with the test that proves it.

| Piece | What it is | The test that proves it |
|---|---|---|
| `landing: batch` and `batch-branch` | A pull request whose branch matches `batch-branch` (for example `drain-*`) is a batch: `changes` answers "everything" (fail-safe rule 4). | Fixture `tests/changes/batch-branch`: a diff of one document from a branch matching `batch-branch` answers `full=true`, reason `rule 4: a batch`. Planted break: the branch check removed, the fixture goes red. |
| `proof: whole-tree` | What a release accepts as proof: a green run that tested the whole tree, as its jobs show (see `proof-sources`), never a chain of selected runs. The other value, `selected`, is not the default and is not used by a release that a batch proved. | Fixture `tests/release-proof/whole-tree`: recorded API answers holding a green selected run and a green whole-tree run of the same tree; only the whole-tree run is accepted. A release never re-proves what a batch proved: with a batch's artifact present, the release proof starts no test job. |
| `proof-artifact: proved-tree-<tree>` | The artifact a whole-tree run holds when every part of it is green: a batch, a nightly, or a push to main that was tested. `<tree>` is the 40-hex tree id of the proven commit (`git rev-parse HEAD^{tree}`), so any commit with that tree is proven. **The caller's required job uploads it,** not a job inside the call: the call cannot see the caller's own jobs, which join only at the required job. The verdict action, given `needs` and `proof: true`, uploads `proved-tree-<tree>` only when the call's `proof-tree` output is set and every job it needs succeeded. So a red job of the caller's own, beside the call, means no artifact, whether or not it is an `extra-checks` entry. Built with go-lib.yml and the verdict action. Fixture `tests/proof/caller-red`: a caller whose own job beside the call fails, with every job of the call green: `proof-tree` is set, no artifact is uploaded, and the required job is red naming the caller's job. Planted break: the needs check removed from the upload, the artifact appears and the fixture goes red. | Fixture `tests/proof/caller-path`: the canary caller, whose file is `.github/workflows/test.yml`, calls the shared workflow with `landing: batch`; the run that holds `proved-tree-<tree>` reports its workflow path as `.github/workflows/test.yml`, the caller's, not the shared workflow's. A release check that accepts a proof only from its own `test.yml` keeps working. |
| `extra-checks` | A list of the repository's own tasks, each a name or `{task, timeout?, systems?, paths?}` (`timeout`: the check's own whole minutes, at most 10, and 10 when absent; its job has 10 more for the set-up), that every run reaching code runs (an entry with `paths`, globs: a pull request that changes a matching file, and every run that is not narrowed), each as its own job `extra-check <name> <runner>` (Linux, or each of `systems`, a label GitHub hosts or a runner that `checks-os` or `runner` names), after `prepare` on its runner (`prepare` runs before every job that runs the repository's code: unit, os-leg, live and extra-check). The proof artifact is uploaded only when each is green. A caller holds no job of its own for such a check. | Fixture `tests/proof/extra-checks`: a caller lists one check that fails; no `proved-tree-<tree>` artifact is uploaded, and `verdict` is red naming the check. |
| `proof-sources` | Which runs a release looks at for its proof: any of `batch`, `push` (a push to main), `nightly`, `merge_group` (a merge-queue run), `label` (a pull request labelled `ci:full`). Default: `batch`, `push`, `nightly` and `merge_group`. `label` is never a default: a `ci:full` run tests the whole tree of a pull request's head, which is not a tree main will hold unless that pull request merges as it is. **A `ci:full` run proves nothing by default:** its `proof` job sets no `proof-tree` unless the caller sets `proof-from-label: true` (default `false`), and a release accepts such a run only when its `proof-sources` lists `label`. Fixture `tests/proof/full-label`: a green `ci:full` run with the defaults sets no `proof-tree`; with `proof-from-label: true` it does, and `release-proof` refuses it with the default `proof-sources` and accepts it with `label` listed. Planted break: the label check removed from `proof`, the default run sets `proof-tree` and goes red. Built with go-lib.yml and release-proof. The event only narrows where a release looks; it never makes a run proof. A run is accepted only when it holds `proved-tree-<tree>`, which its required job uploads only when the call's `proof` job set `proof-tree` (`changes` answered everything, and every job of the call, the unit job of each domain and static over everything among them, is green) and every other job the required job needs is green. A push to main that runs only the cache write, the default Merge row, holds none and is never accepted. A repository that lands single pull requests gets its proof from a push only by testing the push (the Merge row says how). | Fixture `tests/release-proof/sources`, recorded API answers for the tag's tree: (a) a green push run with no unit job, only `cache-write`, and no batch run: not accepted, `proved=false`; (b) a green push run that holds `proved-tree-<tree>`: accepted with the default, refused with `proof-sources: batch`; (c) a green pull-request run of the same tree, where `changes` answered a selection: its `proof` job sets no `proof-tree`, so its required job uploads nothing and it is not accepted. Planted break: the artifact check removed, (a) goes red; the `full` condition removed from the `proof` job, (c) goes red. |
| `release-proof` inputs | `sha`: the commit whose tree is looked up; default the commit the tag names (`github.sha`). A `sha` whose tree differs from the tagged commit's is refused, and the reason prints both trees, so the proof is always the tag's own tree. `workflow-paths`: a JSON list of the caller's workflow files a proving run may come from, such as `[".github/workflows/test.yml"]`; required, since the release runs from another file than the run it reads. A run of any other file is refused, and the reason names the file it saw and the list. There is no `retest`: a tag never runs a test. A tag with no proof is red, and the remedy is a whole-tree run of that tree (a nightly dispatched by hand), then the tag job re-run. | Fixture `tests/release-proof/workflow-paths`: recorded answers holding a green proving run of `.github/workflows/other.yml`; refused with `workflow-paths: [".github/workflows/test.yml"]`, and the reason names both; and a `sha` of a proven commit whose tree is not the tag's: refused, printing both trees. Planted breaks: the path check removed, the first is accepted; the tree comparison removed, the second is accepted. Built with release-proof. |
| Proof outputs | `release-proof` answers in named outputs: `proved` (`true` · `false`), `proved-tree` (the 40-hex tree), `proof-run` (the run's URL), `proof-source` (`batch` · `push` · `nightly` · `merge_group` · `label`) and `proof-jobs` (a JSON object of each job's conclusion in that run). A caller's release reads these, never a job name: inside a call, names become `<caller job> / <job>`. | Fixture `tests/release-proof/outputs`: for a recorded green run, each output is written with the expected value; for a red one, `proved=false` and `proof-jobs` names the red job. |
| Intel macOS | An os-leg on an Intel macOS runner (`macos-15-intel`, say) is report-only, wherever a caller adds one: the leg continues on error, its result is printed in the summary, and neither `gate`, the required job nor `os-proof: require` reads it. Hosted Intel macOS is being retired and runs slower than any deadline is set for. | Fixture `tests/os/intel-report`: a red Intel macOS leg beside green legs: the gate and the required job are green and the summary names the leg. Planted break: the leg read by the gate, the fixture goes red. Built with go-lib.yml. |
| `os-proof` | At a tag, what the results of the other systems mean: `require` (a green run of each system of the nightly on this tree is a condition of the tag), `report` (they are looked up and printed, never a condition) or `off` (not looked up). Default `report`; `require` only where a repository sets it. | Fixture `tests/release-proof/os-proof`: recorded answers with a red macOS leg on the tag's tree; `report` passes and prints it, `require` is red naming the leg, `off` prints nothing. |
| The nightly's `vuln` output | `go-nightly.yml` exposes `vuln` (the vulnerability scan's conclusion, `success` · `failure`) and `vuln-sha` (the commit it read). The scan runs every night, whether or not main moved, so a release can ask for a green scan of a recent night. With `cgo: true` and `vuln-goos`, each system is scanned on its own runner with cgo on, and `vuln` is `success` only when every one of those jobs was. | Fixture `tests/nightly/vuln`: a nightly over an unmoved main still writes `vuln` and `vuln-sha`; with a failing scan, `vuln=failure`. |
| `deadline-scale` | On hosted macOS, `test-timeout` is multiplied by this number. A test that runs past the scaled deadline is reported as `deadline` with its own reason line, not as a test failure. | Fixture `tests/deadline/scale`: a recorded `go test -json` stream that ends in a timeout panic is reported as `unit: deadline: …`, and the scaled timeout is printed (`10m × 2 on macos-latest`). |
| Tagging | Creating the tag stays the caller's own job. Publishing a Go program's release is go-release.yml's `publish` job, the one job of the shared workflows that writes a release: on the tag alone, after a green `verdict`, with GITHUB_TOKEN. | `tests/release/publish.sh`, `tests/release/guard.sh` and the go-release rules: see section 9. |

Inside a reusable workflow, `github.workflow` and the run's workflow path are the caller's. So the caller
keeps its own workflow file name, and anything that looks a run up by that path keeps working after the move.

## 9. Permissions and what may write

These are rules, and each shared workflow's tests hold them:

- **A shared workflow, at any ref, declares `permissions: contents: read`,** plus read scopes only. It
  takes no `contents: write`, `id-token: write` or `packages: write`, and no secret.
- **Every caller calls at `@main`, and main is what is protected.** A call that passes a secret or grants a
  write runs what main holds that day, with no review by the caller. Branch protection, a security review
  and the canary before each merge stand in its place: GitHub enforces the pull request and its required
  checks, the canary among them, and the security review is this repository's process, not a check. No tag
  here may be named `main`, and a tag ruleset refuses one: GitHub runs a tag's workflow in place of a
  branch's of the same name. own-ci accepts `main`, exactly as written, or a 40-hex commit of main, and is
  red on any other ref: a branch, a tag, `Main`, a short sha.
- **The first exception is go-release.yml's `publish` job.** It sets its own permissions,
  `contents: write` and nothing else; it runs only when the run is on the tag itself and `guard`, `verdict`
  and `check` are green, and `sign` too where the caller asked for a signature; its token is GITHUB_TOKEN and it reads no other secret; it creates the release
  from `.changes/<v>.md` and the assets `check` staged as a draft, and reads it back, red on any mismatch,
  before it makes a release tag's draft public and reads it back again. A job may
  not ask for more than its caller grants, so a caller grants `contents: write`, and the two scopes of
  `sign` below, on its one calling job
  and nowhere else. The go-release rules (`go-lib/rules.sh`) are red
  on a write anywhere else but in `sign`, on more than `contents: write` in `publish`, and on a `publish` that runs off
  the tag, past a red `verdict`, or past a signature that was asked for and not made.
- **The one `attestations: write` is go-release.yml's `sign` job,** and it is the second `id-token: write`,
  beside npm-release.yml's. It sets `contents: read`, `id-token: write` and `attestations: write` and nothing
  else. It runs only where the caller sets `attest`, on a release's tag, in a public repository, once
  `guard`, `verdict` and `check` are green. It takes `check`'s files, held to the digest `check` gave, and
  signs them with `actions/attest` at a full commit. It has no `environment:`, no cache, no build step, no
  secret, and neither a checkout nor a command of the caller's, so nothing of the caller's runs beside that
  right. `publish`, which holds neither scope, checks each file against the attestation before anything is
  public. The go-release rules are red on either scope in another job or at the top, and on a `sign` that
  is not that job word for word; own-ci is red when a file whose call grants them runs on
  anything but `push`, `schedule` and `workflow_dispatch`.
- **The other write is tag-push.yml's, in two jobs.** `push` sets `contents: write` and nothing else, and
  pushes `refs/tags/<tag>` for the tags `make` bundled, once their digest, their place at or past the source
  and the remote's lack of them are checked; `records-pr` sets `contents: write` and `pull-requests: write`
  and pushes the one branch `release-records/<first tag>`, never the default branch. `make`, which runs the
  caller's tasks, holds `contents: read`, and the token reaches a step only as `GH_TOKEN` in the `env:` of
  `push` and `records-pr`, never in an action's step or a script's text. A caller grants both scopes on its
  one calling job, never runs it on `pull_request`, and
  carries the standard concurrency block, which never cancels a run that is pushing (`docs/tag-push.md`).
  The tag-push rules (`go-lib/rules.sh`) are red on a write anywhere else.
- **proof-join.yml reads other runs, in one job, and writes nothing.** `fetch` sets `actions: read`,
  `contents: read` and `pull-requests: read`; `source` and `join`, which run the caller's scripts, hold
  `contents: read`. `fetch` never checks the caller out, its token reaches three steps as `GH_TOKEN` in `env:`,
  and the step that opens what it downloaded has none. `tests/proof-join/rules.sh` is red on any other right,
  token or order of steps.
- **The other `id-token: write` is npm-release.yml's `publish` job.** It sets `contents: read` and
  `id-token: write` and nothing else, and runs only when the run is on the tag, the tag's release is public
  and `pack` is green, in the environment the caller names, on GitHub's own runner. It holds the archives to
  the digest `pack` gave, and has no setup action, no cache, no install and no token in any `env:`. The
  caller's `publish-command` runs beside that right. A caller grants it on its one calling job and nowhere
  else. `tests/npm-release/rules.sh` is red on it anywhere else.
- **The one secret is go-release.yml's private modules app.** A caller whose `go.mod` requires a private
  repository of its organization sets `private-modules` and passes `modules-app-id` and `modules-app-key`
  by name, never `secrets: inherit`, and only from a private repository: `guard` and `modules` refuse
  it in one that is public or internal. The `modules` job alone reads them: it mints one token with
  `contents: read` on those repositories alone, runs `go mod download` with it in git's extraheader,
  never in an argument, revokes it (red unless GitHub answers 204, and on any exit), and uploads the
  modules' download folder, never a git remote; the jobs that build put that copy into the module cache
  with `GOPRIVATE`, `GONOPROXY` and `GONOSUMDB` on those paths, so no proxy or checksum database is
  asked for them, and hold no token. No caller command runs in `modules`. With
  `private-modules` empty no job reads a secret. The go-release rules are red on another secret, on a
  secret or token read outside `modules`, on a token wider than `contents: read` on `private-modules`,
  and on a `guard` or `modules` job that does not pass the repository's visibility.
- **A pull request's run never holds a write.** A workflow of this repository that a pull request starts
  (`pull_request`, `pull_request_target`, `pull_request_review`, `pull_request_review_comment` or
  `merge_group`, each of which runs the pull request's own copy of the file, in any form of `on:`, read
  with its anchors and aliases expanded) grants no write anywhere: no scope at
  `write` in its top level or a job, and no `write-all`. A pull request that edits a workflow runs its own
  edit, so a write there would be in the hands of the pull request's head. canary-release.yml, which grants
  go-release.yml `contents: write`, `id-token: write` and `attestations: write`, tag-push.yml `contents: write` and `pull-requests: write` and npm-release.yml `id-token: write`, runs on a push to main and by hand alone. `tests/writes/check.sh` holds
  the rule, in standard-test's `writes` job.
- **Anything else that writes stays in the caller.** That covers creating a tag. A shared action that writes runs as a step of the caller's own job, with the
  caller's token, and is called at `@main` or a full 40-hex commit; its first step checks the ref it was
  loaded from and stops at any other, so it never runs at another branch or a tag. A composite action has
  no `job.workflow_sha`, so it reads that ref from
  `github.action_path`: the runner unpacks an action into `_actions/<owner>/<repo>/<ref>/`, where `<ref>`
  is the ref written in `uses:`. The step takes the one segment after `_actions/<owner>/<repo>/`, never the
  path's last: for an action in a subfolder (`birdtable/ci/actions/x@main`), `action_path` ends in
  `main/actions/x`. It stops when that segment is empty, is neither `main` nor 40 hex, or differs from
  `github.action_ref` where GitHub fills that in, and at `main` when the rest of the path is not the
  action's own folder. Fixture `tests/actions/loaded-ref`: a recorded `action_path` at another branch, at a
  tag, with an empty segment, and at a ref `github.action_ref` does not name each stop the step with the
  reason; `@main` and a commit pass.
- **Text from a pull request never becomes code.** File names, the branch name, labels, the title and the
  body are chosen by whoever opens or labels the pull request, a fork included. Each reaches a script only
  through `env:` or a file, never through `${{ }}` inside `run:`; a multi-line output is written with a
  delimiter drawn at random for each run; and a changed path holding a newline or another control character
  runs everything and is printed escaped ([selection.md](docs/selection.md#text-from-the-pull-request)).
- **Callers keep their workflow file names.** A shared workflow uploads its artifacts under the caller's
  run, so the run's workflow path is the caller's.
- **A shared workflow declares no workflow-level `concurrency:`.** Inside a call, `github.workflow` is the
  caller's name, so a group set there could cancel its own caller. The caller owns its triggers and its
  concurrency group.
- **Each job takes its scripts from the commit its workflow file was loaded from** (`job.workflow_sha`), and
  prints that commit as its first log line.
- **Third-party actions are pinned by full commit** inside this repository, and updated here in one place.

## 10. How a change reaches main, rollback and freezing

- **Before a merge:** this repository's own tests, its fixtures, and a canary run of a candidate workflow
  against a public and a private caller are green; a reviewer of the owning team has approved; and each
  other team whose paths changed has approved. Squash merges only; nobody pushes to main.
- **A change that would break callers ships behind a setting,** with the old behaviour as its default.
  Callers move by setting it. When every caller has moved, the default is flipped, and the old path and the
  setting are removed in a later change. An input is never removed while a caller sets it: it is first
  marked deprecated and prints a warning in every run that still sets it.
- **Rollback is a revert commit.** It goes through the same checks and reaches every caller on its next run.
  Revert first, then fix.
- **A repository may freeze** by writing a commit in place of `main` in its `uses:` line. It is for holding
  still while a break is fixed. A freeze is visible in the caller's file, and a weekly sweep lists every
  frozen caller and since when.
- **Every merge that changes behaviour has a line in `CHANGELOG.md`,** saying what changed for
  callers. Because callers run `main`, the changelog is how a repository learns what changed. Tags here are
  optional markers; nothing reads one.

## 11. How the standard tests itself

Every rule has a fixture where it is deliberately broken, and that fixture must go red. A check never seen
to fail is not counted as a check. The fixtures live in `tests/`, and `tests/run.sh` runs them.

| Piece | Fixtures |
|---|---|
| `changes`: three known bugs | A diff of 10,000 files read under `pipefail`: everything. A `grep` that exits 2, planted on the `PATH`: everything. A `.go` file under `docs/`: code. |
| `changes`: sorting | Images only: public-text only. An image under `testdata/`: its package. A file renamed out of a code folder: both names count. An empty diff: everything. A `non-code` glob that could match code: refused. `go.sum` alone: everything, and deps. A document alone: docs and the `docs-tests` packages. A file in a package that a caller's `whole-tree-checks` glob matches: the check and the package. A path holding a newline: everything, printed escaped, and no forged output line. |
| `changes`: selection | A small module tree with a known import graph. A leaf package: that package only. A package three others import: all four, in their domains. A new package no domain holds: everything. A selector that exits 1, prints nothing, or prints a path outside the module: everything. A pull request that changes the selector to print only its own package: the base's selector runs, and every changed package is still selected. `ci:full`: everything. A changed domains file: everything. Under `macos: always`, a code change: every system in `os`, each with the same packages. A documents-only change: `os` empty. |
| `verdict` | All green. One job skipped that should have run: red. One cancelled: red. Non-code only and the rest skipped: green. An empty needs object: red. A hunt: red. Every need skipped with `call-skipped: true`: green; the same with one need failed, or with no need: red. With `proof: true`, a red caller job: no artifact. |
| test counts | Recorded `go test -json` streams: one skip, zero passes, a package with no passing test, a package with no test files (red, and green when `no-test-packages` names it), each input that is not of its type (refused), a non-zero exit with every package green, a build failure, a panic with no fail event, a timeout. Each red, with the right name in the summary. |
| release proof | Recorded API answers: the proving run on page 3; a run from a fork; a run of another workflow file; a run of the right tree with one job red; a green push to main that ran only the cache write. Only an own-repository, all-green whole-tree run of the same tree, holding `proved-tree-<tree>`, passes. |
| loaded ref | A writing action's first step, over recorded `github.action_path` values: another branch, a tag, an empty segment, a ref other than `github.action_ref`. Each stops the step; only `@main` and a full commit pass. |
| docs | A key of a workflow or action that its page does not document, and a key a page documents that no unit has: red, naming each. A workflow or action whose header names no page, two, or one outside `docs/` and SPEC.md: red. An example caller whose fence names no fixture, that differs from its fixture by a byte, or whose fixture actionlint or shellcheck refuses, and a fixture no page names: red. A relative link or anchor that names nothing, and a web link that does not answer: red. |
| every workflow | actionlint, zizmor and shellcheck with nothing switched off; the permission rules of section 9; then the canary runs, required before merge. A tool pinned in several jobs of standard-test.yml has one version and one sha256 in every copy: a copy that differs is red, naming the pin. |
| read-only rule | A copy of a shared workflow with `contents: write` planted in one job (any job but go-release's `publish` and `sign`, tag-push's `push` and `records-pr` and npm-release's `publish`), and one with a secret read: the section 9 check is red, naming the job and the scope. Built with the workflow-rules check go-lib.yml brings. |
| pull_request write rule | Every workflow of this repository that a pull request starts, read by `tests/writes/check.sh`: a scope at `write` in its top level, in a job or in a calling job, and `write-all`, each red, naming the file and the grant; so is each of the five triggers, a trigger or a grant behind a YAML alias, canary-release.yml with a `pull_request` trigger added, and a folder with no workflow. The tree must count at least 3 workflows a pull request starts, so a match that finds none is red. A write in a workflow started by a push or a dispatch, or in a `workflow_call` file, is green. Suite `tests/writes`, in standard-test's `writes` job. |
| fetch limit | Every `actions/checkout` step of this repository's workflows and actions, read by `tests/fetch-limit/check.sh`: a workflow or an action without `GIT_HTTP_LOW_SPEED_LIMIT: 1000` or `GIT_HTTP_LOW_SPEED_TIME: 60`, or with another value, a new checkout in a workflow that had none, a job or a `run:` that sets git's low speed again, a script's fetch that lifts it, and a push in any spelling (`git push`, `git -C x push`, `git -c a=b push`) without `GIT_HTTP_LOW_SPEED_LIMIT=0` before it, in a `run:` or in a `*.sh` of any top-level folder but `tests/` and `tools/`: each red, naming the file. Git itself, with `go-lib.yml`'s lines and a time of 2 seconds, gives up a server that sends nothing and one that sends 5 bytes a second, and hears a slow one that goes on sending to its end; without either line it still waits. [presets.md](docs/presets.md#a-fetch-that-stalls). Suite `tests/fetch-limit`, in standard-test's `script-tests` job. |
| loaded commit | A copy of a shared workflow whose job checks out `github.sha` (or the default ref) for its scripts instead of `job.workflow_sha`, and one whose first log line is not that commit: the check is red, naming the job. |

## 12. What is not standardised

- Where a repository draws its domains, and what is on its race list. The standard reads the files; the
  repository writes them.
- What a repository checks: its Taskfile or Makefile targets, lint rules, tool pins. The standard says when,
  where and over which packages the repository's task runs, not what is in it.
- Local hooks, beyond their time budget.
- Environment set-up for system libraries: it stays in the repository, as a `prepare` script.
- Release builds of tools: build configuration, signing, asset counts, tagging and publishing. The standard
  shares the proof, not the build.
- How a repository fills a batch, and when it cuts one.
- A merge queue. Batch landing and the tree proof already give one proof per tree where it matters.
- Selection finer than a package (single tests, or by coverage).
- Private repositories' choice to run no CI on pull requests.
