# go-release-proof.yml: the release workflow for Go libraries

`.github/workflows/go-release-proof.yml` is the go-lib preset's release proof (SPEC.md, section 8).
A library's own `release.yml` calls it when a `v*` tag is pushed. A tag is released on proof, not on
a new test run, so the workflow runs no test:

1. [validate-sha](validate-sha.md) checks the tag's commit out. It refuses a commit that is not on
   main, so a tag on a branch, or a tag named `main`, goes no further.
2. [tree-proof](tree-proof.md) finds the green whole-tree run of the tag's tree among the caller's
   own runs.
3. `os-proof` reads the nightly's runs at that tree for each system's legs (`require`, `report` or
   `off`).
4. Then the tag checks run, each at the tag's commit through validate-sha again:
   - go vet and go build for every target;
   - apidiff against the tag before.

Nothing here writes: no cache, no release, no tag. The caller's own job publishes, after this call
is green.

```
  v* tag ──► caller's release.yml ──► go-release-proof.yml
     proof:  settings ─► validate-sha (on main) ─► tree-proof (the tag's tree) ─► os-proof
                │ red: a refused setting, a commit not on main, no proof, os-proof require short
                ▼ green
     build-matrix <target> ·  api          (each: validate-sha, setup-go-lib cache off)
                ▼ green
  caller's own publish job (contents: write), needs the call
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [os-proof](#os-proof)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [Failure messages](#failure-messages)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

```yaml caller=tests/docs/callers/go-release-proof.yml
# .github/workflows/release.yml: the go-lib preset's release.
# What each job does and every setting: birdtable/ci docs/go-release-proof.md
name: release
on:
  push:
    tags: ['v*']
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('release-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('release-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('release-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('release-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('release-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('release-ci-full-{0}', github.ref)
    || format('release-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
  actions: read
jobs:
  proof:
    uses: birdtable/ci/.github/workflows/go-release-proof.yml@main
    with:
      workflow-paths: '[".github/workflows/test.yml", ".github/workflows/nightly.yml"]'
  publish:
    needs: proof
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - run: gh release create "$GITHUB_REF_NAME" --repo "$GITHUB_REPOSITORY" --verify-tag
        env:
          GH_TOKEN: ${{ github.token }}
```

A release by dispatch passes `tag-sha`, the tag's commit, and calls the workflow from the tag's
ref, so that `api` knows the tag.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `tag-sha` | 40-hex commit | `github.sha` | The tag's commit, checked on main and proved. |
| `workflow-paths` | JSON list | required | The caller's files whose runs can prove a tree ([tree-proof.md](tree-proof.md#inputs)). |
| `proof-sources` | string | `batch,push,nightly,merge_group` | As tree-proof's. |
| `batch-branch` | string | empty | As tree-proof's. |
| `pages` | number | `10` | As tree-proof's. |
| `os-proof` | `require`, `report` or `off` | `report` | [os-proof](#os-proof). |
| `os` | JSON list | the nightly's six runners | The runners os-proof looks for. |
| `os-proof-paths` | JSON list | `[".github/workflows/nightly.yml"]` | The nightly's files, whose runs os-proof reads. |
| `modules` | JSON list | `["."]` | Module folders, as in go-lib.yml. |
| `modules-from` | a path: `go.work`, a file, or a glob | empty | The module folders read from the checked-out commit, as in go-lib.yml's [`modules-from`](go-lib.md#inputs), by the same script: `modules-from: 'plugins/*/go.mod'`. Resolved once, in `proof`'s plan step; set with `modules` it is refused. |
| `build-targets` | JSON list | linux, darwin and windows, each amd64 and arm64 | GOOS/GOARCH pairs for build-matrix; `[]` builds nothing. |
| `api` | `true` or `false` | `true` | `false` before a library's first tag. |
| `api-next` | a tag, or empty | empty | As go-lib.yml's ([go-lib.md](go-lib.md)): the tag the next release carries. Set, it is the only tag of its module that `api` lets through: a release under another tag is red, and a release under it is new by design when it is a new major version or a new minor version of a v0 module. |
| `extra-checks` | JSON list | `[]` | As go-lib.yml's ([go-lib.md](go-lib.md#extra-checks)): the repository's own tasks, run at the tag's commit. A system an entry names is a runner of `os`; a `timeout`, the check's own, is up to 60 minutes, and its job has 10 more for the set-up, as in go-nightly.yml; `paths` are ignored, a tag being the whole tree. |
| `tag` | `vX.Y.Z` or `vX.Y.Z-rc.N`, a module's folder before it or none | empty | The release's tag, for an extra-check task that wants it. Any other form is refused before anything runs, as is a tag that GitHub does not hold or that is not at `tag-sha` (the proof job asks the remote). Every `extra-check` task then runs with `VERSION=<tag>` in its environment; with no `tag` it runs with no `VERSION`, as it did. For a module in a folder the tag is `<folder>/vX.Y.Z` (`tools/x/v1.2.0-rc.3`), and `VERSION` is that whole tag: a task that wants the version alone takes what follows the last slash. No folder part is `.`, `..` or empty, and the value starts with no slash or dash. |
| `extra-checks-history` | `true` or `false` | `false` | `true` has each `extra-check` job check out the whole history and its tags (`fetch-depth: 0`), for a task that runs `git describe` or scans the history; `false` checks out the tag's commit alone. No other depth is taken, and nothing else changes: the proof, the build and the API diff read what they read today. |
| `prepare`, `cleanup` | path | empty | As go-lib.yml's: a script inside the repository that each `extra-check` job runs before its task, and `build-matrix` and `api` before they load the packages (`prepare`), and each `extra-check` after its task, always (`cleanup`): a sysctl, a volume, a database, a second account. A path that leaves the repository is refused; one the tag's commit does not hold fails the job before the task. |
| `node-version`, `node-version-file` | a Node release; a path | empty | As go-lib.yml's ([go-lib.md](go-lib.md#node-before-prepare)): the Node each job that runs `prepare` (`extra-check`, `build-matrix`, `api`) sets up before it. One or neither, refused in the plan otherwise. A release proof reads no cache, npm's included. |
| `private-modules` | JSON list | `[]` | As go-release.yml's ([go-release.md](go-release.md#private-modules)): the repositories of the caller's organization whose private modules `go.mod` requires, by name. The `modules` job fetches them with the app passed as the secrets `modules-app-id` and `modules-app-key`, in a private repository alone, and each job that builds reads them from its module cache. `[]` runs no `modules`, and no job reads a secret. |

## os-proof

The release proof proves the tree on the pull request's systems. os-proof adds the nightly's: for
each runner of `os`, it reads the newest seven nightly runs at the tag's tree. A run counts when it:

- is a run of an `os-proof-paths` file;
- ran on a schedule or a dispatch, on main;
- ran this repository's own code.

Each runner is then green, red or absent:

- `unit` is Linux's job;
- `os-leg <runner> …` and `os-report <runner> …` are that runner's jobs;
- a runner is green when every job of it is green in one of those runs.

| Mode | A runner red or absent |
|---|---|
| `require` | an error per runner, and the proof is red: `os-proof: require: N system(s) not green, …` |
| `report` | a warning per runner; the proof stays green |
| `off` | nothing is read and nothing printed; the output is `{}` |

An Intel macOS runner (`macos-15-intel`) is report-only under every mode: its state is printed and
never makes `require` red. Under `report`, an error from GitHub is a warning; under `require` it is red.
So is a list of a run's jobs that is not whole: the jobs are read as tree-proof reads them
([A run's jobs](tree-proof.md#a-runs-jobs)), and a runner whose job could not be read is never "not run".

## Outputs

| Output | Value |
|---|---|
| `proved` | `true` when a green whole-tree run proves the tag's tree, else `false`. |
| `proved-tree` | The tag's tree; empty when validate-sha refused the commit. |
| `proof-run`, `proof-source`, `proof-jobs` | As tree-proof's. |
| `os-proof` | A JSON object of each runner to `green`, `red` or `absent`; `{}` when `off`. |
| `ci-sha` | The commit of birdtable/ci the run used. |

## Jobs

| Job | Runs when | What it does |
|---|---|---|
| `proof` | always | `go-lib/release-plan.sh` (the settings, and the plan), validate-sha with `on-main: true`, tree-proof, `go-lib/os-proof.sh`. |
| `modules` | `proof` is green and `private-modules` is not `[]` | Red unless the repository is private, then validate-sha, the app token (contents: read on those repositories alone), `go-lib/release-modules.sh fetch` (go mod download, the token revoked), and the copy uploaded for `build-matrix`, `api` and `extra-check`, which each run `release-modules.sh use` after setup-go-lib. No caller command runs here. |
| `build-matrix <target>` | `proof` is green and `build-targets` is not empty | validate-sha, setup-go-lib with `cache: off`, `prepare` (when set), then go vet and go build of every package of each module for the target, with cgo off. |
| `api` | `proof` is green and `api` is true | validate-sha with every commit and tag, setup-go-lib with `cache: off`, `prepare` (when set, on this tag's tree alone), then apidiff of each module against its tag before this one. A tag of a new major version (`v2.0.0` after `v1.x`) passes: its API is new by design. |
| `extra-check <task> <runner>` | `proof` is green and `extra-checks` names a task | validate-sha with every commit and tag, setup-go-lib with `cache: off`, then `prepare` (when set), `go-lib/userns.sh` ([go-lib.md](go-lib.md#user-namespaces-on-ubuntu)), the task under the entry's `timeout`, for each task and system of `extra-checks`, and `cleanup` (when set, always). A release's tag commit is otherwise built as it is. |

There is no gate: `proof` is red on its own, and a caller's publish job needs the call.

## Failure messages

The proof job's are tree-proof's ([tree-proof.md](tree-proof.md#failure-messages)) and
validate-sha's ([validate-sha.md](validate-sha.md#failure-messages)), and these:

| Message | Why | What to do |
|---|---|---|
| `go-release-proof: refused: os-proof is not one of require report off` | the setting | Pass one of them. |
| `go-release-proof: refused: api is not true or false` | the setting | Pass `true` or `false`. |
| `go-release-proof: refused: api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0` | the setting | Pass a tag of the form `vX.Y.Z`, with its module's folder before it for a module in a folder, or nothing. |
| `go-release-proof: refused: tag is not empty, vX.Y.Z or vX.Y.Z-rc.N, with a module's folder before it or none, as tools/v0.8.0` | the setting | Pass the tag as it stands on the remote: `vX.Y.Z` or `vX.Y.Z-rc.N`, with its module's folder before it for a module in a folder, or nothing. No folder part is `.`, `..` or empty, and the value starts with no slash or dash. |
| `go-release-proof: refused: prepare script <p> is not a path inside the repository` · `… cleanup script …` | the setting is absolute, climbs out with `..`, or holds a backslash | Name a script in the repository. |
| `go-release-proof: refused: prepare script <p> does not exist` · `… cleanup script …` | the tag's commit holds no such file | Add the script, or fix the path. |
| `go-release-proof: refused: os is not a JSON list of runner labels` | the setting | Pass a list such as `["ubuntu-latest"]`. |
| `go-release-proof: refused: os-proof-paths is not a JSON list of files under .github/workflows` | the setting | Pass the nightly's file paths. |
| `go-release-proof: refused: build-targets is not a JSON list of GOOS/GOARCH` | the setting | Pass pairs such as `linux/amd64`. |
| `go-release-proof: refused: modules is not a JSON list of folders inside the repository` | the setting | As in go-lib.yml. |
| `go-release-proof: refused: private-modules is not a JSON list of repository names` · `… names "<name>", which is not a repository name: …` · `… names a repository twice` | the setting, judged in `proof` before `modules` mints a token: each name 1 to 100 letters, digits, `.`, `_` or `-`, not dots alone, once | Pass a list such as `["go-secret"]`, or `[]`. |
| `os-proof: <runner>: red in <run>` · `os-proof: <runner>: not run by any night of tree <tree>` | a system the nightly did not test green at the tree | Under `require`: run the nightly on that tree (re-run the night's run), then re-run the release. |
| `os-proof: require: N system(s) not green, so the release is not proven on every system` | the above, under `require` | As above. |
| `os-proof: GitHub did not list <file>'s runs: <error>` · `… run <id>'s jobs, page <n>: <error>` | the API refused or failed | Fix the cause and re-run. |
| `os-proof: GitHub's list of run <id>'s jobs is not whole: <reason>` | a reason of [tree-proof's](tree-proof.md#a-runs-jobs): a job left out or listed twice, more than 300, an empty answer, a run begun again | Re-run once the run has ended. |
| `api: module <m>: <tag> is a new major version after <tag>, so its API is new by design` | not a failure | Nothing. |

## The workflow's own rules

`go-lib/rules.sh` reads go-release-proof.yml by go-lib.yml's rules
([go-lib.md](go-lib.md#the-workflows-own-rules)), with these differences:

- `permissions` holds `contents: read` and `actions: read`, and nothing else;
- the `proof` job runs validate-sha before tree-proof;
- no job runs `test.sh`;
- every setup-go-lib is given `cache: off`;
- no job checks out the caller's code but through validate-sha (go-lib's own checkout at
  `job.workflow_sha` aside);
- every job but `proof` runs when `needs.proof.result == 'success' && fromJSON(needs.proof.outputs.run).<job>`;
- there is no `gate`;
- the file's first lines point to this page.

## Tests

`tests/release-proof` holds `os-proof` (GitHub's answers recorded as fixtures: report passes and
prints a red macOS leg; require is red and names it; off prints nothing), `os-proof-pages` (a system whose
job is on the second page, green and red), `os-proof-page-fails`, `os-proof-page-unread`, `plan` and `rules`, each
green on the repository and red under its planted break: `bash tests/run.sh release-proof`.
`tests/go-lib/api.sh` holds api's release cases. The canary calls the workflow on this repository's
own commits: main's, which validate-sha passes and tree-proof finds unproven, and the pull
request's head, which validate-sha refuses ([canary.md](canary.md)).
