# go-tools.yml: write the shared tools after a push that changed a pin

`.github/workflows/go-tools.yml` writes a Go repository's shared tools (`tools-bin`, such as `.tools/bin`) to
its cache on Linux, minutes after a push to main that changed a pin. Without it, the entry for the new pin is
written by the next [nightly](go-nightly.md), and until then every job of every pull request installs and
builds the tools itself. It does what the nightly's `cache-write` does for that entry and nothing more: it runs the
caller's `prepare`, no test and no build of a package, and it never writes the Go cache.

```
  push to main that changes a pin ─► caller's go-tools.yml ─► go-tools.yml (contents: read, one Linux job)
                │ red: any run but a push to main, an empty prepare or tools-bin, before the caller's code is fetched
                ▼
     checkout of the run's own commit (no credential kept)
                ▼
     setup-go-lib: Go, the cache (read), the shared tools ─► exact hit: nothing more runs
                ▼ miss
     Node, when the call names a release ─► prepare ─► setup-go-lib/save: the shared tools' entry alone
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [What it does not cover](#what-it-does-not-cover)
- [When to take it out](#when-to-take-it-out)
- [Refusals](#refusals)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

The caller's file runs on a push to main alone, with `paths` on the files that make the entry's key: `tools.lock`
and each file of `tools-key-files`. It has no `pull_request` and no `workflow_dispatch`: the workflow refuses
both. It holds the standard concurrency block of [own-ci.md](own-ci.md), which never cancels a push. A newer push
still ends an older writer, because the job inside `go-tools.yml` has a concurrency group of its own,
`birdtable-ci-go-tools-<ref>`. That group is the repository's, so a repository calls this workflow once:
two calls in one repository would cancel each other.

```yaml caller=tests/docs/callers/go-tools.yml
# .github/workflows/go-tools.yml: write the shared tools' cache entry after a push that changed a pin.
# What each step does and every setting: birdtable/ci docs/go-tools.md
name: go-tools
on:
  push:
    branches: [main]
    paths:
      - tools.lock
      - tools.yaml
      - tools/go.sum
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
  write:
    uses: birdtable/ci/.github/workflows/go-tools.yml@main
    with:
      # Each line here is the nightly's own, or the entry has a key or a content no job wants.
      prepare: ci/prepare.sh
      tools-bin: .tools/bin
      tools-key-files: |
        tools.yaml
        tools/go.sum
```

## Inputs

**Every input must equal the nightly's.** The entry's key holds the system, the architecture, `tools.lock` and the
files of `tools-key-files`, by name and content:

- another `tools-key-files` or `tools-bin` gives an entry nobody reads;
- another `prepare`, `cgo`, `system-packages` or Node gives an entry under the right key with other content. The
  key does not hold them, so the nightly finds an exact hit and does not write it again until a pin changes.
  A job is slower then, and never wrong as long as `prepare` holds each tool to its pin on every run and builds
  what is missing. Nothing here checks that: on an exact hit setup-go-lib puts the folder on PATH as it is.

| Input | Values | Default | What it does | Example |
|---|---|---|---|---|
| `prepare` | a plain path from the repository's root, `[A-Za-z0-9._/-]` | required | The script that fills `tools-bin`, run with `bash` after setup-go-lib and only on a miss. | `prepare: ci/prepare.sh` |
| `tools-bin` | a folder of the repository | required | The folder that is saved as `prepare` leaves it ([setup-go-lib](setup-go-lib.md), `shared-tools`). | `tools-bin: .tools/bin` |
| `tools-key-files` | plain files of the repository, one per line or separated by spaces, or empty | empty: `tools.lock` alone | The files whose content joins `tools.lock` in the key ([setup-go-lib](setup-go-lib.md), `shared-tools-key-files`). | `tools-key-files: tools.yaml tools/go.sum` |
| `node-version` | a Node release, or empty | empty: none | Sets up Node before `prepare` ([setup-node-npm](setup-node-npm.md)). | `node-version: 24.4.1` |
| `node-version-file` | a file of the repository that names the release, or empty | empty: none | As `node-version`, read from a file. | `node-version-file: .nvmrc` |
| `cgo` | `true` or `false` | `false` | Sets `CGO_ENABLED=1` for `prepare`. | `cgo: true` |
| `system-packages` | Debian package names, or empty | empty: none | Installed before Go is set up ([setup-go-lib](setup-go-lib.md), `system-packages`). | `system-packages: libgtk-3-dev` |
| `fetch-depth` | a number of commits, `0` for the whole history | `1` | The checkout's depth, for a `prepare` that reads the history. | `fetch-depth: 0` |

## Outputs

None. The log and the job summary say what was written: `setup-go-lib/save: main's push writes no Go cache;
main's push writes the shared tools, <key>`. On an exact hit the steps after setup-go-lib are skipped.

## What it does not cover

- **macOS and Windows.** It writes the Linux entry alone. The nightly writes all three systems' entries, as before.
- **A pull request that itself changes a pin.** Its key is new, a pull request never writes the cache, and its jobs
  install and build the tools until it has landed.
- **A pull request's run in the first minutes after the push**, before the writer has ended.
- **A re-run of an old push.** It is let through, as its event, ref and commit are its own: it runs that commit's
  `prepare` and writes only the key of that commit's pins. It ends a newer writer that is still running, as the two
  share a group, and the newer entry then waits for the nightly. When the old commit has today's pins and their
  entry is missing, today's key gets what the old `prepare` made. Re-run the newest push instead.
- **A push with a very large diff.** GitHub matches `paths` against the first 3,000 files of a push's diff. When the
  diff has more and no match is among those, the workflow does not run, and the nightly writes the entry. It always
  runs when the push has more than 1,000 commits or GitHub's diff times out.

## When to take it out

Each new entry takes room in the repository's cache, which GitHub keeps under a limit by removing the entries read
longest ago. If this workflow costs the repository a Go cache, it shows in the nightly: a `race` or `os-leg` job
finds no build cache (setup-go-lib's `cache-hit` is `miss`) though no `go.sum` and no `tools.lock` changed. Then the
caller deletes its file, and the nightly writes the shared tools as before. Nothing else has to change.

## Refusals

`go-lib/go-tools.sh` runs before the caller's code is fetched, and is red on:

| Message | Why | What to do |
|---|---|---|
| `the event is '<event>', not a push` | On main's schedule or dispatch the save would write the Go cache too, from a job that built no package; any other event may not write. | Call it from a file whose only trigger is `push`. |
| `the ref is '<ref>', not refs/heads/main` | A branch or a tag may not write what main's runs read. | Name `branches: [main]`. |
| `prepare is empty`, `tools-bin is empty` | There is nothing to run or to save. | Pass the nightly's. |
| `prepare holds a character outside [A-Za-z0-9._/-]`, `prepare is not a plain path from the repository's root` | It is absolute, begins with `-`, or holds a `.` or `..` part or another character. | Name the script from the repository's root. |

After it, setup-go-lib refuses what [its page](setup-go-lib.md#failure-messages) lists. Whatever this workflow lets through,
`setup-go-lib/save` decides alone what is written: on a push, the shared tools' entry, and only when the ref is
main's, the checkout is the run's own commit and the entry was a miss.

## The workflow's own rules

`go-lib/rules.sh` holds go-tools.yml word for word: from `permissions:` on, the file is the text in
`go-lib/go-tools.shape`, but for comments, blank lines and the commit after an action's `@`. So a change to the
workflow is a change to that file too, in the same diff; with that file missing or empty the rules are red. It holds:

- one job, `write`, on Linux, with `contents: read` alone;
- of the caller's code, `prepare` and nothing else: no test, no build, no second script;
- Node, `prepare` and the save each run only when `shared-tools-hit` is `miss`;
- the one `concurrency:` a called workflow sets here, on the job, in a group no caller has;
- the checkout is at `github.sha`, with `persist-credentials: false`.

Above `permissions:` there are only `name:` and the inputs of `workflow_call`: no secret, no output, no other
trigger. The rules every workflow keeps ([go-lib.md](go-lib.md#the-workflows-own-rules)) hold here too.

## Tests

`tests/go-lib`: `go-tools-inputs` (every refusal above, and a plain call passing) and `go-tools-shape` (copies of the
workflow with a test step, a second job, the stop on an exact hit taken out, another permission, another
group or another commit are red), with `go-tools-shape-missing` and `go-tools-shape-empty` (the rules are red
without their text). `tests/actions`: `shared-tools-gate-push`, `shared-tools-gate-events`,
`shared-tools-gate-refs` and `shared-tools-gate-commit` hold what a push may write. Each case runs green and,
with its planted break, red.

On each pull request here, [the canary](canary.md) calls the workflow on the pull request's own event: its `go-tools`
job is red unless the call was refused for that event, with every later step skipped.
