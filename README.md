<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/mark/ci-banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/mark/ci-banner-light.svg">
    <img src="docs/mark/ci-banner-light.svg" width="300" alt="ci">
  </picture>
</p>

# ci

One CI standard for every birdtable repository: a thin caller in each, the workflows and actions here.

[![standard-test](https://github.com/birdtable/ci/actions/workflows/standard-test.yml/badge.svg?branch=main)](https://github.com/birdtable/ci/actions/workflows/standard-test.yml)

A fix made here reaches every repository on its next run, with no pull request to each caller. The full
specification is [SPEC.md](SPEC.md).

## Quick start

A repository keeps one workflow file, `.github/workflows/test.yml`, that calls a preset and sets only what
differs. The two presets built today are `go-lib`, for a Go library, and `content`, for rules, configuration
and documents. Each caller joins its jobs in a `verdict` job, the one result the repository requires.
[docs/presets.md](docs/presets.md) lists every preset's defaults, and each page below has a whole caller,
with its triggers, to copy.

A Go library (`modules` is the setting most libraries change; [every setting](docs/go-lib.md#inputs)):

```yaml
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

Rules, configuration or documents (`validate` is the command that checks the repository and is required;
[every setting](docs/content.md#inputs)):

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/content.yml@main
    with:
      validate: make validate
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

Require `verdict` and `public-text / public-text` on the default branch. The whole callers are in
[docs/go-lib.md](docs/go-lib.md#a-caller) and [docs/content.md](docs/content.md#use).

## What runs

| Stage | What runs | Budget |
|---|---|---|
| Draft pull request | `public-text` only, so work can be pushed and reviewed without spending runners. | 1 minute |
| Ready pull request | `changes`, then only the jobs it names: tests and race over the reached packages, static checks, docs, dependencies, the build matrix and the operating systems the preset asks for. Joined by `verdict`. | 10 minutes at the median, 15 at the 90th percentile; each job within 10 |
| Merge | Nothing: the tree was proven before it merged. A repository may add a run on push to main as a release's proof. | none |
| Nightly | The whole tree on every system and architecture, race everywhere, shuffle, fuzz, full golden suites and the daily vulnerability scan. Skipped when main has not moved, except the scan. | 60 minutes; `fuzz-minutes` gives the `fuzz` job another limit, 10 to 180 minutes |
| Tag | No test: a lookup of the green whole-tree run of this exact tree, then the build for every target and the API gate. | 15 minutes for a library |

**How `changes` skips work.** It reads the pull request's diff, sorts each file (code, package data,
documents, non-code, tree-wide) and tests only the packages the diff reaches and the packages that import
them. A pull request that changes only documents or images runs no operating-system leg, and one that
changes non-code files runs the public-text check and nothing else. Any doubt, such as a file it cannot
place, runs everything, and nothing turns that answer back. The label `ci:full` runs everything by hand.
[docs/selection.md](docs/selection.md) is the contract, and [SPEC.md](SPEC.md#2-stages) has the stages.

## Customizing

A repository adapts the standard in three ways, and never by a fork or a pasted copy of a workflow.

1. **A setting** in the call's `with:` block. A list of globs adds to the preset's list and never removes an
   entry. A value a setting does not allow is refused, naming it.
2. **A domains file**, `.github/ci/domains.txt`, of `<domain> <glob>` lines, which splits a repository's
   tests into jobs and tells `changes` which tests a change reaches
   ([the file](docs/selection.md#the-domains-file)).
3. **The caller's own jobs**, beside the `ci` call, that read its outputs and join `verdict`. A job of this
   kind that turns up in three repositories is proposed for the standard, as a setting with a default that
   keeps behaviour.

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
  checker:
    needs: [ci]
    if: needs.ci.outputs.test == 'true'
    runs-on: ubuntu-latest
    steps: ...
```

[docs/presets.md](docs/presets.md#how-to-override) has the rules, and [docs/own-ci.md](docs/own-ci.md) says
what a thin caller is.

## Versions

- **`@main`, for every workflow and action.** A change merged here is in effect for every repository on its
  next run. SPEC.md, section 9, says what protects main.
- **To hold still** while a break is fixed, a repository may call at a full commit of main instead, and move
  back to `@main` after. A branch, a tag or a short sha is refused ([docs/own-ci.md](docs/own-ci.md)).
- **A breaking change** ships behind a setting whose default is the old behaviour. The default flips once
  the callers have moved.
- **Rollback** is a revert commit, in effect everywhere on the next run.

[CHANGELOG.md](CHANGELOG.md) says what each change does and whether a caller does anything.

## Workflows and actions

| Workflow or action | What it does | Page |
|---|---|---|
| `go-lib.yml` | The pull-request stage of a Go library: selection, tests, race, static checks, API check. | [go-lib](docs/go-lib.md) |
| `content.yml` | The pull-request stage of a repository of rules, configuration or documents. | [content](docs/content.md) |
| `make-lib.yml` | The pull-request stage of a repository built with make. | [make-lib](docs/make-lib.md) |
| `public-text.yml` | The check every public repository runs on each pull request, draft or ready. | [public-text](docs/public-text.md) |
| `go-nightly.yml` | The nightly: the whole tree on every system. | [go-nightly](docs/go-nightly.md) |
| `go-flake-hunt.yml` | Runs chosen tests many times, to catch the ones that fail only sometimes. | [go-flake-hunt](docs/go-flake-hunt.md) |
| `go-golden-update.yml` | Updates golden files at a commit, by hand. | [go-golden-update](docs/go-golden-update.md) |
| `go-tools.yml` | Writes a repository's shared tools to its cache on Linux, on a push to main that changed a pin. | [go-tools](docs/go-tools.md) |
| `go-release-proof.yml` | The release proof of a library at a tag. | [go-release-proof](docs/go-release-proof.md) |
| `go-release.yml` | Builds a Go program's release from a tag. | [go-release](docs/go-release.md) |
| `go-module-live.yml` | Checks a published tag the way a user fetches it. | [go-module-live](docs/go-module-live.md) |
| `tag-push.yml` | Runs a caller's tasks and pushes the tags they made. | [tag-push](docs/tag-push.md) |
| `proof-join.yml` | Joins the files a commit's own green run left into one file, for its release. | [proof-join](docs/proof-join.md) |
| `npm-release.yml` | Packs a release's npm packages and publishes them, with no stored secret. | [npm-release](docs/npm-release.md) |
| `actions/changes` | Reads the diff and names the jobs and packages that run. | [selection](docs/selection.md) |
| `actions/verdict` | One red or green for a whole run. | [verdict](docs/verdict.md) |
| `actions/setup-go-lib` | Sets up Go and restores the caches for a Go job. | [setup-go-lib](docs/setup-go-lib.md) |
| `actions/setup-node-npm` | Sets up Node and npm's download cache. | [setup-node-npm](docs/setup-node-npm.md) |
| `actions/playwright-system-packages` | Installs the system packages of Playwright's browsers, two tries each cut by the clock. | [playwright-system-packages](docs/playwright-system-packages.md) |
| `actions/test-counts` | Turns `go test -json` into one red or green. | [test-counts](docs/test-counts.md) |
| `actions/tree-proof` | Finds the run that proves a commit's tree. | [tree-proof](docs/tree-proof.md) |
| `actions/validate-sha` | Checks out a commit that a run's input names. | [validate-sha](docs/validate-sha.md) |
| `actions/nightly-report` | Reports the nightly and keeps its schedule alive. | [nightly-report](docs/nightly-report.md) |

## Contributing

Nothing merges to main without this repository's own tests. `bash tests/run.sh` runs every suite of
`tests/`, and `bash tests/run.sh <suite>` one. Each rule has a fixture where it is deliberately broken, and
that fixture must go red: a check never seen to fail is not counted as a check. The standard's own pull
request also runs the docs checks, so each example caller is a fixture and each link resolves, and a
[canary](docs/canary.md) that calls the head's workflows on this repository, as a caller does. A change that
would break a caller ships behind a setting. [SPEC.md](SPEC.md#11-how-the-standard-tests-itself) lists the
fixtures.

`hooks/pre-push` reads what a push sends for secrets and private names before it leaves the machine, and runs
no test. It is the shim that the [hatch](https://github.com/birdtable/hatch) pinned in `tools/hatch.mod`
prints, byte for byte: to change the check, move the pin, and take the new version's `hatch hook shim` with it.
A clone runs the hook once it is armed: `go tool -modfile=tools/hatch.mod hatch hook arm`.

## License

[Apache-2.0](LICENSE).
