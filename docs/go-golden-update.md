# go-golden-update.yml: write a Go program's goldens by hand

`.github/workflows/go-golden-update.yml` runs `go test -count=1 -run <pattern> <package> -update` at a
branch's head on Linux and uploads what that changed: each changed or new file, and one `git diff` of them
all, as one artifact. A caller's dispatch-only `golden-update.yml` calls it. It pushes nothing: the person
who dispatched it downloads the artifact, reads the diff, and commits the goldens themselves with the cause,
as every rewrite made with `-update` is. No gate passes `-update`, and this is not a gate.

```
  dispatch (branch, package, pattern) ─► caller's golden-update.yml ─► go-golden-update.yml (contents: read)
     inputs: branch, package, pattern, prepare, go-version-file, own-module, timeout-minutes
                │ red: a refused input, before the caller's code is fetched
                ▼
     head:    git ls-remote refs/heads/<branch> on the caller's repository: exactly one commit
              (anonymous in a public repository; with the job's token, in that step alone, in another)
                ▼
     checkout of that commit (no credential kept) ─► tree: go-version-file, prepare, the package's go.mod
                ▼ set up Go ─► prepare ─► userns.sh ─► go test -update
                ▼ whatever the tests did (not when cancelled)
     changed goldens ─► artifact goldens-<run id>: goldens.diff, files/, written-at-commit.txt
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [What the dispatcher gets](#what-the-dispatcher-gets)
- [Refusals](#refusals)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

The caller's file is dispatch-only and sets the concurrency, since a called workflow sets none: the standard
block of [own-ci.md](own-ci.md), which cancels an older dispatch on the same ref and never a run on main.
Pin the call by full commit, never `@main` in a real file.

```yaml caller=tests/docs/callers/go-golden-update.yml
# .github/workflows/golden-update.yml: write a Go program's goldens by hand, with birdtable/ci.
# What each step does and every setting: birdtable/ci docs/go-golden-update.md
name: golden-update
on:
  workflow_dispatch:
    inputs:
      branch:
        description: the branch whose head the goldens are written at
        required: true
        type: string
      package:
        description: the package, as a ./ path (./internal/journeys)
        required: true
        type: string
      pattern:
        description: the tests to run, as go test's -run pattern
        required: true
        type: string
# birdtable/ci's standard concurrency block: a pull request or a dispatch cancels this file's older run
# on the same ref, and no other run is ever cancelled. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ (github.event_name == 'pull_request' || github.event_name == 'workflow_dispatch')
    && github.ref != 'refs/heads/main' && !startsWith(github.ref, 'refs/heads/drain-')
    && !startsWith(github.head_ref, 'drain-') && !startsWith(github.ref, 'refs/tags/')
    && !(github.event.action == 'synchronize' && github.event.pull_request.draft)
    && github.workflow_ref || github.run_id }}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  update:
    uses: birdtable/ci/.github/workflows/go-golden-update.yml@fe65c45e2e9ef68517c00b183e32e8c02be56541 # main
    with:
      branch: ${{ inputs.branch }}
      package: ${{ inputs.package }}
      pattern: ${{ inputs.pattern }}
      prepare: ci/golden-setup.sh
```

A repository whose goldens live in a `go.work` workspace, one plugin to a module, passes
`go-version-file: go.work` and `own-module: true`, and its dispatch's `package` is `./plugins/<name>`.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `branch` | string | required | A plain branch name of the caller's repository. |
| `package` | string | required | `./` and a path with no `..` and only `A-Za-z0-9_./-`, or `./...`. |
| `pattern` | string | required | go test's `-run` pattern: non-empty, one line. |
| `prepare` | string | empty | A script of the caller's repository, tracked with mode 100755 (a path of `A-Za-z0-9_./-` inside the repository, no `..`, no leading `/` or `./`), run after checkout and Go's setup, before the tests. It may write `GITHUB_ENV` and `GITHUB_PATH`. It need not set `kernel.apparmor_restrict_unprivileged_userns`: `go-lib/userns.sh` runs after it ([go-lib.md](go-lib.md#user-namespaces-on-ubuntu)). |
| `go-version-file` | string | `go.mod` | The file setup-go reads the version from (`go.work` for a workspace): a tracked regular file. |
| `own-module` | boolean | `false` | Requires the package to be a module of its own: a folder with a tracked, regular `go.mod`, no symlink in its path. Refused with `./...`. |
| `timeout-minutes` | number | `60` | The job's timeout, 1 to 360. |

Every input reaches a step through `env:` alone, never pasted into a script.

## Outputs

| Output | Notes |
|---|---|
| `artifact` | `goldens-<run id>` when the artifact was uploaded, empty otherwise (a refused input, a cancelled run). |
| `sha` | The commit the goldens were written at: the branch's head when the run began. Empty when refused. |

## What the dispatcher gets

The artifact `goldens-<run id>`, kept 7 days, holds `goldens.diff` (`git diff --binary` of every changed,
new or deleted file against the commit), `files/` (each changed or new file at its path, to copy over the
working tree) and `written-at-commit.txt` (the commit the goldens were written at; apply the diff there).
The upload runs when a test failed, since a test can fail after it wrote its golden. It is an error for it to
find nothing to upload. A change outside a `testdata/` folder is a warning on the file. A changed path that
is a symlink, or runs through one, is an error naming it and is never copied: the step is red, and the others
are still copied.

## Refusals

Each is red at the first input step, before the caller's code is fetched: a branch that begins with `-` or
`refs/`, is 7 to 40 hex characters (a commit's name), holds a character outside `A-Za-z0-9._/-`, leads or
trails with `/`, or is a name `git check-ref-format --branch` refuses; a package, pattern, `prepare`,
`go-version-file`, `own-module` or timeout that breaks the table above. The next step reads
`refs/heads/<branch>` on the caller's repository with `git ls-remote` and is red unless exactly one commit
comes back; the checkout takes that commit's sha, never the input's text, so no dispatch runs a fork's
commit or a tag's. Then the tree is read: `go-version-file` and `prepare` are files git tracks at that
commit (`prepare` with mode 100755), and with `own-module` the package holds its own `go.mod`.

## The workflow's own rules

`go-lib/rules.sh` reads go-golden-update.yml by go-lib.yml's rules
([go-lib.md](go-lib.md#the-workflows-own-rules)), with these differences:

- one job, `update`; `permissions` holds `contents: read` alone, once, at the top; no secret; no `git push`;
- no `concurrency:` (the caller sets it);
- a `run:` script reads no `${{ }}`: every input reaches it through `env:`;
- setup-go is given `cache: false`;
- the caller's code is checked out at `steps.head.outputs.sha` alone, with `persist-credentials: false`;
- the changed-goldens step and the upload run `if: ${{ !cancelled() ... }}`, and the upload names
  `if-no-files-found: error`;
- the file's first lines point to this page.

## Tests

`tests/golden`, run by `bash tests/run.sh golden`: `inputs` (every refusal above, and a plain call passing),
`head` (one commit, no branch, a tag of that name, two refs, another ref, a bad sha, a failed ls-remote),
`tree` (the files read and run are tracked, regular and executable where asked; own-module's go.mod and
symlinks), `test` (go's arguments, with go stubbed), `changed` (the artifact's files, the diff, the warning
and a symlink refused) and `rules` (the workflow with each rule planted broken is red). Each case runs green
and, with its planted break, red. No real Go is run.
