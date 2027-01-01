# proof-join.yml: what a commit's own green run proved it with, joined into one file for a release

`.github/workflows/proof-join.yml` finds the run that proved a commit, takes the files its jobs left, and runs
one script of the caller's that joins them into one file. A release then builds from the results the pull request
already has, and does not run the proof a second time.

Only the newest run counts, and it has to be green with each named job green in it. Where no run proves the commit,
this workflow is red and says why each run it saw does not count.

A caller `uses:` it from one job, at `@main`. It runs as a called workflow only, on a push, a dispatch, a schedule
or a release: a `pull_request` or `pull_request_target` run is refused by every job. **Call it once in a run:** a
second call would upload under the same names.

## Two callers

A dry release, which pushes nothing. It is started by hand, on the default branch:

```yaml caller=tests/docs/callers/proof-join-dry.yml
# .github/workflows/release-dry.yml: what a release of this commit would be, built from the results its own green
# run left, and nothing pushed. What each job does: birdtable/ci docs/proof-join.md
name: release-dry
on:
  workflow_dispatch:
# birdtable/ci's standard concurrency block: a newer run replaces an older one for some pull requests alone, and a
# run started by hand is never cancelled by it. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('release-dry-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('release-dry-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('release-dry-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('release-dry-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('release-dry-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('release-dry-ci-full-{0}', github.ref)
    || format('release-dry-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  # The one grant of actions: read and pull-requests: read. proof-join.yml's fetch job takes them, and runs
  # nothing of this repository's.
  results:
    permissions:
      actions: read
      contents: read
      pull-requests: read
    uses: birdtable/ci/.github/workflows/proof-join.yml@main
    with:
      workflow: .github/workflows/ci.yml
      by-hand-workflow: .github/workflows/proofs.yml
      join-script: .github/ci/join-results.sh
      # Every job that has to be green, by its full name: a shard left out is red.
      proofs: |
        [{"job": "race (1) / validate", "artifact": "race-1", "file": "results.jsonl"},
         {"job": "race (2) / validate", "artifact": "race-2", "file": "results.jsonl"},
         {"job": "examples / validate", "artifact": "examples", "file": "results.jsonl"},
         {"job": "docs / validate"}]
  build:
    needs: [results]
    uses: birdtable/ci/.github/workflows/content.yml@main
    with:
      validate: 'true'
      links: false
      # The artifact's name is written out, and its sha256 is the output. Where results gave none, the sha256 is
      # empty beside a name, which is red; two empty values could read as no file wanted.
      extra-checks: >-
        [{"run": ".github/ci/build-release.sh", "artifact": "dist/release", "input-artifact": "proof-joined",
          "input-sha256": "${{ needs.results.outputs.sha256 }}"}]
```

The release itself, whose tasks get the same file:

```yaml caller=tests/docs/callers/proof-join.yml
# .github/workflows/release.yml: a release of this commit, built from the results its own green run left, and its
# tags pushed. What each job does: birdtable/ci docs/proof-join.md and docs/tag-push.md
name: release
on:
  workflow_dispatch:
    inputs:
      version:
        description: the version to release, as v1.2.3
        required: true
        type: string
# birdtable/ci's standard concurrency block: a newer run replaces an older one for some pull requests alone, and a
# run started by hand is never cancelled by it. What it reads: birdtable/ci docs/own-ci.md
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
jobs:
  # The one grant of actions: read and pull-requests: read. proof-join.yml's fetch job takes them, and runs
  # nothing of this repository's.
  results:
    permissions:
      actions: read
      contents: read
      pull-requests: read
    uses: birdtable/ci/.github/workflows/proof-join.yml@main
    with:
      workflow: .github/workflows/ci.yml
      by-hand-workflow: .github/workflows/proofs.yml
      join-script: .github/ci/join-results.sh
      # Every job that has to be green, by its full name: a shard left out is red.
      proofs: |
        [{"job": "race (1) / validate", "artifact": "race-1", "file": "results.jsonl"},
         {"job": "race (2) / validate", "artifact": "race-2", "file": "results.jsonl"},
         {"job": "examples / validate", "artifact": "examples", "file": "results.jsonl"},
         {"job": "docs / validate"}]
  tags:
    needs: [results]
    permissions:
      contents: write
      pull-requests: write
    uses: birdtable/ci/.github/workflows/tag-push.yml@main
    with:
      # The name is written out, as in release-dry.yml: a sha256 that is missing is then red.
      input-artifact: proof-joined
      input-sha256: ${{ needs.results.outputs.sha256 }}
      tasks: |
        release
      task-vars: |
        VERSION=${{ inputs.version }}
      records: |
        records/release.json
      pr-title: Record the release
```

- **The calling job grants three rights, and all three only read:** `actions: read`, `contents: read` and
  `pull-requests: read`. A called workflow can hold no more than its caller grants.
- **The job that takes the file `needs` this one, and has no `if:`.** When no run proves the commit it is skipped,
  and nothing is built or tagged. Write `proof-joined` out and pass the `sha256` output beside it: an empty sha256
  beside a name is red, where two empty values would read as no file wanted
  ([content.md](content.md#input-artifact), [tag-push.md](tag-push.md#input-artifact)).
- **The release works out its own commit.** What the join-script wrote is worth no more than that script, so a
  release that is not of the run's own commit passes that commit to its next job from a source of its own, and
  not from the joined file.
- **The concurrency block is the standard one** ([own-ci](own-ci.md#the-concurrency-block)), with the file's own
  name. This workflow sets none.

### The file for a run by hand

`by-hand-workflow` names a file that runs the same jobs on a commit of the default branch, for a commit whose pull
request's run does not count, or whose artifacts have expired. It has the calls of the pull request's workflow
under the same job ids, without `if:` and without the verdict job, and its `on:` is `workflow_dispatch` alone,
with no inputs: a run's record does not show its inputs, so a run with some could have proved less. A change to one
file's calls goes into the other too. If it does not, and a named job is missing for it, the release is red.

### Handing a file out

A job of the proving run uploads its file as an artifact with exactly one file in it, under the name `proofs`
gives. content.yml does it with `validate-artifact` and `validate-artifact-name`, or with an extra check's
`artifact` ([content.md](content.md#artifact)). Those are kept for 7 days, so **a release more than 7 days after
the run needs a run by hand.** In a public repository an artifact is public.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `workflow` | string | required | The workflow file whose `pull_request` runs prove a commit, `.github/workflows/<file>`. |
| `by-hand-workflow` | string | empty | The workflow file whose `workflow_dispatch` runs on the commit itself prove it ([above](#the-file-for-a-run-by-hand)). Empty counts no run by hand. |
| `proofs` | string | required | A JSON list of 1 to 40 entries. `{"job"}` is a job that has to be green, by its full name as the run's page shows it, such as `race (1) / validate`. `{"job", "artifact", "file"}` also takes one file, by the artifact's name and the name of the one file in it. At least one entry takes a file. |
| `source-script` | string | empty | A script of the caller's that names the commit to prove: 40 lowercase hex digits and a line end, written to the file `$PROOF_SOURCE_FILE`. Empty is the run's `github.sha`. |
| `join-script` | string | required | A script of the caller's that joins the files ([below](#the-join-script)). |

A script is a file git tracks in the caller's repository, named from its root in `[A-Za-z0-9._/-]`, with no `.` or
`..` part, and no link.

## Outputs

| Output | Value |
|---|---|
| `artifact` | `proof-joined`, the artifact with the joined file. It is kept for 7 days. |
| `sha256` | The joined file's sha256, 64 lowercase hex digits. |
| `source` | The commit that is proved, a full sha on the default branch. |
| `run-url` | The page of the run that proves it. |

## The join-script

It runs from the root of the caller's checkout at `github.sha`, with the whole history, an empty stdin and no
token, and gets:

| Variable | Value |
|---|---|
| `PROOF_PARTS` | The folder with the files, each at `<artifact>/<file>`, and `proof-run.json`. |
| `PROOF_RUN` | That `proof-run.json`: the commit and its tree, the run, its attempt, page, event and head, the named jobs, each artifact's id and digest, and the commit of each called workflow the run used. |
| `PROOF_SOURCE` | The commit that is proved. |
| `PROOF_OUT` | An empty folder. |

It leaves exactly one plain file of at most 100 MiB in `PROOF_OUT`; give it a plain name, since the jobs after it
see that name. It judges the files: whether the shards add up to the whole is its to say, and it exits non-zero
when they do not. What it prints decides nothing.

## Which run proves a commit

The commit is on the default branch. Two kinds of run count:

1. **A `pull_request` run of `workflow` at the head of the pull request that made the commit.** One merged pull
   request of the repository's own, into the default branch, names the commit as its merge commit. Its head has the
   commit's very tree, and already held the commit's first parent, so the run read its workflow file from that tree
   too. The run was made before the merge.
2. **A `workflow_dispatch` run of `by-hand-workflow` at the commit itself.**

Of those in which a named job ran, **the newest counts**, and the run is green, and so is each named job in it, once.
An older green run never stands in for a newer one that is red, cancelled or still going. A run whose named jobs were
all skipped is passed over. A job that differs from a named one only in the brackets of its matrix is red when
`proofs` does not name it, skipped or not: a shard was added and the list was not.

## Jobs

```
  caller's job ──► proof-join.yml
     source   (contents: read)  the caller at github.sha ─► source-script ─► one sha as an output
        ▼ green
     fetch    (actions: read, contents: read, pull-requests: read)   no checkout of the caller
                                the run that proves the commit ─► its archives, each held to the sha256
                                GitHub recorded ─► one file out of each, with no token ─► the run looked at
                                once more ─► artifact proof-parts + each file's sha256 as an output
        ▼ green
     join     (contents: read)  proof-parts held to those sums ─► the caller at github.sha
                                ─► join-script ─► its one file ─► artifact proof-joined + sha256
```

- **`fetch` runs none of the caller's code.** It is the one job with a right past `contents: read`. It never checks
  the caller out, and the sha `source` names is checked afresh: its form, that the repository has it, and that the
  default branch holds it.
- **The token and an archive are never opened in one step.** The step that downloads holds the token and opens no
  archive. The step that opens them has no token. A token reaches a step only as `GH_TOKEN` in its `env:`, on three
  steps.
- **The sums go beside the files, as a job's output.** `join` holds what it downloaded to them before the caller is
  checked out: each file that was named, and nothing else.
- **The run is read twice.** A run that was started again while `fetch` worked is red.

Each job's first step prints the commit of birdtable/ci it runs, and no checkout keeps a credential.

## Limits

| What | Limit |
|---|---|
| runs of one commit and workflow file | 100: more is red, and the list is never cut |
| runs whose jobs are read | 20 |
| jobs of a run | 300 |
| entries in `proofs` | 40 |
| one artifact's archive | 10 MiB (10485760 bytes) |
| one file out of it | 20 MiB (20971520 bytes) |
| all files together | 100 MiB (104857600 bytes) |
| the joined file | 100 MiB (104857600 bytes) |
| minutes | `source` 10, `fetch` 15, `join` 15 |
| days kept | `proof-parts` 1, `proof-joined` 7 |

The sizes are counted while a file is written, whatever size was claimed for it.

## Refusals

Each line of the log starts with `proof-join: <job>:`.

| The run | Red at | Says |
|---|---|---|
| a `pull_request` or `pull_request_target` event, or none | each job's first script | `the event is pull_request: proof-join runs on ...`, `no event name` |
| a script setting that is no tracked file named from the root | `source`, `join` | `the source-script setting ...`, `the join-script setting ...` |
| `source-script` fails, or its answer is not one full sha | `source` | `... failed`, `... wrote no plain file at $PROOF_SOURCE_FILE`, `...'s answer is not 40 small hex digits and a line end` |
| the commit is not a full sha, not in the repository, or not on the default branch | `fetch` | `the source commit is not a full 40-hex commit sha`, `... has no commit ...`, `the commit ... is not on main` |
| `workflow` or `by-hand-workflow` is no file in `.github/workflows` | `fetch` | `workflow is '...', not a file in .github/workflows` |
| `proofs` is not a list of its two forms, names no artifact, or one twice | `fetch` | `proofs is not JSON`, `proofs holds ...`, `proofs names ...` |
| a list GitHub cut, more than a limit, or an answer that cannot be read | `fetch` | `... ends before every run is read`, `... are not read whole`, `GitHub's answer for ...` |
| a right the caller did not grant, or GitHub is down | `fetch` | `could not ask GitHub for ..., which takes <right>: ...` |
| no run counts | `fetch` | `no run proves ...`, below the reason for each run that was seen |
| a by-hand file that is not `workflow_dispatch` alone without inputs | `fetch`, as no run that counts | `... is started by more than a workflow_dispatch without inputs` |
| the newest run is still going, or is not green | `fetch` | `the newest run is not over`, `the newest run in which a named job ran is failure, not success` |
| a named job is missing, there twice or not green, or a shard is not named | `fetch` | `job ... is not in it`, `is in it 2 times`, `is skipped, not success`, `is a shard that proofs does not name` |
| an artifact is missing, there twice, expired, over the limit, of another run or without a digest | `fetch` | `run ...'s artifact ... is not taken: ...` |
| an archive that is over the limit, or not the one GitHub recorded | `fetch` | `the archive of ... is over the limit`, `the archive of ... has the sha256 ..., and GitHub recorded ...` |
| an archive that is not one plain file of the name in `proofs`: a second entry, the same name twice, another name, a path, a link, a folder | `fetch` | `the archive of ... holds 2 entries`, `holds '...', not the file ...`, `... is not a plain file` |
| an archive that is damaged, or unzip warns about | `fetch` | `... is not a zip file that can be listed`, `... could not be unpacked whole` |
| a file over the limit, or all of them together | `fetch` | `... is over the limit: 20971520 bytes a file, and 104857600 for all files together` |
| the run was started again, or is no longer green | `fetch` | `run ... is no longer the run that was read` |
| a file changed, missing or added between the two jobs | `join` | `... came with the sha256 ...`, `... is not among the files that came`, `... files and folders came` |
| no sums from `fetch` | `join` | `the job fetch named no files with their sums` |
| `join-script` fails | `join` | `... failed` |
| `join-script` leaves no file, two, a link, a folder or more than 100 MiB | `join` | `artifact: join: the fetched artifact holds ...` |

## Out of reach

This workflow does not see:

- someone with write access who moves a pull request's base to another branch and back, or who forces the default
  branch;
- a second pull request with the same head into another branch: its run has the same head commit, and a run's record
  does not say which pull request started it;
- what a job really did behind its green name. The join-script judges the files, and a job with no file rests on the
  review of the workflow;
- which job uploaded an artifact. GitHub's record names the run alone, so any job of the proving run could have
  uploaded under a shard's name. Two of one name are red, and one in a shard's place is not seen;
- whether the commit of birdtable/ci the proving run used was a good one. It is printed in the summary and handed to
  the join-script, and not judged.

## Its cases

`tests/proof-join` runs every script on recorded answers of GitHub's, and archives made for the purpose, with a break
planted for each guard. `tests/proof-join/rules.sh` holds the workflow itself to what this page says of its rights,
its token, its steps and their order.
