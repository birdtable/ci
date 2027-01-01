# tag-push.yml: the tags a release's tasks make, pushed without the tasks holding a write token

`.github/workflows/tag-push.yml` runs a caller's Taskfile tasks, takes the tags those tasks made,
and pushes them. The tasks run with a token that reads and nothing more, so a task, or anything a
task runs, cannot write to the repository. The tags travel to the job that writes as a `git bundle`
whose sha256 was named by the job that made them, and the job that writes checks it again.

A caller `uses:` it from one job, at `@main`. It runs as a called
workflow only: a `pull_request` or `pull_request_target` run is refused by every job.

## A caller

```yaml caller=tests/docs/callers/tag-push.yml
# .github/workflows/release-tags.yml: the tags a release's tasks make, pushed by birdtable/ci.
# What each job does and every setting: birdtable/ci docs/tag-push.md
name: release-tags
on:
  workflow_dispatch:
    inputs:
      plugin:
        description: a re-run's one plugin; empty releases every unreleased folder
        default: ''
        type: string
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. A run that pushes is never cancelled by it. What it reads:
# birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('release-tags-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('release-tags-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('release-tags-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('release-tags-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('release-tags-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('release-tags-ci-full-{0}', github.ref)
    || format('release-tags-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  # The one calling job, and the grant of contents: write and pull-requests: write: tag-push.yml's push
  # job takes the first, its records-pr job both, each on its own job alone; make, which runs the
  # tasks, holds contents: read.
  tags:
    permissions:
      contents: write
      pull-requests: write
    uses: birdtable/ci/.github/workflows/tag-push.yml@main
    with:
      tasks: |
        release-tags
      records: |
        records/release.json
      pr-title: Record the release's sources
      # A re-run names one plugin: task release-tags PLUGIN=<name>. Empty is every unreleased folder.
      task-vars: PLUGIN=${{ inputs.plugin }}
      # After the tags are pushed, with contents: read and no token; a red task cannot undo the push.
      verify-tasks: |
        verify-tags
```

The caller needs a `Taskfile.yml` with the tasks it names, and a `tools.lock` with a `task` line of
the release-binary form ([below](#toolslock-the-line-forms)), which the pinned, checksum-checked runner of
[content](content.md) reads. A caller with no records leaves `records` out, and needs only
`contents: write` on its calling job; the pull request job is then skipped.

## The caller's concurrency block

A called workflow sets no `concurrency:` (a group set there could cancel its caller), so the caller
carries it: the standard block of [own-ci](own-ci.md#the-concurrency-block), as above, with the
file's own name in each group. **A caller must use it as it is.** Its `cancel-in-progress` is true
only for a pull request, never for a push, a dispatch, a schedule or a release, so a run that is
pushing tags is never cancelled halfway: a push of several tags is atomic, but a cancelled `push` job
leaves the tags pushed and the records pull request unopened. own-ci is red on a caller whose
`concurrency:` is any other value.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `tasks` | string | required | The Taskfile tasks to run, in order, one name a line. A name is letters, digits, and `:` `.` `_` `-`, and does not start with a dash. |
| `input-artifact` | string | empty | The name of an artifact of the same run, whose one file the tasks get ([input-artifact](#input-artifact)). |
| `input-sha256` | string | empty | The sha256 of that file. Set both or neither. |
| `records` | string | empty | The files the tasks wrote that the caller keeps, relative paths, one a line. Each is a path inside the repository: no `..`, no leading `/`, no `.git`, no link in the path. Empty opens no pull request. |
| `records-tag` | string | empty | A shell pattern, such as `v[0-9]*`, for a run that makes several tags: the one made tag it matches names the records branch and commit, where the text below says `<first tag>`. `*` matches a `/` too, so `v*` also takes a tag such as `vendor/x/v1`. At most 100 characters of `A-Z a-z 0-9 . _ + / - * ? [ ]`. No match, or more than one, is red. Empty takes the first tag by name. |
| `source` | string | the run's `github.sha` | The full commit sha the tasks run at and every tag must descend from. It must be on the remote: a branch or tag there holds it. |
| `pr-title` | string | empty | The records pull request's title. Required when `records` is not empty; one line, 200 characters at most. |
| `task-vars` | string | empty | Variables for every task of `tasks` and `verify-tasks`, one `NAME=value` a line, at most 16, passed to each task as `task <name> NAME=value`. `NAME` is a capital letter, then capitals, digits and `_`, and none twice. A value is `A-Z a-z 0-9 . _ / @ + , ~ -` and does not start with a dash, or is empty: no space, quote, `$`, backtick, `;` or line break. Read before the caller's code is fetched. See "Re-running one plugin". |
| `verify-tasks` | string | empty | Taskfile tasks to run after the tags are pushed, in the `verify` job, one name a line, named like `tasks`. Empty runs no `verify` job. |
| `secrets-config` | a slash path below the repository's top | `.gitleaks.toml` | The rules file `make`'s leak scan reads on the default branch alone, as go-lib.yml's ([go-lib.md](go-lib.md#inputs)). A tag or a record that changes it is red, alone or not: no reviewer reads one here. |

## input-artifact

`input-artifact` and `input-sha256` give the tasks of `make` one file of an artifact of the same run,
under the rules of content.yml's fields of the same names ([content.md](content.md#input-artifact)):

- the name is 1 to 200 of `[A-Za-z0-9._-]`, the first a letter, a digit or `_`; the sha256 is 64
  lowercase hex digits; one input alone, or another value, is refused before anything of the caller's is
  fetched;
- the artifact holds exactly one plain file, no folder and no link, of at most 100 MiB (104857600 bytes),
  with that sha256;
- it comes from an earlier job of the caller's: the calling job `needs` the one that hands it out.

The file is downloaded and checked right before "the caller's tasks", and each of them gets its path in
`CI_INPUT_FILE`, in a new folder below `RUNNER_TEMP`. `verify` does not get it. With both empty nothing
is downloaded. **In a public repository an artifact is public.**

## Re-running one plugin

The default is a release of every unreleased folder: the caller's `tasks` make a tag for each, with no
variable set. A re-run, after a run made some of the tags and not others, names one plugin: the caller
takes a dispatch input and passes it as `task-vars: PLUGIN=${{ inputs.plugin }}`, which each task gets
as `task <name> PLUGIN=<value>`, and its Taskfile releases that plugin alone when `PLUGIN` is set and
every unreleased folder when it is empty. The variable reaches the scripts through `env:` and is
checked before anything of the caller's is fetched; the refusal of a tag the remote has still holds, so a
re-run cannot move a tag.

Such a re-run makes that plugin's tag alone, which a `records-tag` for the release does not match, so
the run is red. A caller with both passes the pattern on the full run alone:
`records-tag: ${{ inputs.plugin == '' && 'v[0-9]*' || '' }}`.

## Outputs

| Output | Value |
|---|---|
| `source` | The commit the tasks ran at, and the tags descend from. |
| `tags` | The tags pushed, a JSON list, once `push` read each back from the remote. |
| `pr-url` | The records pull request's page; empty when `records` is empty, and when GitHub lets no workflow open one (`records-pr`, below). |

## Jobs

```
  caller's job ──► tag-push.yml
     make     (contents: read)  full clone at source ─► tasks, in order ─► the tags they made
                                ─► bundle of those tags alone ─► artifact + sha256 as an output
                                ─► the records files ─► artifact + sha256 as an output
                                ─► leak scan of the new commits, the annotated tags' own text and
                                the records (red: no upload)
        ▼ green
     push     (contents: write) both the bundle's digest checked ─► unbundled ─► each tag at source
                                or past it ─► git ls-remote: none exists ─► git push --atomic
                                refs/tags/<tag> alone, no force ─► read back from the remote
        ▼ green, and records is not empty
     records-pr (contents: write, pull-requests: write)
                                the records' digest checked ─► branch release-records/<first tag>
                                ─► one commit ─► that branch pushed ─► a pull request to the
                                default branch with pr-title
        ▼ green, and verify-tasks is not empty (beside records-pr)
     verify   (contents: read)  full clone at source with the tags pushed ─► each tag is there
                                ─► verify-tasks, in order, with task-vars
```

1. `make` checks out the caller at `source` with `fetch-depth: 0` and no stored credential, runs the
   tasks, and lists the tags that point into `source`'s history and were not on the remote when the
   tasks started. It writes them to a bundle holding those tags and their objects and nothing else, and
   the records files to a second artifact. Both artifacts' sha256 digests are job outputs. It never
   holds a write token, and no task of `tasks` is run by any other job.
   Before either artifact is uploaded, `go-lib/tag-push-leaks.sh` scans what the run would publish
   with `content/secrets.sh`, the leak scan of go-lib.yml and content.yml, as a pull request into the
   default branch would be scanned, by the default branch's rules file (`secrets-config`): each tag's
   commits the default branch does not hold (a task may commit past `source`, and `source` need only be
   on some branch of the remote), and the records as one commit on the default branch, as `records-pr`
   would make it. That commit is made with `git commit-tree` and pushed nowhere. An annotated tag's own
   text is scanned too, by the same rules: its message, its tagger and its other headers, and those of a tag
   it names. That holds for a tag on a commit the default branch has, too, whose commits are not scanned
   again: the caller's own leak scan read them there. A lightweight tag has no text of its own, so one on
   such a commit is not scanned, nor are records that change nothing on the default branch. A red scan uploads nothing, so `push` and `records-pr` never run.
2. `push` is the one job that pushes tags. It downloads the bundle, holds it to make's digest, unbundles
   it, and checks each tag's commit is `source` or a descendant of it. It asks the remote with `git
   ls-remote` and refuses any tag that exists there. It pushes `refs/tags/<tag>` for each tag, together
   (`--atomic`), with no force and no branch, and reads each back.
3. `records-pr` writes the records onto a new branch `release-records/<first tag>` off the default
   branch's head, one commit, pushes that branch alone, and opens a pull request to the default branch
   with `pr-title`. It never pushes the default branch. It runs only when `make` and `push` are green
   and `records` is not empty.
   Where a repository's or its organisation's settings let no workflow open a pull request, GitHub refuses
   that last step. The job is then green with a warning, `pr-url` is empty, and the job's summary names
   the branch and the link that opens the pull request by hand,
   `https://github.com/<repo>/pull/new/release-records/<first tag>`. Open it, with your `pr-title`.
   Any other failure of `gh pr create` is red.
4. `verify` runs only when `make` and `push` are green and `verify-tasks` is not empty. It holds
   `contents: read` from the top of the file and sets no permission and no token of its own. It checks
   the caller out at `source` in full, which takes the tags `push` made, checks each one is in the clone
   (`tag-push-verify.sh`), installs the task runner from `tools.lock` as `make` does, and runs each task
   of `verify-tasks` with the same `task-vars`. A red task turns the run red; the tags are already on the
   remote and nothing here can undo that. Nothing waits for it: `records-pr` runs beside it.

No third-party action holds a token: `git` and `gh` in the scripts of `go-lib/` do the writing, and a
token reaches a step only through `env:`, never in a script's text. Each job's first step prints the
commit of birdtable/ci it runs, and the checkouts keep no credential (`persist-credentials: false`).

## Refusals

| The run | Red at | Says |
|---|---|---|
| a `pull_request` or `pull_request_target` event | each job's first script | the event is `pull_request`: tag-push runs on a push, a dispatch, a schedule or a release, never on a pull request |
| no task, or a task name that is not plain | `make` | `tasks names no task`, `... is not a task name` |
| a records path that is not inside the repository, or twice | `make` | `the records path '...' is not a path inside the repository` |
| `source` that is not a full sha, or not on the remote | `make` | `source is '...', not a full commit sha`, `source ... is not on the remote` |
| a `task-vars` line that is not `NAME=value`, a name or value that is not plain, a name twice, or more than 16 | `make` | `the task-vars name '...' is not a name`, `the task-vars value of <NAME> is not plain`, `the task-vars name <NAME> is named twice`, `task-vars names more than 16 variables` |
| a `verify-tasks` name that is not plain | `make` | `the task '...' of verify-tasks is not a task name` |
| one of `input-artifact` and `input-sha256` alone, a name that is not plain, or a digest that is not a sha256 | `make` | `input-artifact and input-sha256 ... one is set alone`, `input-artifact is not a plain artifact name`, `input-sha256 is not a sha256` |
| no artifact of that name, or one that is not one plain file of at most 100 MiB with that sha256 | `make` | the download step's own error, or `artifact: make: the fetched artifact ...` |
| a task that fails | `make` | `task <name> failed` |
| a task of `verify-tasks` that fails, or a pushed tag the clone lacks | `verify` | `task <name> failed`, `the tag <t> pushed is not in the clone` |
| no tag made | `make` | `no tag made` |
| a `records-tag` with a character outside its set, or over 100 characters | `make` | `records-tag is not one line of at most 100 characters of ...` |
| a `records-tag` that matches none of the made tags, or more than one | `make` | `records-tag '...' matches <n> of the tags made` |
| a tag a task moved, that the remote has | `make` | `the tag <t> is already on the remote` |
| a tag outside `source`'s history | `make`, `push` | `the tag <t> points to <sha>, which is not source <sha> or a descendant of it` |
| a records path that goes through a link, or is not a file the tasks wrote | `make` | `the records path '...' goes through a link`, `... is not a file the tasks wrote` |
| a bundle or records folder whose digest is not make's | `push`, `records-pr` | `the bundle's digest is <a>, not <b>`, `the records' digest is ...` |
| a tag the remote has, found by `git ls-remote` | `push` | `the tag <t> already exists on the remote` |
| a records branch that exists | `records-pr` | `the branch release-records/<t> already exists on the remote` |
| a repository where no workflow may open a pull request | nowhere: `records-pr` is green, with a warning | `no workflow may open a pull request in <repo>`, and the link that opens it by hand |
| any other failure of `gh pr create` | `records-pr` | `gh pr create failed: the branch release-records/<t> is pushed` |

## The workflow's own rules

`go-lib/rules.sh` holds `tag-push.yml` to these, read from its text, so a change that breaks one is
red in this repository before any caller runs it:

- no `concurrency:`;
- `permissions` is `contents: read`, once, at the top; job `push` alone sets its own, `contents: write`
  and nothing more; job `records-pr` alone sets `contents: write` and `pull-requests: write`;
- exactly four jobs: `make`; `push`, which needs `[make]`; `records-pr`, which needs `[make, push]` and
  whose `if:` is word for word the one in the file; and `verify`, which needs `[make, push]`, whose
  `if:` is word for word the one in the file, and which sets no `permissions:` of its own;
- `github.token` is read only as `GH_TOKEN: ${{ github.token }}` in a step of `push` or `records-pr`
  that runs a script, never in a step that uses an action; no secret is read;
- no `run:` script reads `${{ }}`: each input reaches it through `env:`;
- each job runs `tag-push-event.sh` with `EVENT_NAME: ${{ github.event_name }}`; the tasks run in
  `make` and `verify` alone, the push in `push` alone, the records pull request in `records-pr` alone, the
  check of the pushed tags in `verify` alone;
- each job's first step refuses a commit of birdtable/ci it cannot name, each checkout keeps no
  credential, and ci's own checkout is moved out of the caller's tree.

## tools.lock: the line forms

Both jobs that run tasks (`make`, `verify`) install the task runner with `content/task.sh`, which reads the
`task` lines of the caller's `tools.lock` and has no Go:

| Line | Accepted |
|---|---|
| `task linux amd64 <sha256> <https url>` | Yes. The download is checked against its sha256 before it is opened. Lines of other tools, of any form, and lines for other systems are ignored. |
| `task build github.com/go-task/task/v3/cmd/task@<version>` | Not on its own: `setup-go-lib` reads this form, but it needs Go, which these jobs do not set up, so a file whose only `task` line builds is red at `make` with `tools.lock builds task from source, which needs Go: pin a release binary`. Beside a `task linux amd64` line it is ignored, so a repository may keep it for the places that have Go. |
| a file with no `task` line, none for `linux amd64`, no file, a sha256 the download does not have, a url that is not `https` | No, each named in the log. |

A caller whose `tools.lock` builds task from source (as a repository that pins it that way for its own Go
checks does) adds the release-binary line beside it: `task.sh` never builds task. `bash tests/run.sh
tagpush toolslock` plants each form.

## Tests

`bash tests/run.sh tagpush` runs each script against a bare remote and clones it builds, each case
green on the real scripts and red under a planted break: a tag that already exists, no tag made, a tag
outside `source`'s history, a digest that does not match, a records path that leaves the repository,
a `task-vars` line that is not plain, a pushed tag the verify job's clone lacks, a `tools.lock` that builds task
from source, and a `pull_request` event. The rules above have their own case that mutates the workflow and expects
red. The standard test runs the suite in its `go-preset-scripts` job.
