# own-ci

No repository owns CI: every workflow file of a repository calls birdtable/ci and holds nothing of
its own. `actions/verdict` checks it on every run unless its step has `own-ci: false`, and a weekly
sweep checks every public repository.

## What a thin caller is

Every job of every `.github/workflows/*.yml` and `*.yaml` is one of:

| The job | Why it is allowed |
|---|---|
| `uses: birdtable/ci/.github/workflows/<name>.yml@main`, or `@<40-hex>`, with `with:` | a call of the standard |
| steps that are each `uses: birdtable/ci/actions/verdict@main` or `actions/nightly-report@main`, or either at `@<40-hex>`, with `with:`, on `ubuntu-latest` | the standard's own two jobs, which no called workflow stands for |

The ref is `main`, exactly as written, or a 40-hex commit of main, for every call and action; a branch, a
tag, `Main`, an upper-case hex or a short sha is red. [SPEC.md](../SPEC.md), section 9, says what protects
main, since a call that writes or passes a secret runs what main holds that day.

A call holds only `name`, `needs`, `if`, `uses`, `with`, `permissions`, `strategy` and `concurrency`.
The standard's two jobs hold only `name`, `needs`, `if`, `runs-on`, `timeout-minutes`, `permissions`
and `steps`, and a step only `id`, `name`, `if`, `uses` and `with`. So no `env:`, `defaults:`,
`shell:`, `container:` or `services:`: the actions run bash, and any of these would run the
repository's own code inside it. A shared workflow runs with `GITHUB_TOKEN` alone, so a `secrets:`
key is red, with two exceptions: a job that calls `go-release.yml` or `go-lib.yml` may pass
`modules-app-id` and `modules-app-key`, by those names, which let it read private modules, and a job that
calls `public-text.yml` may pass `names` from `secrets.PUBLIC_TEXT_NAMES`. `secrets: inherit` and any
other name are red. The two module secrets are held to their values too, one app's pair:
`${{ secrets.MODULES_APP_ID }}` and `${{ secrets.MODULES_APP_KEY }}`, or `${{ secrets.BIRDTABLE_APP_ID }}`
and `${{ secrets.BIRDTABLE_APP_KEY }}`, each written so. Another secret, or one of each pair, is red.

No other expression in the file reads a secret: not in a `with:`, an `if:` (with `${{ }}` or without), a
`run-name:` or a key, and not one of the names above outside its place. An expression reads a secret when
it names the `secrets` context, in capitals or not, by a name (`secrets.X`), by an index (`secrets['X']`)
or whole (`toJSON(secrets)`). So `secrets.GITHUB_TOKEN` is red too: write `github.token`. The word in
plain text, in a quoted string, or as a property of another context (`needs.a.outputs.secrets`) is not a
read.

Every key is written out. A merge key (`<<`) is red in any spelling, with an alias or a value of its own, and so
is an alias in a key's place. An alias for a value is followed, and judged as what it stands for.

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
when its workflow becomes a call of birdtable/ci. Today: none.

What a repository would keep as a job of its own is one of three things: something the standard
already does, which it drops; something the standard lacks and more than one repository uses, which
becomes an input in birdtable/ci; or the product's own test, which belongs in its Taskfile or its
tests and runs through the standard.

No permission asks to write, at the top or on a job, with five exceptions:

- a call of `go-release.yml` may ask for `contents: write`, and nothing more; or, its path spelled
  `birdtable/ci/.github/workflows/go-release.yml` as written, for `contents: write`, `id-token: write` and
  `attestations: write`, all three, and nothing more. The two are for its job `sign`, which attests a
  release's files by the run's own identity ([go-release.md](go-release.md#a-signed-release)). A call of
  `go-release.yml` at `main` grants all three, whether or not it sets `attest`: GitHub refuses a call whose
  job asks for more than its caller grants, a skipped job too. `contents: write` alone is for a call at a
  commit from before `sign`. One of the two without the other is red, and so are the two without
  `contents: write`. A file with a call that grants all three runs on `push`, `schedule` and
  `workflow_dispatch` alone;
- a call of `tag-push.yml` may ask for `contents: write` and `pull-requests: write`, and
  nothing more. The call must not run on `pull_request`:
  [tag-push.md](tag-push.md) says why, and what its concurrency block must be;
- a call of `sticky-comment.yml`, its path spelled
  `birdtable/ci/.github/workflows/sticky-comment.yml` as written, may ask for `pull-requests: write`, and
  nothing more. own-ci reads `sticky-comment.yml` at the ref called too, main's own file for a call at
  `@main`, since the call hands the grant to it. A job of it writes by its own `permissions:`,
  else by the file's top level, else by the call's grant: a job with no `permissions:` in a file with
  none holds `pull-requests: write`. own-ci is red when a job that writes asks for more
  than `pull-requests`, has a checkout step, a `run:` step, a local action or a container, calls a
  workflow, or names an action at anything but a 40-hex commit: a job that writes a pull request reads
  none of its code, and posts its body as text ([sticky-comment.md](sticky-comment.md));
- a call of `npm-release.yml`, its path spelled `birdtable/ci/.github/workflows/npm-release.yml` as
  written, may ask for `id-token: write`, and nothing more: npm takes the run's identity in place of a stored
  secret ([npm-release.md](npm-release.md)). It takes no `secrets:`;
- the nightly report's job may ask for `issues: write` and `actions: write`.

## The concurrency block

Every caller has one `concurrency:`, skein's (birdtable/skein#637), with each group named for its
file: a newer run of a drain's ready pull request, or of a pull request labelled `ci:full`, cancels
the older one, and nothing else is ever cancelled. A label that is not one of `ci:full`, `ci:os` and
`ci:race-all` is no cause to cancel anything either: its `labeled` event has a group of its own. `actions/verdict/concurrency.yml` holds it, with
`@FILE@` for the file's name without `.yml` or `.yaml`; `tools/callers` writes it into every caller it
writes, in place of whatever block the file had (its notes name each block replaced), and own-ci is
red on a file whose `concurrency:` is missing or is any other value. The value is compared as parsed,
with `@FILE@` read as the file's own name, so a caller may fold or quote it as it likes, and no two
files of a repository share a group. A `test.yml`'s:

```yaml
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
```

| The run | Its group | So |
|---|---|---|
| a `drain-*` pull request marked ready, or labelled `ci:full` | `<file>-<ref>` | a newer run of the same file on the same drain cancels it |
| a `labeled` event for a label other than `ci:full`, `ci:os` and `ci:race-all` (a milestone or triage label, say), on any pull request | `<file>-label-<run id>` | never cancelled, and it cancels no running proof |
| a builder's pull request labelled `ci:full` | `<file>-ci-full-<ref>` | a newer run of the same file for the same pull request cancels it; a fork's pull request of the same branch name has its own group |
| any other pull request run: unlabelled, a push to a drain not labelled, a draft | `<file>-<run id>` | never cancelled, and it cancels nothing |
| an `edited` event that changes neither the title nor the body (a base-branch change, say), a ready `drain-*` pull request included | `<file>-unread-<run id>` | never cancelled, and it cancels nothing: a drain's running scan of its head is not swapped for a skipped run |
| a run on a tag: a tag push, or a dispatch on the tag's ref | `<file>-release-<tag>` | never cancelled; a second run of the same file for the same tag waits for the first, so two publishes of one tag never race, and a different tag has its own group |
| a push (main or any branch), a schedule, the merge queue, a dispatch on a branch (a dry run among them) | `<file>-<run id>` | never cancelled, and a run waiting behind it is never dropped |

A re-run keeps its run's id, so the re-run of a run that is never cancelled is never cancelled either.
`tests/callers/standard.sh` evaluates the group, `cancel-in-progress` and the test caller's two `if:`s
for each row, and is red under a planted break of the drain rule.

The block is the caller's only one: own-ci is red on a job of the caller that sets its own
`concurrency:`, since a job group cancels a call whatever the top-level group says, a run on main,
a `drain-*` batch or a tag among them. A called workflow of birdtable/ci declares none of its
own but `public-text.yml`, whose group names `public-text` and so is never the caller's.

## The test caller

The file whose job calls `go-lib.yml` or `content.yml` is skein's `test.yml` in shape:
`actions/verdict/test-caller.yml` holds its `on:`, the call's `if:` (`ci-if`) and the verdict job's
`if:` (`verdict-if`). `tools/callers` writes them, and own-ci is red on a test caller of a public
repository with any other:

- `on:` is a pull request marked ready or pushed to, the merge queue and a push to main; a caller
  with a job named `tag` also runs on a push of a `v*` tag (`on-tags`). Any other trigger the file had
  is not carried, and the notes name it.
- `on:` has no `labeled`, so a label alone starts no run. GitHub takes a required check from the newest
  run of the workflow at a head, so a label's run that writes no verdict blocks the merge of a pull
  request that was green. The next run reads the labels: a drain is opened as a draft, gets its labels
  and is then marked ready; a builder puts `ci:full` on before the last push. A label added after that
  is read once the pull request goes to draft and ready again, or gets another push. While `ci:full` is
  on, each push is a whole run.
- A caller that still has `labeled` in its `on:` (`on-old`, `on-tags-old`) is green too, under the same
  `if:`s; `tools/callers` writes it without.
- A verdict step passes no `other-label:`, which the verdict action does not take: red on every caller,
  a private repository's too.
- The call runs on the merge queue, on a pull request labelled `ci:full`, and on a `drain-*` pull
  request once it is marked ready; never on a push, so a push to main runs nothing.
- The verdict job runs on every run but a push's. A green verdict on a pull request means the suite ran
  at that head: a pull request whose call is skipped is red ([verdict.md](verdict.md#inputs)).

A private repository's test caller has a shape of its own (the verdict action passes the repository's
visibility as `PRIVATE`). One that runs on `pull_request`, `pull_request_target` or `merge_group` is held to
two rules:

- a job that calls `go-lib.yml` or `content.yml` has no `if:`;
- the verdict job has `if: ${{ always() }}`, or `always()` without the braces, and nothing beside it.

Never copy the two `if:`s above into a private repository. Both start with
`!github.event.repository.private`, so they skip the call and the verdict there, GitHub counts a skipped
required check as a pass, and the pull request could merge with nothing tested. own-ci runs inside the
verdict job, so it cannot catch a verdict that is skipped in every run: look at the pull request's checks once
after the file is written, and see that `verdict` ran.

The file's `on:` is not read, and a private file that runs on none of the three events is not read as a test
caller at all. `tools/callers/generate.mjs --private` writes a test caller with `on: pull_request` alone.

A long run (`go-nightly.yml`, `go-flake-hunt.yml`) starts on its
schedule or by `workflow_dispatch`, never on a pull request, a label or a push.

A file that makes a release's artifact by hand ([content.md](content.md#artifact)) is not read as a test
caller, in a public repository too, when all of this holds:

- its `on:` is `workflow_dispatch` alone, with no `inputs`;
- every job is a call of `content.yml` or of `proof-join.yml`, so it has no verdict job;
- no job has an `if:` or a `name:`, and no job's id is `verdict`.

A dispatch on a pull request's branch reports its jobs at that head, and a skipped call is reported under
its own name, as a pass: a call named `verdict` could stand for the required check with nothing tested. A
file that misses any part is judged as a test caller, and every other rule here reads the file either way.

## The secrets scan's settings

A call of `go-lib.yml`, `content.yml`, `make-lib.yml` or `tag-push.yml` may turn its secrets scan off or
name it another rules file. own-ci is not red on that. It names each such setting on every run, in a
warning and in the job's summary, whether the run is green or red and whether the scan ran or not. The one
exception is a run that stops at a workflow file own-ci can't read, or at a merge key: it is red before the
settings are read, and names none.

| Setting | Of | Named when |
|---|---|---|
| `secrets-range` | `go-lib.yml`, `content.yml` | it is `false`, or not written as `true` or `false` |
| `secrets-config` | `go-lib.yml`, `content.yml`, `tag-push.yml` | it is a path other than `.gitleaks.toml`, or not written as a path |
| `leaks-config` | `make-lib.yml` | the same |

The check does not hold these settings: land a change of one only on a reviewer's verdict that names it. An
expression is named as one that cannot be read, never by its text. `own-ci: false` turns this off with the
rest. The weekly sweep lists the same lines under each repository.

## One file reports each required check

The required checks of a caller are `verdict` and `public-text / public-text`. GitHub knows a check by its
name on a commit, whatever file it came from, and a skipped job is a pass. So a job named `verdict` in a
second file, a nightly run by hand on a pull request's branch say, could stand for the pull request's own
with nothing tested. own-ci is red on the second file. A run by hand of the test file itself does the same: it
reports `verdict` at that head beside the pull request's own. So own-ci is red on a job `verdict` that a
`workflow_dispatch` can start, in any file.

| The files that report the name | Red |
|---|---|
| one, and no `workflow_dispatch` starts it | nothing |
| one, or the one of several that runs on `pull_request`, and it has a `workflow_dispatch` | that file's job `verdict` |
| more, and one of them runs on `pull_request` | each other file, with the one the check is meant for |
| more, and none or several of them run on `pull_request` | all of them, since the one meant cannot be told |

A job reports its `name:`, or its id when it has none, read in lower case and without the spaces around it. A
`name:` that is empty counts as the id. A call reports its name alone when it is skipped. A `name:` that is an
expression is red, in any job of any file, since it cannot be read. A file that runs on
`workflow_call` alone is left out: its jobs report under the caller's job. A deferred workflow is read here
too. Give the second file's job a name of its own: `nightly-verdict` in a nightly.

In a private repository, a file that runs on none of `pull_request`, `pull_request_target` and `merge_group` may
have both a `workflow_dispatch` and a job `verdict`: it has no pull request's run, nor a merge queue's, that
its run by hand could stand for.

**The `verdict` read before a merge is the pull request's own run.** This rule stays for good, for the file that
reports `verdict` as much as for a second one: before a pull request lands, check that its green `verdict` is
from the test file's run on `pull_request` (or the merge queue's), at that head. The run's page names its event.

No check of the files closes it. GitHub runs a dispatch from the file on the branch it is started on, and
someone who can push writes that file: on a branch of their own they can add the trigger back, turn own-ci
off, or make `verdict` a job that judges nothing. own-ci reads the files of the run it is in, and says nothing
of another run at the same head. Nor does it judge two jobs of one name in one file.

## Use

The verdict step of the test workflow, the one a ruleset requires, runs it with no input:

```yaml
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
```

It judges every workflow file of the repository, not only the one the step is in. An `own-ci: true`
that a caller still has says what the default does, and may go with the caller's next change.

A repository that has a workflow with steps of its own turns the check off by name:

```yaml
          own-ci: false
```

The verdict then says so in its log and its job summary on every run:
`own-ci: off, by own-ci: false on this step: it does not check that the repository's workflows are calls of birdtable/ci`.
Nothing else turns it off: any value but `true` or `false`, an empty one too, is red, naming the
input. The `gate` job of `content.yml` and of `make-lib.yml` has `own-ci: false`, since it judges
that workflow's own jobs; the caller's verdict step checks the caller.

The check reads the workflow files of the run's commit from GitHub, not from a checkout, so the job
needs `contents: read` and no checkout. It needs `yq` v4 and `jq`, which `ubuntu-latest` has.

## The weekly sweep

`.github/workflows/own-ci-sweep.yml` runs each Monday, and by hand. It applies the same rules to the
default branch of every public, unarchived repository of the organisation but `ci` and `.github`,
whether or not the repository's verdict has `own-ci: false`, and its summary has each repository, green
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
| `<file>: <job>: names an action of birdtable/ci at a ref that is neither main nor a 40-hex commit` | a branch, a tag or a short sha | Call it at `@main`. |
| `<file>: <job>: calls a workflow that is not birdtable/ci's` | a job-level `uses:` of another reusable workflow | Call birdtable/ci's. |
| `<file>: <job>: calls birdtable/ci at a ref that is neither main nor a 40-hex commit` | a branch or tag, which no review stands behind | Call `@main` or a commit of main. |
| `<file>: <job>: calls go-release.yml at a ref that is neither main nor a 40-hex commit` | a tag or a branch, on a call that may write | Call `go-release.yml` at `@main`. |
| `<file>: <job>: calls tag-push.yml at a ref that is neither main nor a 40-hex commit` | a tag or a branch, on a call that may write | Call `tag-push.yml` at `@main`. |
| `<file>: calls tag-push.yml and runs on pull_request: …` | a call that pushes tags would start on a pull request | Run it on a push, a dispatch, a schedule or a release. |
| `<file>: calls go-release.yml with id-token: write and attestations: write and runs on <events>: …` | a call that can sign a release would start on another event, a pull request's among them | Run it on a push, a schedule or by `workflow_dispatch`. |
| `<file>: <job>: calls sticky-comment.yml at a ref that is neither main nor a 40-hex commit, or by a path not spelled birdtable/ci/.github/workflows/sticky-comment.yml` | a tag or a branch, or the path in other capitals, on a call that may write | Call `birdtable/ci/.github/workflows/sticky-comment.yml@main`. |
| `<file>: <job>: calls npm-release.yml at a ref that is neither main nor a 40-hex commit, or by a path not spelled birdtable/ci/.github/workflows/npm-release.yml` | a tag or a branch, or the path in other capitals, on a call that may publish | Call `birdtable/ci/.github/workflows/npm-release.yml@main`. |
| `birdtable/ci@<ref>: sticky-comment.yml: <job>: writes and has a checkout step: …` · `… has a run: step` · `… runs a local action or a container` · `… calls a workflow` · `… names an action at a ref that is not a 40-hex commit` · `… asks to write <scopes>, more than pull-requests` · `… its top-level permissions ask to write` · `… cannot read it` · `… not one workflow with jobs` | the ref called holds a `sticky-comment.yml` whose writing job could run a pull request's code, or asks more, or the check cannot read it | Call it at `@main`; red there is a fault of birdtable/ci: report it. The verdict job needs `contents: read`. |
| `<file>: <job>: passes secrets:, and only go-release.yml and go-lib.yml take them: modules-app-id and modules-app-key, from secrets.MODULES_APP_ID and secrets.MODULES_APP_KEY or from secrets.BIRDTABLE_APP_ID and secrets.BIRDTABLE_APP_KEY, and public-text.yml takes names from secrets.PUBLIC_TEXT_NAMES` | `secrets: inherit`, another name, another secret under an allowed name, or secrets on another call | Take it out, or pass only those two, from one pair, on the `go-release.yml` or `go-lib.yml` call; `public-text.yml` takes `names: ${{ secrets.PUBLIC_TEXT_NAMES }}` and no other. |
| `<file>: <place>: an expression reads a secret, and a caller reads one only in the secrets: of a call that takes it` | a `with:`, an `if:` or another value names the `secrets` context; `<place>` is its path, as `jobs.verdict.steps[0].with.needs` | Take it out. For the run's own token, write `github.token`. |
| `<file>: <job>: sets <keys>, which … does not take` · `<file>: sets <keys> at the top, which a caller does not take` | a key outside the lists above | Take it out. |
| `<file>: <job>: runs on something other than ubuntu-latest` · `has a step with no with:` | the standard's job is changed | Copy it from the page of the workflow it follows. |
| `<file>: runs on pull_request_target or workflow_run, …` | the file would run a fork's change with the repository's token | Run on `pull_request`. |
| `birdtable/ci@<sha> is not a commit of birdtable/ci's main (compare says …)` | a pin of a commit that exists only in a fork, or that main does not hold | Call `@main`, or a commit of main. The check asks GitHub to compare it with main, so the verdict job needs `contents: read`. |
| `<file>: has no top-level permissions:, …` | the token would have the repository's default | State them, `contents: read` first. |
| `<file>: has no concurrency:, …` · `<file>: its concurrency: is not birdtable/ci's standard block … with @FILE@ read as <name>` | a superseded run would never be cancelled, or a run that must finish could be, or two files share a group | Write the block of "The concurrency block", or run `tools/callers/generate.mjs` again. |
| `<file>: its on: is not birdtable/ci's test caller's …` · `<file>: <job>: its if: is not the test caller's ci-if …` · `… verdict-if …` | the test caller runs where skein's does not, or not where it does | Write the shape of "The test caller", or run `tools/callers/generate.mjs` again. |
| `<file>: <job>: has an if:, so a pull request could pass with this call skipped …` | in a private repository, the call of a test caller that runs on a pull request or in the merge queue has an `if:` | Delete the call's `if:`: [above](#the-test-caller). |
| `<file>: <job>: its if: is not always() alone, …` | in a private repository, the verdict job of such a test caller has another `if:`, or none, so it can be skipped, and a skipped required check passes | Write `if: ${{ always() }}`: [above](#the-test-caller). |
| `<file>: <job>: passes other-label:, which the verdict action does not take: …` | the input does nothing, and the form it belonged to left a harmless label's run with no verdict, which blocks the merge | Delete the line, and `labeled` from `on:`. |
| `<file>: calls a long run and runs on <events>: …` | a nightly or flake hunt would start on a pull request, a label or a push | Run it on `schedule` and `workflow_dispatch` alone. |
| `cannot read the test caller's shape, …` · `the test caller's shape, …, lacks …` · `PRIVATE is …` | `test-caller.yml` is missing beside `own-ci.sh`, or broken | Run the verdict action at `@main`. |
| `<file>: <job>: sets a job-level concurrency:, …` | a run on main, a `drain-*` batch or a tag could be cancelled | Delete the job's `concurrency:`; the file's top-level block is its only one. |
| `cannot read the standard concurrency block, …` · `the standard concurrency block, …, has no group named for its file` | `concurrency.yml` is missing beside `own-ci.sh`, or broken | Run the verdict action at `@main`. |
| `<file>: <job>: asks to write: <scopes>` · `<file>: the top-level permissions ask to write: <scopes>` | a permission beyond the five above; on a call of `go-release.yml`, one of `id-token` and `attestations` without the other or without `contents`, or the path in other capitals | Take it out; for a release, call `go-release.yml` with one of its two sets, for tags, `tag-push.yml`, for a pull request's comment, `sticky-comment.yml`, and for npm packages, `npm-release.yml`. |
| `cannot read the workflows of <repository>: the job needs contents: read` | the token cannot read the files | Give the verdict job `contents: read`. |
| a warning, `<file>: <job>: secrets-range: false turns the secrets scan off` · `<file>: <job>: secrets-config: <path> is the rules file of the secrets scan, …` · `… cannot be read here` | the call sets the secrets scan ([above](#the-secrets-scans-settings)); the run is not red for it | Nothing, when it is meant. A change of it needs a reviewer's verdict. |
| `yq is not on PATH: run the verdict job on ubuntu-latest` | the runner has no `yq` | Run the verdict job on `ubuntu-latest`. |
| `<file>: line <n>: a merge key (<<), or an alias for a key: …` | the file takes keys from somewhere else | Write the keys where they are used. |
| `<file>: not YAML this check can read` · `not one workflow with jobs` · `a job id is not …` · `a workflow's file name holds a character …` · `<file> is not a plain file` | the check cannot judge the file, so it is red | Fix the file. |
| `<file>: <job>: reports the required check …` | a second file's job has a required check's name | Give that job a name of its own: [above](#one-file-reports-each-required-check). |
| `<file>: <job>: reports the required check verdict, and a workflow_dispatch can start it: …` | a run by hand at a pull request's head would report `verdict` beside the pull request's own | Take `workflow_dispatch` away, or give the job a name of its own: [above](#one-file-reports-each-required-check). |
| `<file>: <job>: its name: is an expression, …` | the name a job reports cannot be read, so it could be a required check's | Write the name out, or take the `name:` away. |

## Tests

`tests/own-ci/<case>/` holds one case per rule (`concurrency-missing`, `concurrency-other`,
`concurrency-other-file`, `concurrency-one-line` and `concurrency-on-call` for the concurrency block, `merge-key-*` for a merge key,
`shape-*` for the test caller, `by-hand-*` for the file run by hand, `secret-*` for a secret read in an expression, `release-secrets-*` for the
module secrets, `settings-*` for the secrets scan's settings, `checks-*` for the required checks, `long-run-on-pr` for a long run, and `*-at-main` with a red neighbour at a
branch or a tag for the ref), each a folder of workflow files, most with a planted
break of `own-ci.sh`. `bash tests/run.sh own-ci` runs them, and with a case's name that one; it needs `yq`.
The case `this-repository` reads this repository's own workflows: no dispatch starts a job `verdict` here, and
standard-test.yml with the trigger is red. standard-test.yml's
`script-tests` job also reads this repository's own workflows from GitHub with it.
