# own-ci

No repository owns CI: every workflow file of a repository calls birdtable/ci and holds nothing of
its own. `actions/verdict` checks it with `own-ci: true`, and a weekly sweep checks every public
repository.

## What a thin caller is

Every job of every `.github/workflows/*.yml` and `*.yaml` is one of:

| The job | Why it is allowed |
|---|---|
| `uses: birdtable/ci/.github/workflows/<name>.yml@main`, or `@<40-hex>`, with `with:` | a call of the standard |
| steps that are each `uses: birdtable/ci/actions/verdict@<40-hex>` or `actions/nightly-report@<40-hex>` with `with:`, on `ubuntu-latest` | the standard's own two jobs, which no called workflow stands for |

A call holds only `name`, `needs`, `if`, `uses`, `with`, `permissions`, `strategy` and `concurrency`.
The standard's two jobs hold only `name`, `needs`, `if`, `runs-on`, `timeout-minutes`, `permissions`
and `steps`, and a step only `id`, `name`, `if`, `uses` and `with`. So no `env:`, `defaults:`,
`shell:`, `container:` or `services:`: the actions run bash, and any of these would run the
repository's own code inside it. A shared workflow runs with `GITHUB_TOKEN` alone, so a `secrets:`
key is red, with one exception: a job that calls `go-release.yml` at a 40-hex commit may pass
`modules-app-id` and `modules-app-key`, by those names, which let it read private modules.
`secrets: inherit` and any other name are red.

A file holds only `name`, `run-name`, `on`, `permissions`, `concurrency` and `jobs` at the top,
states its `permissions:`, so its token never has the repository's default, and has the standard
concurrency block below as its `concurrency:`.

Anything else is red: a `run:` step anywhere, a job with another action's step (an
`actions/checkout` too), and a call of any other reusable workflow, a local `./` one included.

One list of deferred workflows is the exception: `actions/verdict/own-ci-exceptions.txt`, in this
repository, names each by `<owner>/<repository> <file> <sha256 of the file's bytes>`. own-ci does
not judge such a file as a caller, whatever steps it holds, and says so in its log; it is still red
on `pull_request_target` and `workflow_run`. The entry pins the content: a deferred file whose bytes
differ from its pin is judged as a caller, which is red, and the line says its entry changes only by
a change to birdtable/ci, so every edit to a deferred workflow is reviewed here. The match is on
`GITHUB_REPOSITORY` (which no job can set) and the file name together, so the same file name in
another repository is red, and a caller has no input to extend the list. An entry leaves the list
when its workflow becomes a call of birdtable/ci. Today: gragas `golden-update.yml` and
`install-run.yml`, gragas-plugins `golden-update.yml` and `red-bundle.yml`.

What a repository would keep as a job of its own is one of three things: something the standard
already does, which it drops; something the standard lacks and more than one repository uses, which
becomes an input in birdtable/ci; or the product's own test, which belongs in its Taskfile or its
tests and runs through the standard.

No permission asks to write, at the top or on a job, with two exceptions:

- a call of `go-release.yml` at a full 40-hex commit may ask for `contents: write`, and nothing more
  (at `@main`, a tag or any other ref the call itself is red, whatever it asks for);
- the nightly report's job may ask for `issues: write` and `actions: write`.

## The concurrency block

Every caller has one `concurrency:`, the same in every repository: a superseded run is
cancelled, and nothing else is. `actions/verdict/concurrency.yml` holds it; `tools/callers` writes it
into every caller it writes, in place of whatever block the file had (its notes name each block
replaced), and own-ci is red on a file whose `concurrency:` is missing or is any other value. The
value is compared as parsed, so a caller may fold or quote it as it likes:

```yaml
concurrency:
  group: >-
    ${{ (github.event_name == 'pull_request' || github.event_name == 'workflow_dispatch')
    && github.ref != 'refs/heads/main' && !startsWith(github.ref, 'refs/heads/drain-')
    && !startsWith(github.head_ref, 'drain-') && !startsWith(github.ref, 'refs/tags/')
    && !(github.event.action == 'synchronize' && github.event.pull_request.draft)
    && github.workflow_ref || github.run_id }}
  cancel-in-progress: true
```

| The run | Its group | So |
|---|---|---|
| a pull request, any type but a push to a draft | the file and the pull request's ref (`github.workflow_ref`) | a newer run of the same file on the same pull request cancels it |
| a dispatch on a branch other than main or `drain-*` | the file and the branch | a newer dispatch of the same file on the same branch cancels it |
| a push (main or any branch), a schedule, the merge queue, a tag | the run's own id | never cancelled, and a run waiting behind it is never dropped |
| a dispatch on main, on a `drain-*` branch or on a tag | the run's own id | never cancelled |
| a pull request from a `drain-*` branch (a batch) | the run's own id | never cancelled |
| a push to a draft, whose tests the caller skips | the run's own id | a run that reads nothing never cancels one that reads (`docs/public-text.md`) |

`cancel-in-progress` is `true` throughout: a group no other run shares has nothing to cancel. A
re-run keeps its run's id, so the re-run of a run that is never cancelled is never cancelled either. `tests/callers/standard.sh` evaluates
the group for each row of this table, and is red under a planted break of the `drain-*` rule.

The block is the caller's only one: own-ci is red on a job of the caller that sets its own
`concurrency:`, since a job group cancels a call whatever the top-level group says, a run on main,
a `drain-*` batch or a tag among them. A called workflow of birdtable/ci declares none of its
own but `public-text.yml`, whose group names `public-text` and so is never the caller's.

## Use

On the verdict step of the test workflow, the one a ruleset requires:

```yaml
      - uses: birdtable/ci/actions/verdict@077c7642edae75468549a600da9e600842b5730e # main
        with:
          needs: ${{ toJSON(needs) }}
          own-ci: true
```

It judges every workflow file of the repository, not only the one the step is in, so one verdict
step switches it on. Without the input nothing is checked.

Pin `verdict` at a commit of main that has `own-ci`: an earlier one does not know the input.

The check reads the workflow files of the run's commit from GitHub, not from a checkout, so the job
needs `contents: read` and no checkout. It needs `yq` v4 and `jq`, which `ubuntu-latest` has.

## The weekly sweep

`.github/workflows/own-ci-sweep.yml` runs each Monday, and by hand. It applies the same rules to the
default branch of every public, unarchived repository of the organisation but `ci` and `.github`,
whether or not the repository's verdict passes `own-ci`, and its summary has each repository, green
or red. A private repository is not read, since the run's token cannot and it holds no other; its
own verdict step checks it.

By hand, for one repository:

```sh
REPO=<owner>/<name> REF= bash actions/verdict/own-ci.sh
```

## Failure messages

| Message | Why | What to do |
|---|---|---|
| `<file>: <job>: has steps of its own (<n> run:); a job is a call of birdtable/ci` | the job is not a call, nor the standard's verdict or report | Drop it, make it an input of the standard, or move it to the repository's Taskfile. |
| `<file>: <job>: names an action of birdtable/ci at a ref that is not a 40-hex commit` | `@main`, a tag or a short sha | Pin the full commit, with `# main` after it. |
| `<file>: <job>: calls a workflow that is not birdtable/ci's` | a job-level `uses:` of another reusable workflow | Call birdtable/ci's. |
| `<file>: <job>: calls birdtable/ci at a ref that is neither main nor a 40-hex commit` | a branch or tag, which no review stands behind | Call `@main` or a commit of main. |
| `<file>: <job>: calls go-release.yml at a ref that is not a 40-hex commit` | `@main`, a tag or a branch, on the one call that may write | Call `go-release.yml` at a full commit of main. |
| `<file>: <job>: passes secrets:, and only go-release.yml and go-lib.yml at a 40-hex commit take them: modules-app-id and modules-app-key` | `secrets: inherit`, another name, secrets on another call, or on `go-lib.yml@main` | Take it out, or name only those two on the `go-release.yml` or `go-lib.yml` call, at a full commit of main. |
| `<file>: <job>: sets <keys>, which … does not take` · `<file>: sets <keys> at the top, which a caller does not take` | a key outside the lists above | Take it out. |
| `<file>: <job>: runs on something other than ubuntu-latest` · `has a step with no with:` | the standard's job is changed | Copy it from the page of the workflow it follows. |
| `<file>: runs on pull_request_target or workflow_run, …` | the file would run a fork's change with the repository's token | Run on `pull_request`. |
| `birdtable/ci@<sha> is not a commit of birdtable/ci's main (compare says …)` | a pin of a commit that exists only in a fork, or that main does not hold | Pin a commit of main. The check asks GitHub to compare it with main, so the verdict job needs `contents: read`. |
| `<file>: has no top-level permissions:, …` | the token would have the repository's default | State them, `contents: read` first. |
| `<file>: has no concurrency:, …` · `<file>: its concurrency: is not birdtable/ci's standard block …` | a superseded run would never be cancelled, or a run that must finish could be | Write the block of "The concurrency block", or run `tools/callers/generate.mjs` again. |
| `<file>: <job>: sets a job-level concurrency:, …` | a run on main, a `drain-*` batch or a tag could be cancelled | Delete the job's `concurrency:`; the file's top-level block is its only one. |
| `cannot read the standard concurrency block, …` · `the standard concurrency block, …, has no group` | `concurrency.yml` is missing beside `own-ci.sh`, or broken | Run the verdict action at a commit of main that has it. |
| `<file>: <job>: asks to write: <scopes>` · `<file>: the top-level permissions ask to write: <scopes>` | a permission beyond the two above | Take it out; for a release, call `go-release.yml` at a commit. |
| `cannot read the workflows of <repository>: the job needs contents: read` | the token cannot read the files | Give the verdict job `contents: read`. |
| `yq is not on PATH: run the verdict job on ubuntu-latest` | the runner has no `yq` | Run the verdict job on `ubuntu-latest`. |
| `<file>: not YAML this check can read` · `not one workflow with jobs` · `a job id is not …` · `a workflow's file name holds a character …` · `<file> is not a plain file` | the check cannot judge the file, so it is red | Fix the file. |

## Tests

`tests/own-ci/<case>/` holds one case per rule (`concurrency-missing`, `concurrency-other` and
`concurrency-one-line` and `concurrency-on-call` for the concurrency block), each a folder of workflow files, most with a planted
break of `own-ci.sh`. `bash tests/run.sh own-ci` runs them; it needs `yq`. standard-test.yml's
`script-tests` job also reads this repository's own workflows from GitHub with it.
