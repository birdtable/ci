# ref-against-base.yml: one test at a ref and at its base, as a table and its diff

A reusable workflow that runs one test command at a ref and again at its base, each on a runner of its
own. It keeps each side's log lines after a marker as a table, and writes both tables, with a
`diff -u` of base's table against the ref's, to the job summary. The same text goes to an artifact
that [sticky-comment.yml](sticky-comment.md) posts to the pull request as one comment, kept up to date.
Its first caller is skein's budget run, label `ci:budget`.

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [What it runs, and with what](#what-it-runs-and-with-what)
- [The fixtures cache](#the-fixtures-cache)
- [The table](#the-table)
- [Refusals](#refusals)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

skein's budget run: the label `ci:budget` runs it at a pull request's head against its base, and a
dispatch runs it for any ref against the default branch. The `comment` job is the one that may write
the pull request, and it holds `pull-requests: write` alone, through its call of `sticky-comment.yml`
([own-ci.md](own-ci.md) allows that grant to that call at a commit, and reads the called file). Pin
both calls at a full commit of main that holds them, never `@main` in a real file.

```yaml caller=tests/docs/callers/ref-against-base.yml
# .github/workflows/budget-run.yml: the budget test at a pull request's head and at its base, with
# birdtable/ci. What each step does and every setting: birdtable/ci docs/ref-against-base.md
name: budget-run
on:
  pull_request:
    types: [labeled, synchronize]
  workflow_dispatch:
    inputs:
      ref:
        description: the branch, tag or commit to measure against the default branch
        required: true
        type: string
# birdtable/ci's standard concurrency block: a superseded run of a drain or a ci:full pull request is
# cancelled, and no other run ever is. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('budget-run-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('budget-run-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('budget-run-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('budget-run-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('budget-run-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('budget-run-ci-full-{0}', github.ref)
    || format('budget-run-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  table:
    if: ${{ github.event_name == 'workflow_dispatch' || contains(github.event.pull_request.labels.*.name, 'ci:budget') }}
    uses: birdtable/ci/.github/workflows/ref-against-base.yml@383e7cf74137130f9ed07e93df96f70a707f09b2 # main
    permissions:
      contents: read
    with:
      command: go test -count=1 -run '^TestBudget$' ./internal/budget
      marker: '^budget table:$'
      end: '^--- (PASS|FAIL)'
      ref: ${{ inputs.ref }}
      title: budget, ref against base
      name: budget
      fixtures-key: budget-fixtures
      fixtures-hash: internal/budget/testdata/**
      go-version-file: go.mod
  comment:
    if: ${{ always() && github.event_name == 'pull_request' && needs.table.outputs.comment-artifact != '' }}
    needs: table
    uses: birdtable/ci/.github/workflows/sticky-comment.yml@383e7cf74137130f9ed07e93df96f70a707f09b2 # main
    permissions:
      pull-requests: write
    with:
      header: budget
      body-artifact: ${{ needs.table.outputs.comment-artifact }}
```

On a fork's pull request GitHub gives the token no write, so the comment job fails there and the
summary still holds the tables.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `command` | string | required | The test, run by `bash -c` at the root of each side's checkout. Its exit status is the side's result. It reaches the step through the environment, never pasted into a script. `$FIXTURES` is the folder the cache keeps, and `$SIDE` is `ref` or `base`. |
| `marker` | string | required | A `grep -E` pattern: the table is the log lines after the first line it matches. |
| `end` | string | empty | A `grep -E` pattern: the table stops before the first line after the marker that it matches. Empty: the log's end. |
| `ref` | string | empty | The branch, tag or commit to measure. Empty: the pull request's head, else the run's commit. |
| `base` | string | empty | The branch, tag or commit to compare it with. Empty: the pull request's base, else the default branch. |
| `title` | string | `ref against base` | The heading of the summary and the comment: one line of 1 to 200 characters. |
| `name` | string | `ref-against-base` | The prefix of the run's artifacts (`<name>-ref`, `<name>-base`, `<name>-comment`), so that two calls in one run keep apart: 1 to 64 of `A-Za-z0-9._-`. |
| `fixtures-key` | string | empty | The `actions/cache` key of `$FIXTURES`, with `-ref` or `-base` after it for each side: 1 to 200 of `A-Za-z0-9._-`. Empty: no cache. |
| `fixtures-hash` | string | empty | One glob pattern whose `hashFiles` at each side joins the key, so fixtures follow the code that builds them. Needs `fixtures-key`. |
| `go-version-file` | string | empty | The file `setup-go` reads the Go version from at each side, with its cache off. Empty: no Go is set up. |
| `timeout-minutes` | number | `60` | Each side's timeout. |

## Outputs

| Output | Notes |
|---|---|
| `comment-artifact` | The artifact holding `comment.md`, for `sticky-comment.yml`'s `body-artifact`. Empty when the table job did not upload it. |
| `ref-sha` | The commit the ref resolved to when the run began. |
| `base-sha` | The commit the base resolved to when the run began. |
| `ref-status` | The command's exit status at the ref, as its side wrote it. Empty when it wrote none. |
| `base-status` | The same at the base. |
| `changed` | `true` when the two tables differ, `false` when they are the same, empty when a side has no table. |
| `ref-saved` | `true` when the cache holds the ref's fixtures after its run: restored by their exact key, or saved. |
| `base-saved` | The same for the base. |

## What it runs, and with what

The workflow's token reads the contents and nothing more, in every job: `permissions: contents: read`,
and no job asks for its own.

- `refs` checks out birdtable/ci at the workflow's own commit (`job.workflow_sha`) and runs
  `ref-against-base/inputs.sh`. It checks each input as text, then resolves the ref and the base to one
  commit each with `gh api`. No code of the caller's is fetched until both are known.
- `run`, once for each side, checks out that side's commit with `persist-credentials: false`, sets up
  Go when asked, restores the fixtures, and runs the command. The ref's red is the run's. The base's
  is reported in the table and holds nothing (`continue-on-error`), so a base that was already red
  still gives a table. Each side uploads its log, its exit status and what the cache did.
- `table` runs none of the caller's code. It checks out birdtable/ci at the workflow's own commit,
  reads the two artifacts as text with `ref-against-base/table.sh`, appends `summary.md` to the job
  summary, and uploads `comment.md`.

A called workflow sets no concurrency: the caller's file does.

## The fixtures cache

`$FIXTURES` is `$RUNNER_TEMP/fixtures`, restored by its exact key alone, with no `restore-keys`, so
fixtures another key built never stand in for these. Each side has a key of its own,
`<fixtures-key>-<side>[-<hash>]`. That way the base's fixtures never reach the ref's run, and the two
sides never race to save one key. The save runs `always()`: a command that goes red, over its budget
say, still keeps what it built. It is skipped when the exact key was restored, since a cache entry is
never written twice.

The cache is GitHub's, scoped by branch. A pull request's run saves into the pull request's own scope,
which reads the default branch's and nothing else's. A dispatch saves into the scope of the ref it was
dispatched on, whatever `ref` it measures. So a dispatch on the default branch with a `ref` of another
branch writes fixtures that branch's code built into the default branch's scope. Starting a dispatch
takes write access to the repository.

## The table

A table is the lines after the first line `marker` matches, up to the first later line `end` matches.
Carriage returns are dropped, blank lines before and after it are taken off, and so is the indent its
lines share. Each table, and the diff, goes in a code fence one backtick longer than the longest run of
backticks in it, three at least. No line of a log can close the fence and be read as Markdown (a link,
an image, an @mention) in the summary or the comment. A side with no line after the marker, or no log,
has no table and gives no diff, and the summary says so. A side's exit status and cache result are
read for their word alone (digits; `success`).

A comment holds 65536 characters at most. When `comment.md` is over 60000, it is the title and a link
to the run's summary alone, and the summary keeps the tables.

## Refusals

Each is one `::error title=ref-against-base::` line from `refs`, before any of the caller's code is
fetched.

| Message | Why |
|---|---|
| `command is empty: …` | no test to run |
| `marker is empty: …` | no table to keep |
| `marker is not an extended regular expression grep -E takes` · `end is …` | `grep -E` cannot compile it |
| `ref '<ref>' is not a branch, a tag or a commit` · `base …` | a leading `-` or `/`, `..`, `//`, a trailing `/`, or a character outside `A-Za-z0-9._/-`, printed as `?` |
| `name is not 1 to 64 of [A-Za-z0-9._-], …` | an artifact name it cannot use |
| `title is not one line of 1 to 200 characters` | a heading it cannot print |
| `fixtures-key is not 1 to 200 of [A-Za-z0-9._-]` | a key it cannot use |
| `fixtures-hash is set and fixtures-key is not: …` · `fixtures-hash is not one glob pattern on one line` | a hash with no key, or on two lines |
| `go-version-file is not a path inside the repository` | a leading `/`, `..`, or a character outside `A-Za-z0-9._/-` |
| `ref '<ref>' names no commit of <repository>` · `… names no single commit …` · `base …` | GitHub found no commit for it |

## The workflow's own rules

`tests/ref-against-base/rules.sh` reads `ref-against-base.yml` and is red, naming the rule, on a copy
that asks for more than `contents: read` (at the top or in a job), reads a secret, puts `${{ }}` in a
`run:` script, drops `persist-credentials: false` from a checkout, saves the fixtures only when the
command is green, or restores them by another key than their own.

## Tests

`bash tests/run.sh ref-against-base`: `inputs.sh` and `table.sh` on cases (every refusal, the
cut, the indent, the diff, the fence, the comment's limit) and the workflow's rules, each case green on
the tree and red under its planted break. `canary.yml` calls the workflow on each pull request of
birdtable/ci ([canary.md](canary.md)).
