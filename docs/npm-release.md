# npm-release.yml: a release's npm packages, published with no stored secret

`.github/workflows/npm-release.yml` packs a caller's npm packages from a release's tag and publishes them
by npm's trusted publishing: npm takes the run's own identity in place of a token, so no secret is stored
or passed. The caller brings both commands. This file brings what stands around them: a tag that is a
public release, a pack with no right to write, and archives held to their digest before they are published.

A caller `uses:` it from one job of the workflow its tag starts, after the job that makes the release
public. It runs as a called workflow only.

## A caller

```yaml caller=tests/docs/callers/npm-release.yml
# .github/workflows/release.yml: a Go program's release, and then its npm packages, by birdtable/ci.
# What each job does and every setting: birdtable/ci docs/go-release.md and docs/npm-release.md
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
  release:
    permissions:
      contents: write
      id-token: write
      attestations: write
      actions: read
    uses: birdtable/ci/.github/workflows/go-release.yml@main
    with:
      tag: ${{ github.ref_name }}
      workflow-paths: '[".github/workflows/test.yml"]'
      build-command: goreleaser release --clean --skip=publish
  # The packages, once the release is public. npm's trust entry names this file, release.yml, and the
  # environment npm, which takes v* tags alone. This job's id-token: write is for npm; the release job's
  # is for go-release.yml's sign job, which has no environment.
  npm:
    needs: release
    permissions:
      contents: read
      id-token: write
    uses: birdtable/ci/.github/workflows/npm-release.yml@main
    with:
      tag: ${{ github.ref_name }}
      pack-command: bash npm/pack.sh "$RUNNER_TEMP/npm-archives"
      publish-command: bash npm/publish.sh "$RUNNER_TEMP/npm-archives"
```

The calling job grants `id-token: write`, since GitHub refuses a call whose job asks for more than its
caller grants. On a call of this file [own-ci](own-ci.md) takes that grant at `@main` or a 40-hex
commit, with no other write and no `secrets:`. The one other call it takes `id-token: write` on is
`go-release.yml`'s, together with `contents: write` and `attestations: write`.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `tag` | string | empty | The release's tag, `vX.Y.Z`, which the run is on. Empty is taken on a dry run alone. A `vX.Y.Z-rc.N` or a `-ci-test` tag ends green with nothing packed. |
| `pack-command` | string | required | Run by bash from the root of the tag's checkout. It makes the folder `$RUNNER_TEMP/<archives>` and writes each package there as a `.tgz`. |
| `publish-command` | string | required | Run by bash from the root of the tag's checkout, beside the right to publish. It publishes what `$RUNNER_TEMP/<archives>` holds. |
| `archives` | string | `npm-archives` | The folder's name, of `A-Z a-z 0-9 . _ -`. Not `.` or `..`, and not `birdtable-ci`, `artifacts`, `api-calls` or `api-calls-out`, which this workflow's own files take. |
| `environment` | string | `npm` | The environment `publish` runs in, which npm's trust entry names. Not empty. It must take `v*` tags alone ([the steps](#before-the-trust-entry-is-made)). |
| `go-version-file` | string | `go.mod` | The file that names the Go set up for `pack-command`. Empty sets up none. |
| `dry-run` | boolean | `false` | Packs the run's own commit and publishes nothing. It needs no tag. |

## Jobs

| Job | Holds | What it does |
|---|---|---|
| `guard` | `contents: read` | Reads the inputs before it asks GitHub anything. Then the run must be on the tag, the tag annotated and at the run's own commit, and the tag's release public: not a draft, not a prerelease. |
| `pack` | `contents: read` | Checks out that commit, sets up Go when asked, runs `pack-command`, and hands on the folder it made. It restores and saves no cache. |
| `publish` | `contents: read`, `id-token: write` | In the caller's environment, on `ubuntu-latest`: checks out the same commit, holds the archives to the digest `pack` gave ([how](go-release.md#artifacts-and-their-digests)), unpacks them, and runs `publish-command`. It sets up nothing, restores no cache and installs nothing. |

Both commands run with `bash -euo pipefail`, so the first line that fails ends them. Neither is given a
GitHub token, and no checkout keeps one. `publish` may ask GitHub for the run's identity: that is what
`id-token: write` is.

**A dry run** (`dry-run: true`) takes the run's own commit and asks GitHub nothing. `pack` runs, and
`publish` is skipped.

## Before the trust entry is made

In this order, in the caller's repository and then on npm:

1. **Protect the `v*` tags:** a tag ruleset says who may make, move or delete one.
2. **Make the environment** (`npm`, or the one `environment` names) **and limit it to those tags.** Under its
   deployment branches and tags, choose selected ones, with the one rule `v*`, of type tag, and no branch.
3. **Make the trust entry on npm,** naming the repository, the calling workflow's file and that environment.

Step 2 is what keeps a branch from publishing. npm checks the repository, the calling file's name and the
environment, not the ref. Without the limit, whoever can push a branch could change the calling file there, ask
for `id-token: write` in that environment, and publish with no tag and no `guard`. The limit is as strong as the
rule on who may make a `v*` tag, which is why step 1 comes first. An entry that names no environment is not
held by the limit.

## What to know before the first tag

- **What publishes is what birdtable/ci's main holds that day.** npm checks the **calling** workflow's file
  name and the environment, not this file's commit. A caller may name a 40-hex commit in place of `main`.
- **`publish-command` is the caller's code beside the right to publish.** It should install no package, and
  fetch each tool it needs by digest.
- **npm and Node are the caller's to bring:** npm 11.5.1 or later and Node 22.14.0 or later (read on npm's
  page).
- **The environment is the caller's to make,** and it must take `v*` tags alone
  ([the steps](#before-the-trust-entry-is-made)). With that limit it needs no reviewer: the tag is the decision.
- **A rerun after a half-done publish is the caller's script's to handle.** npm takes a version once, so the
  script asks which versions are there and publishes the rest.
- **No run of birdtable/ci's shows the publishing itself.** Only a caller's first real tag does. The canary
  is a dry run ([canary](canary.md#canary-release-npm-release)).

These come from npm's page, [Trusted publishing](https://docs.npmjs.com/trusted-publishers). They were read
there, and not tried here:

- A trust entry names the repository, the workflow's file name and, when set, the environment. With a
  called workflow, the file is the caller's.
- `id-token: write` must be granted in both the calling and the called workflow.
- A new trust entry ends if nothing is published by it within 2 days, so make it just before the tag.
- npm takes GitHub's own runners alone, not a self-hosted one.
- Provenance is made by itself for a public repository's public package.

## Failure messages

Each is an `::error` line that starts `npm-release: <job>: refused:`, but for those of the hand-over, which
start `go-release: artifacts:`.

| Message | Job | What to do |
|---|---|---|
| `pack-command is empty` · `publish-command is empty` | `guard` | Name the command. |
| `environment is empty: publish would run in no environment` | `guard` | Name the environment npm's trust entry names, or leave the input out for `npm`. |
| `archives is '<name>', not one folder name of [A-Za-z0-9._-]` · `…, not a folder of its own` · `…, a folder birdtable/ci's own files take` | `guard` | Give one plain folder name, or leave the input out. |
| `dry-run is '<value>', neither true nor false` | `guard` | A fault in this workflow: open an issue here. |
| `no tag is named, and dry-run is not true` | `guard` | Pass `tag: ${{ github.ref_name }}`, or set `dry-run`. |
| `<tag> is not vX.Y.Z or vX.Y.Z-rc.N …` | `guard` | Name a release's tag. |
| `the run names no commit: …` | `guard` | A fault in this workflow: open an issue here. |
| `the run is on <ref>, not on the tag <tag>: run it on the tag` | `guard` | Start the run on the tag itself: `pack-command` reads the run's ref too. |
| `GitHub has no tag <tag> …` · `GitHub names no commit for <tag> …` | `guard` | Push the tag. |
| `<tag> is a lightweight tag: …` | `guard` | Make an annotated tag: `git tag -a`. |
| `<tag> is at <sha>, and the run is at <sha>: …` | `guard` | The tag was moved after the run began: find out why before anything else. |
| `GitHub shows no release of <tag> …: there is none, or it is a draft, …` | `guard` | Publish the release first. A token that only reads does not find a draft by its tag. |
| `GitHub did not answer for the release of <tag>: …` · `GitHub's answer is not the release of <tag>` | `guard` | Run the job again. |
| `the release of <tag> is a draft: publish it first` | `guard` | Publish the release first. |
| `the release of <tag> is marked a prerelease: …` | `guard` | Packages of a prerelease are not published. Take the mark off if it is wrong. |
| `$RUNNER_TEMP/<archives> is there before pack-command: …` | `pack` | Name another `archives`. |
| `pack-command exited <n>` | `pack` | Read the command's lines above it. |
| `pack-command made no folder $RUNNER_TEMP/<archives>` | `pack` | Write the archives there. A link in its place is no folder. |
| `$RUNNER_TEMP/<archives> holds what is neither a file nor a folder: <name>` | `pack` | Put files there, not links. |
| `$RUNNER_TEMP/<archives> holds no .tgz file` | `pack` | Pack at least one package. |
| `npm-release-<archives>: its job gave no digest …` · `… the zip downloaded has the digest <a>, not <b> …` | `publish` | Run the whole workflow again, not one job. If it stays, the archives changed on the way: publish nothing by hand. |
| `publish-command exited <n>: what it published before that stays published` | `publish` | See which versions npm has before a rerun. |

## The workflow's own rules

`tests/npm-release/rules.sh` holds the file's text: `id-token: write` stands in `publish` alone, `guard` and
`pack` hold no more than `contents: read`, `publish` runs on `ubuntu-latest` in the environment named, with
no setup action, cache or install, `pack` has no cache, no step after `guard`'s is given a token, no `env:` of
a job or of the file holds one, no script reads `${{ }}`, and no secret is read.

## Tests

`bash tests/run.sh npm-release`: each refusal of the table has a case, green as the scripts are and red with
its check taken out. The tag's form and the read of the tag are `go-lib/release-tag-lib.sh`, which
go-release.yml's `guard` uses too.
