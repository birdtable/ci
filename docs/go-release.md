# go-release.yml: the release build of a Go program

`.github/workflows/go-release.yml` builds a Go program's release from a tag: the archives and
packages, built twice to the same bytes, run on each system named, with the version's notes. An
engine the caller declares [built once on a tag](#rows-built-once-on-a-tag) is the one exception, and the
run names it. A program's own `release.yml` calls it with the tag, and on the tag itself the call publishes
the release. The tag is released on proof, not on a new test run of the whole tree:

1. `guard` refuses a tag that is not a release: not `vX.Y.Z` or `vX.Y.Z-rc.N` (a test tag adds
   `-ci-test` or `-ci-test.N`), lightweight, off main ([validate-sha](validate-sha.md)), with no
   `<notes-dir>/<version>.md`, or not the latest version there. A caller whose notes are made, not
   committed, sets `notes-command`, which writes that file alone before the notes are read.
2. `verdict` asks [tree-proof](tree-proof.md) for the green whole-tree run of the tag's tree among
   the caller's own runs. No test runs here. With `nightly-vuln` set, it also holds the caller's
   nightly vulnerability scan to the tag's code and module graph ([nightly-vuln](#nightly-vuln)). With
   `nightly-jobs` set, it asks that the jobs named passed in a nightly run at the tag's commit, or in
   the newest full night on main where the value says so ([nightly-jobs](#nightly-jobs)).
   `modules`, when `private-modules` names any, fetches the private modules with an app token
   that reads those repositories alone, revokes it, and hands the modules on without it.
3. `engine` builds what the caller names on each system's own runner, once for each build; on a tag, a
   row [built once](#rows-built-once-on-a-tag) has the one for `build` alone. In a dry run, `start` then [starts on
   Windows](#a-windows-program-must-start) what a Windows row built on Linux.
4. `build` and `rebuild` each build the release on a runner of their own; `build` checks what it
   made. For a row built once, `rebuild` packs the engine `build` packs.
5. `install` runs what `build` made on each runner named; `os` runs the caller's tests on each
   runner named, the systems the whole-tree proof left out.
6. `check` holds the two builds to the same bytes, names each engine that was built once, of which that
   says nothing, and uploads the assets and the notes as one artifact.
7. `publish` creates the release from that artifact as a draft, reads it back, and only then
   makes it public and reads it back again: only when the run is on the tag itself, and `guard`,
   `verdict` and `check` are green. A wrong release is never public. Where the caller sets `attest`, a job
   before it signs the release's files, and `publish` checks each signature first ([a signed
   release](#a-signed-release)).

A `publish` job cut while it uploads can leave its draft behind. Re-run the failed job: it finishes
that draft and no other release. The draft must never have been public, hold the title, notes and
pre-release flag the run staged, and list no asset but the staged ones, each uploaded one with the
staged file's content by GitHub's digest. What it lacks is uploaded; nothing else of it is touched.

`publish` is the one job here that writes to the repository: it sets
`contents: write` and nothing else, its token is GITHUB_TOKEN, and it reads no other secret. `sign` sets
`contents: read`, `id-token: write` and `attestations: write` and nothing else, and runs only where `attest` is set. No
job writes a cache or a tag. The one secret a caller passes is the app of `private-modules`, which `modules` alone
reads ([private modules](#private-modules)). A job may not ask for more than its caller grants, so the caller
grants `contents: write`, `id-token: write` and `attestations: write` (and `actions: read`) on its one calling
job, whether or not it sets `attest`: GitHub asks for the grant of a skipped job too, and a call without it
does not start.

```
  v* tag ──► caller's release.yml ──► go-release.yml (contents: read, actions: read)
     guard:   settings ─► the tag (annotated) ─► validate-sha (on main) ─► notes-command ─► notes ─► guard-command
     verdict: validate-sha ─► tree-proof (the tag's tree) ─► nightly-vuln (when set) ─► nightly-jobs (when set)
                │ red: a refused setting or tag, a commit not on main, no notes, no proof,
                │      no passing nightly scan of the tag's code and module graph,
                │      a named nightly job not passed at the tag's commit
                ▼ green
     modules (private-modules set): app token, contents: read on those repositories
                ─► go mod download ─► token revoked ─► artifact release-modules
                ▼ green, or skipped
     engine <pass> <target>   (each target twice: build, rebuild; a row built once on a tag: build alone)
                │ a dry run: start <target>, on Windows, for a windows_* row built on another system
                ▼
     build ─► install <os>          rebuild          os <os>
                ▼ all green (install and os: or not asked for; a dry run: build and rebuild)
     check: the two checksums files the same ─► artifact release-<tag>: assets/, notes.md
                ▼ all green, attest set, and the run is on a release's tag (else skipped)
     sign (id-token: write, attestations: write): assets/ signed ─► artifact release-attestation
                ▼ green, or skipped with attest not set; and the run is on the tag (else skipped)
     publish (contents: write): sha on main, its notes file, the tag still at sha, no release
                yet, assets held to checksums, and to their signatures where attest is set
                ─► gh release create --draft ─► read back: title, draft, pre-release, notes, assets
                ─► made public by its id ─► read back again, not a draft (a test tag stays a draft)
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [A dry run](#a-dry-run)
- [Rows built once on a tag](#rows-built-once-on-a-tag)
- [cgo rows](#cgo-rows)
- [engine-image](#engine-image)
- [A Windows row built on Linux](#a-windows-row-built-on-linux)
- [An engine check before the tag](#an-engine-check-before-the-tag)
- [Private modules](#private-modules)
- [nightly-vuln](#nightly-vuln)
- [nightly-jobs](#nightly-jobs)
- [Install digests](#install-digests)
- [Artifacts and their digests](#artifacts-and-their-digests)
- [The commands](#the-commands)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [Failure messages](#failure-messages)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

A program's `release.yml`: one job, the call, with `contents: write` for `publish`. It calls
go-release.yml at `@main`, so what may write is what main holds that day: [SPEC.md](../SPEC.md),
section 9, says what protects main. The caller has no job of its own: `publish` is the call's.

```yaml caller=tests/docs/callers/go-release.yml
# .github/workflows/release.yml: a Go program's release, built and published by birdtable/ci.
# What each job does and every setting: birdtable/ci docs/go-release.md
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
  # The one calling job, and the one grant of contents: write: go-release.yml's publish job takes it,
  # on the tag alone, after a green verdict. id-token and attestations are for its sign job, which runs
  # where attest is set alone; GitHub asks for the grant of a skipped job too.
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
      proof-sources: batch,merge_group
      batch-branch: drain-*
      engine-targets: >-
        [{"target": "linux_amd64", "os": "ubuntu-latest"}, {"target": "linux_arm64", "os": "ubuntu-24.04-arm"},
        {"target": "darwin_amd64", "os": "macos-15"}, {"target": "darwin_arm64", "os": "macos-15"}]
      engine-command: task release-engine TARGET="$TARGET"
      node-version: '24'
      prebuild-command: task release-page goreleaser-bin
      build-command: SKEIN_PAGE_BUILT=1 .tools/bin/goreleaser release --clean --skip=publish
      check-command: task release-carries
      install: >-
        [{"os": "ubuntu-latest", "archive": "skein_linux_amd64.tar.gz"},
        {"os": "macos-latest", "archive": "skein_darwin_arm64.tar.gz"}]
      install-command: SKEIN_SMOKE_ARCHIVE="$DIST/$ARCHIVE" go test -count=1 -run '^TestTheReleaseArchiveRunsInAFreshHome$' ./internal/smoke
      os: '["macos-latest"]'
      os-command: go mod tidy -diff && go test -count=1 -timeout 45m ./...
```

`publish` runs only when the run is on the tag itself: a tag push, as above, or a dispatch on the
tag's ref (`gh workflow run release.yml --ref v1.4.0`, with the `tag` input the same). A dispatch
from a branch builds, checks and proves the release, and `publish` is skipped. A test tag
(`v1.4.0-ci-test`) runs the whole release and its release stays a draft, which the caller deletes;
`-rc.N` is published as a pre-release.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `tag` | string | `''` | The tag to release: `vX.Y.Z` or `vX.Y.Z-rc.N`, with `-ci-test` or `-ci-test.N` for a test tag. Empty on a dry run, and refused empty otherwise. |
| `dry-run` | boolean | `false` | Build the release from main's head the way a tag run does, every row of `engine-targets` twice, and publish nothing: [A dry run](#a-dry-run). |
| `workflow-paths` | JSON list | required | The caller's files whose runs can prove a tree ([tree-proof.md](tree-proof.md#inputs)). |
| `proof-sources` | string | `batch,push,nightly,merge_group` | As tree-proof's. |
| `batch-branch` | string | empty | As tree-proof's. |
| `pages` | string | `10` | As tree-proof's. |
| `notes-dir` | folder | `.changes` | Holds `<version>.md`, the version's notes under a `## ` heading. |
| `notes-command` | command | empty | Writes `<notes-dir>/<version>.md` at the tag's commit, before the notes are read, for a repository whose notes are made by a tool of its own. It may write that file alone. |
| `guard-command` | command | empty | More checks of the tag, at its commit, before anything is built. |
| `nightly-vuln` | file name | empty | The caller's go-nightly caller, such as `long-runs.yml`: `verdict` is red unless the newest run on main whose `nightly / deps` job has ended passed it, at the tag's Go files and module files ([nightly-vuln](#nightly-vuln)). Empty reads none. |
| `nightly-jobs` | JSON object | empty | `{"workflow": "<file>", "jobs": ["<full job name>"]}`: `verdict` is red unless each job named passed in the newest completed run of that file at the tag's commit. With `"night": "newest"` in it, the newest full night on main may answer instead, two days old at most and in the tag's history ([nightly-jobs](#nightly-jobs)). Empty reads none. |
| `go-version-file` | file | `go.mod` | setup-go's. |
| `node-version` | string | empty | Sets up Node for `build` and `rebuild`, with no cache; empty sets up none. |
| `engine-targets` | JSON list | `[]` | `{"target": "<os>_<arch>", "os": "<runner>"}` for each part built on its own system, with `"cgo": true` for a [cgo row](#cgo-rows) (`windows_amd64` may be [built on Linux](#a-windows-row-built-on-linux)), and `"rebuild"`, `"always"` (the default) or `"dry-run"`, for a [row built once on a tag](#rows-built-once-on-a-tag); 8 at most ([artifacts and their digests](#artifacts-and-their-digests)); `[]` runs no `engine`. |
| `engine-command` | command | empty | Builds one target into `engine-path`. |
| `engine-path` | folder | `.tools/engine` | What `engine` uploads, and where `build` and `rebuild` put their pass's engines. |
| `engine-image` | image by digest | `buildpack-deps:jammy@sha256:7b73…6a18` | The container every `linux_*` row of `engine-targets` builds in, so both passes link the same toolchain and libc: [engine-image](#engine-image). `''` builds on the runner. A [Windows row built on Linux](#a-windows-row-built-on-linux) has an image of its own. |
| `system-packages` | Debian packages | empty | Installed with apt-get before a `linux_*` row's `engine-command`, in `engine-image` (or on the runner when it is `''`), each with an optional `=version`. No other row reads it. |
| `cgo-goflags` | flags | `-trimpath -ldflags=-buildid=${ENGINE_BUILD_ID}` | A cgo row's `GOFLAGS`; `${ENGINE_BUILD_ID}` is [the row's build id](#a-darwin-engines-build-id) on darwin, and empty on linux and windows. |
| `cgo-cflags` | flags | `-ffile-prefix-map=${WORKSPACE}=.` | A cgo row's `CGO_CFLAGS`; `${WORKSPACE}` is the checkout's path. |
| `cgo-ldflags` | flags | empty | A cgo row's `CGO_LDFLAGS` on every system. |
| `cgo-ldflags-darwin` | flags | empty | Added to `CGO_LDFLAGS` on a darwin row. Never `-Wl,-no_uuid`: [a darwin engine must start](#a-darwin-engine-must-start). |
| `cgo-ldflags-windows` | flags | `-Wl,--no-insert-timestamp` | Added to `CGO_LDFLAGS` on a windows row; to `CGO_LDFLAGS_FOR_TARGET` when it is [built on Linux](#a-windows-row-built-on-linux). |
| `source-date-epoch` | seconds | empty | A cgo row's `SOURCE_DATE_EPOCH`; empty is the commit's time, which on a dry run is main's head, since a dry run has no tag. |
| `prebuild-command` | command | empty | Runs before `build-command`. |
| `build-command` | command | required | Builds the release into `dist`, with `checksums` among the files. |
| `check-command` | command | empty | Checks what `build` made, before it is uploaded. |
| `dist` | folder | `dist` | Where `build-command` writes. |
| `assets` | globs, one a line | `*.tar.gz`, `*.zip`, `*.deb`, `*.rpm` | The files of `dist` that are released; each must be named in `checksums`. |
| `checksums` | file name | `checksums.txt` | The checksums file in `dist`, `<sha256>  <file>` a line; released with the assets. |
| `install` | JSON list | `[]` | `{"os": "<runner>", "archive": "<file>"}` for each system the archive is run on; `[]` runs no `install`. The name is `[A-Za-z0-9_.-]`, and `{version}` in it is the tag without its `v` (`skein_{version}_linux_amd64.tar.gz`), as GoReleaser's `.Version`. |
| `install-command` | command | empty | Runs the archive. |
| `install-digest` | JSON list | `[]` | Two to 8 runners of `install`, each the `os` of one row: each one's `install-command` writes a digest of what it installed to `DIGEST_FILE`, and `check` is red unless they are all the same ([install digests](#install-digests)). `[]` compares nothing. |
| `os` | JSON list | `[]` | Runners `os-command` runs on; `[]` runs no `os`. |
| `os-command` | command | `go test -count=1 -timeout 45m ./...` | The tests for each runner of `os`. |
| `os-timeout-minutes` | number | `60` | The `os` job's timeout. |
| `prepare` | a repository-relative path, or empty | empty: none | The caller's prepare script, run in each `os` job at the tag's commit before `os-command` (with Node first when `node-version` names a release), as go-lib.yml runs it before the tests: a package that embeds a file only `prepare` writes builds there. `build` and `rebuild` keep `prebuild-command`. |
| `private-modules` | JSON list | `[]` | The repositories of the caller's organization whose private modules `go.mod` requires, by name (`["corelib"]`): [private modules](#private-modules). `[]` runs no `modules`, and no job reads a secret. |
| `attest` | boolean | `false` | Signs the files of a release's tag, and publishes none unsigned: [a signed release](#a-signed-release). For a public repository alone. |

## A signed release

With `attest: true`, the job `sign` signs every asset and the checksums file on a release's tag, by
`actions/attest`: one attestation that says these bytes came from a run of go-release.yml, at that commit
of birdtable/ci, for this repository, this tag and this commit. It is stored with the repository's
attestations, and `publish` puts the same file in the release as `attestation.json`. The checksums file does not
name it, since it is made after the sums.

`sign` has no environment, no cache, no secret, and neither a checkout nor a command of the caller's. It takes the
files `check` staged by the digest `check` gave.

`publish` holds neither of `sign`'s two scopes. Before it creates anything it takes the attestation by the digest
`sign` gave, and checks each asset and the checksums file with `gh attestation verify`: the file's bytes, the
repository, the workflow that signed, that workflow's own commit, `refs/tags/<tag>` and the tag's commit. It then
compares the workflow's name in the certificate itself, whole, since some versions of `gh` compare only its
beginning. One file that fails any of these, and nothing is published.

A signature asked for and not made is a release not made: `publish` runs after a green `sign`, or after a
skipped one when `attest` is not set, and its script refuses by itself when `attest` is set and there is no
attestation.

- A dry run, a test tag (`-ci-test`) and a run off the tag sign nothing. What a release could not use is refused
  there already.
- A repository that is not public is refused by `guard`, in a dry run too.
- No released file may be named `attestation.json`, and a release has 1024 files at most, the checksums file
  among them: `check` refuses others.

Anyone can check a file they downloaded: `gh attestation verify <file> --repo <owner>/<repo> --signer-workflow
birdtable/ci/.github/workflows/go-release.yml --source-ref refs/tags/<tag>`.

## A dry run

`dry-run: true` runs the release's builds on main's head without a tag, so a release is proved before one is cut.
The caller runs it on main alone (a schedule or a dispatch of main), with no `tag`; settings refuse a dry run
with a tag, on any other branch, or on a tag's ref.

What differs from a tag run:

- **guard** names the run's own commit and the version `0.0.0-dry.<its first 7 characters>` (`release-guard.sh dry-run`),
  asks GitHub for no tag, and runs no notes, notes-command or guard-command. validate-sha still holds the commit to main.
- Outputs: `sha` is main's head, checked on main and not proved; `mode` is `dry-run`; `publish` is `false`.
- **verdict** is not asked: no whole-tree proof, no `nightly-vuln`, no `nightly-jobs`, so a value `nightly-jobs` cannot use shows only on a tag. A dry run proves how the release builds, not that its tree is released.
- **engine** builds every row twice, whatever the row's `rebuild` says: this is where a [row built once on a
  tag](#rows-built-once-on-a-tag) is held to the same bytes twice.
- **engine**, **build** and **rebuild** run as for a tag otherwise, with `DRY_RUN=1` in the environment of every caller command
  and `VERSION` the snapshot version. `GORELEASER_CURRENT_TAG` is empty, so a command that runs GoReleaser
  passes `--snapshot` when `DRY_RUN` is set, and sets its snapshot version template from `VERSION`: GoReleaser names a snapshot from its own template, and **install**'s archive names (`{version}`) match only when the two agree. **install** and **os** run as asked, with `{version}` the snapshot version.
- **start** runs here alone: a Windows program that was built on Linux is started on Windows ([a Windows program must
  start](#a-windows-program-must-start)). A red one makes the dry run red, and stops no other job.
- **check** compares the two builds' checksums files as for a tag, stages no notes, and uploads `release-dry-run` for 3 days.
- **sign** and **publish** are skipped: guard's `sign` and `publish` are `false`.

## Rows built once on a tag

Every row of `engine-targets` is built twice, on two runners, and `check` compares the two. A `darwin_*` or
`windows_*` row may leave the second build to the dry run:

    engine-targets: >-
      [{"target": "linux_amd64", "os": "ubuntu-22.04", "cgo": true},
       {"target": "darwin_arm64", "os": "macos-15", "cgo": true, "rebuild": "dry-run"}]

**Set it only when a dry run of yours runs every night** ([a dry run](#a-dry-run)). Without one, nothing
builds that row twice, and nothing finds an engine that does not build to the same bytes. go-release.yml
cannot see your schedule, so it does not check this.

| `rebuild` | On a tag | In a dry run |
|---|---|---|
| `"always"`, or not named | twice, compared | twice, compared |
| `"dry-run"` | once | twice, compared |

Any other value is refused, and so is `"dry-run"` on any other row than `darwin_*` and `windows_*`: a Linux
row is built twice in every run.

On a tag, for a row built once:

- **engine** has no `rebuild` leg for it, and its second slot stays empty
  ([artifacts and their digests](#artifacts-and-their-digests)).
- **rebuild** still packs every archive a second time. For this row it takes the engine `build` took, held to
  the same digest, so the two checksums files are still compared whole. For this engine that comparison says
  nothing: both archives hold one file.
- **check** names it, in its log and in the run's summary: `engine darwin_arm64: built once; the nightly dry
  run builds it twice`. It is told which rows were built once by `guard`'s plan. A second build that is
  missing and was not declared is red, and so is one that is there for a row declared built once.

Everything else holds for it as for any row: the digest from its build to the published page, `install`, `os`,
the darwin start check, the vulnerability scan and the proof of the tree.

## cgo rows

A row of `engine-targets` with `"cgo": true` builds with `CGO_ENABLED=1` on its own runner: the
row's `os` must be the target's system, or `engine` is red before `engine-command` runs. One row alone may
cross-compile, in a dry run: [a Windows row built on Linux](#a-windows-row-built-on-linux), which has
rules of its own. Put the Windows row first when it is the one that has never built:

    engine-targets: >-
      [{"target": "windows_amd64", "os": "windows-latest", "cgo": true},
       {"target": "linux_amd64", "os": "ubuntu-22.04", "cgo": true},
       {"target": "linux_arm64", "os": "ubuntu-22.04-arm", "cgo": true},
       {"target": "darwin_arm64", "os": "macos-15", "cgo": true}]

Before `engine-command` the row has:

- **a C compiler.** On a Windows row, MinGW's gcc, which the workflow installs when the image lacks one,
  at the pinned Chocolatey version 14.2.0 (`mingw_version` in `go-lib/release-cgo.sh`), with choco's
  output in the log; `engine-command` runs under `bash -euo pipefail` with gcc on its `PATH`.
- **its own system and architecture.** The runner's OS and `RUNNER_ARCH` (`X64` for `amd64`, `ARM64`
  for `arm64`) must be the target's, or `engine` is red before `engine-command` runs.
- **the reproducible flags**, from the `cgo-*` inputs, in the environment `engine-command` reads:
  `GOFLAGS` (`cgo-goflags`), `CGO_CFLAGS` (`cgo-cflags`), `CGO_LDFLAGS` (`cgo-ldflags`, and on darwin
  `cgo-ldflags-darwin`, on windows `cgo-ldflags-windows`), `SOURCE_DATE_EPOCH`, `ENGINE_BUILD_ID` and
  `CGO_ENABLED=1`. A caller overrides an input by passing its own value; `''` drops a default. A row without `cgo` has none
  of these.
- **an `-ldflags` of `engine-command`'s own replaces `GOFLAGS`' one**, it is not added to it: go keeps the
  last `-ldflags` on its command line, so a command that passes `-ldflags` loses the default's
  `-buildid=`. Such a command puts `-buildid=${ENGINE_BUILD_ID:-}` in its own `-ldflags`, on every
  system: [a darwin engine's build id](#a-darwin-engines-build-id).
- **the glibc floor, printed.** A Linux row prints the glibc version it links against in its log and
  summary (`cgo: linux_amd64 links against glibc 2.35`). A binary needs a glibc as new as the one it was
  linked against, so the caller picks its floor through its runner rows: `ubuntu-22.04` and
  `ubuntu-22.04-arm` give 2.35. The workflow chooses no runner.

`check` compares each target's two passes before the checksums files, and names the target that differs:
`the two builds of v1.4.0 differ in engine windows_amd64`. A row [built once on a
tag](#rows-built-once-on-a-tag) has one pass there, and is compared in a dry run alone.

With `engine-image` set (the default), a `linux_*` row builds in that container, not on its runner: its C
compiler and its glibc floor are the image's, printed in the log from inside it. The default image gives
glibc 2.35, the floor `ubuntu-22.04` gives. A caller that wants its runner row to set the floor sets
`engine-image: ''`.

### A darwin engine's build id

A Mach-O program holds an `LC_UUID`. When go links with an empty `-buildid`, the system's linker makes
it, and that UUID changes with the length of the path of go's temporary folder, whose name ends in a
random number of 9 or 10 digits. Two builds of the same source with the same flags then differ now and
then, in the `LC_UUID` and the code signature over it. With a `-buildid` that is not empty, go makes the
`LC_UUID` from it.

So each cgo row has `ENGINE_BUILD_ID`. On darwin it is a sha256 of the commit's tree, the version, the target
and the row's flags (`cgo-goflags`, `cgo-cflags`, `cgo-ldflags` and `cgo-ldflags-darwin`, as they are given):
two runners get the same one, and another commit's tree, version, target or flag gives another. A candidate and
the release cut from the same commit, each with its version written in, so have an `LC_UUID` each. On linux and
windows it is empty. The default `cgo-goflags` passes it. A caller with its own `cgo-goflags`, or an `engine-command`
with its own `-ldflags`, passes it itself:

```bash
go build -ldflags "-buildid=${ENGINE_BUILD_ID:-} -X main.version=$VERSION" -o "$out/engine" ./cmd/engine
```

**Programs built in one row share an `LC_UUID`** when each is linked with `ENGINE_BUILD_ID` as it is, and
macOS and its crash reports tell programs apart by it. A row that builds more than one gives each its own, by
adding its name:

```bash
go build -ldflags "-buildid=${ENGINE_BUILD_ID:+$ENGINE_BUILD_ID/helper}" -o "$out/helper" ./cmd/helper
```

### A darwin engine must start

macOS refuses to start a program that has no `LC_UUID` load command: dyld prints
`missing LC_UUID load command` and aborts it (signal 6, exit code 134 in a shell). The linker writes one
unless it is given `-Wl,-no_uuid`, so `cgo-ldflags-darwin` is empty by default.

On a `darwin_*` row that runs on a macOS runner, cgo or not, `engine` ends with
`go-lib/release-start.sh`, after its uploads, so a program that writes beside itself changes nothing
uploaded. For each Mach-O executable in `engine-path` it is red when:

- one of its architectures has no `LC_UUID`;
- it does not start. It is run with `--version`, in an empty folder, with no input and with `PATH`, `HOME`
  and `TMPDIR` alone in its environment, which holds no secret and no token. It did not start when a signal
  killed it, when it exited 126, 127 or 129 to 159 (a signal, as a shell reports it), or when it was still
  running after 30 seconds. Any other exit code counts as started: a program need not know `--version`.

The program is not confined. It has the reach `engine-command` has in the same job: it runs as the
runner's user, who can write the runner's files.

A red `engine` publishes nothing: `build` and `rebuild` need every engine row green. A program for
another architecture than its runner's is held to its `LC_UUID` and not started, and the log says so. An
`engine-path` with no Mach-O executable in it, an archive or a library alone, is a warning. A darwin row
that is cross-compiled on a Linux runner is not checked.

### A Windows program must start

A `windows_*` row whose runner is not a Windows one cannot start what it builds. In a [dry run](#a-dry-run) the job
`start` does: on `windows-latest` it takes the engine of `build`'s pass, held to the digest its job gave, and
`go-lib/release-start-windows.sh` runs each program (an `.exe` by its header, whatever its name) in it with `--version`,
in an empty folder and with no input.

- **Its profile** is a new, empty folder in `Temp` below the account's local application data, which the job asks Windows
  for, and the log names it. It is not below `RUNNER_TEMP`: other accounts may change names on that drive, and a program
  may refuse to keep its files below such a name. Just before the start, every name from the top of the drive down to the
  folder is judged by the rule of `birdtable/go-files`' package `trust`: only the runner's account, the system, the
  administrators and TrustedInstaller may own or change them (to add a folder beside the next name is no change), and a
  link, a junction, a missing or unreadable list and an entry that is neither allow nor deny are refused. A red one names
  the folder, the account and the rights, and the program is not started. The folder is removed afterwards, following no
  link; one that could not be removed is a warning.
- **Its environment** is `PATH`, `SystemRoot`, and `USERPROFILE`, `TEMP` and `TMP`, which name that folder. `PATH` is
  `%SystemRoot%\System32` and `%SystemRoot%` and nothing else: a hosted runner's own `PATH` has a MinGW on it, whose DLLs
  would hide that a program lacks them. There is no secret and no token in it.
- **It did not start** when Windows refused to run it, when it was still running after 30 seconds, or when it ended with a
  Windows error code, `0xC0000000` and up. `0xC0000135` is a DLL that is not there. The code is read whole, all 32
  bits. Any other exit code counts as started: a program need not know `--version`. One that ends itself with a negative
  number reads as not started, since Windows has one number for both.
- **A `windows_arm64` program** is not started, since that runner is x64, and the log and the summary say so. An
  `engine-path` with no program in it is a warning.
- **The program is not confined.** It has the reach `engine-command` has: it runs as the runner's user, and could read the
  job's token, which can only read. The job checks out nothing of the caller's, and its
  start is its last act but for the API call count: it uploads nothing that another job reads.

**On a tag nothing starts it.** `check` names the row in the log and the summary:
`check: engine windows_amd64: built on Linux, not started on Windows here; the nightly dry run starts it`. So give a
release such a row only when a dry run of yours runs every night, and read that run before you tag. go-release.yml cannot
see your schedule, so it does not check this. No job waits for `start`, so a red one leaves `check`'s comparison to be
read, and makes the dry run red.

## engine-image

A `linux_*` row of `engine-targets` (cgo or not: a static link takes the libc's `libc.a` too) runs
`engine-command` in a container named by its digest, so the row's two passes build with the same C
toolchain and libc even when GitHub rolls out a new runner image between them. Without it, two passes
that landed on different runner images (`20261207.207` and `20261213.212`) could link libraries that
differ by a few bytes, and `check` was red with no code change.

- **The default** is `buildpack-deps:jammy@sha256:7b731556cb32e12f5fb5b1a312c7c7b98f5adeb869a37800d7a89623164f6a18`:
  Ubuntu 22.04, with gcc, libc6-dev (`libc.a` included), git and glibc 2.35, for amd64 and arm64 under
  one digest. It changes only on purpose, in a birdtable/ci pull request of its own, and a caller
  takes it when it re-pins birdtable/ci.
- **Another image:** `engine-image: <name>[:<tag>]@sha256:<64 hex>`. A tag alone is refused, since a tag
  can move between the two passes. The image needs bash, `setpriv` (util-linux) and, for
  `system-packages`, apt-get; a cgo row needs gcc or cc in it.
- **The default image's limit on arm64:** jammy's `libc.a` is built with 15-bit GOT offsets there, which reach
  4,096 entries, so a larger static program may not link: `R_AARCH64_LD64_GOTPAGE_LO15`, with `too many GOT
  entries for -fpic` ([a red link](https://github.com/birdtable/skein/actions/runs/51157271934)). Ubuntu 24.04
  (noble) had no such limit for the libraries skein links: a later commit of it linked there with 7,070 entries
  ([the link](https://github.com/birdtable/skein/actions/runs/51160527842/job/158004699365), and
  [linked statically](https://github.com/birdtable/skein/actions/runs/51162125750/job/158012521255)). The way
  out is to name a noble image by its digest in `engine-image`; the glibc floor of an engine that is not static
  then moves to noble's, 2.39. [An engine check](#an-engine-check-before-the-tag) shows it before the tag.
- **Opting out:** `engine-image: ''` builds every row on its runner, as before this input (below).
- **What the container sees:** the checkout, the Go that setup-go installed (read only) and the module
  cache, each at its path on the runner, so `-ffile-prefix-map` and `-trimpath` read as they do there;
  a new, empty `HOME` and `GOCACHE`; `GOTOOLCHAIN=local`; and `TARGET`, `VERSION`, `DRY_RUN`, a cgo
  row's flags and any `GOPROXY`, `GOPRIVATE`, `GONOPROXY`, `GONOSUMDB`, `GOSUMDB` and
  `GOINSECURE`. `system-packages` are installed as root first; `engine-command` then runs as the
  runner's user, so what it writes stays the runner's. The network is docker's default.
- **`system-packages`** are installed in the container at each pass, from the image's own distribution
  sources alone (`/etc/apt/sources.list`, and `sources.list.d/ubuntu.sources` or `debian.sources`; any
  other list the image adds is not read, as on a runner: [go-lib's "System packages"](go-lib.md#system-packages)):
  pin a `=version` when a package's bytes reach the engine.
- **The record:** each pass uploads `runner-image-<pass>-<target>`: the runner's `ImageOS` and
  `ImageVersion`, the container, and the image id docker reports with the platform it ran as (`linux/arm64`). When a
  target's two passes differ and so do their records, `check` names both: `… does not build to the
  same bytes; linux_arm64: the runner images differ: build ran on ubuntu24 20261207.207, container …
  (sha256:…), rebuild on ubuntu24 20261213.212, container … (sha256:…)`. The same record on both
  passes leaves the line as it was.

To opt out, a caller's `with:` names the input empty:

```yaml
    with:
      engine-image: ''
```

## A Windows row built on Linux

A `windows_amd64` row with `"cgo": true` and `"os": "ubuntu-latest"` (or `ubuntu-<nn>.<nn>`) is cross-compiled there
with MinGW, in a container, so its two passes have one C and C++ toolchain whatever runner image each lands on:

    engine-targets: '[{"target": "windows_amd64", "os": "ubuntu-latest", "cgo": true}]'

**No run of a tag starts the program on Windows:** the dry run does, and `check` says so on a tag ([a Windows program must
start](#a-windows-program-must-start)). A row on a `windows-*` runner is not started by go-release at all, in a dry run or on
a tag: its `engine-command` can start it.

- **The toolchain** is `go-lib/mingw.txt`: the image by its digest (Debian 13), and Debian's own MinGW packages (gcc and
  g++ 14.2, with posix threads, for the UCRT), each by its path and its sha256. A package is Debian's main archive's, or, by a path under `pool/updates/`, its
  security archive's, with that archive's date in a `security-snapshot` line. Neither `engine-image` nor
  `system-packages` reaches this row: nothing is installed by apt, and the log says so when `system-packages` is set.
- **How a package gets in.** The runner downloads each from `deb.debian.org`, or from `snapshot.debian.org` when the first
  does not give it, each in the package's own archive alone (`debian` or `debian-security`), in three rounds and 3 minutes at most. One whose sha256 is not the file's is red at once, and no
  other version is ever taken. Root then installs them in the container with `dpkg -i`, which asks no server and is
  red on a library the image lacks.
- **Where the sums come from:** Debian's signature, not a download. The archive's `InRelease` is checked with
  Debian's archive key, the package index is held to the sum `InRelease` has for it, and each package's sum is read
  from that index. `go-lib/mingw.txt` has the three steps. Each renewal does the same, and its pull request says so.
- **What `engine-command` is given:** `CC_FOR_TARGET` and `CXX_FOR_TARGET`, MinGW's two compilers, and
  `CGO_LDFLAGS_FOR_TARGET`, which is `cgo-ldflags` and `cgo-ldflags-windows`. It sets `GOOS`, `GOARCH`, `CC`, `CXX` and
  `CGO_LDFLAGS` itself, on the build that is for Windows alone, so that a tool it builds and runs on the way is built
  for the runner: Linux's linker refuses `--no-insert-timestamp`. `CGO_LDFLAGS` holds `cgo-ldflags` alone here. The other
  `cgo-*` flags are as on any [cgo row](#cgo-rows).

      GOOS=windows GOARCH=amd64 CC="$CC_FOR_TARGET" CXX="$CXX_FOR_TARGET" CGO_LDFLAGS="$CGO_LDFLAGS_FOR_TARGET" \
        go build -ldflags='-buildid= -linkmode external -extldflags -static' -o .tools/engine/app.exe ./cmd/app

- **What the container sees** is what [engine-image](#engine-image)'s does, with the packages' folder, read only. No
  token and no secret is among its variables.
- **What is checked afterwards,** on the runner and with its own `objdump`, in each Windows file of `engine-path`. The row
  is red when
  - none of them is a Windows x64 program;
  - one asks for `libstdc++-6.dll`, `libgcc_s_seh-1.dll` or `libwinpthread-1.dll`, MinGW's own, which no Windows has, and that
    DLL does not lie beside it: link with `-static`, or put it there. No other DLL is judged, and one
    that a program loads later (delay-loaded, or by its own code) may not be found here;
  - a program's header lacks `HIGH_ENTROPY_VA`, `DYNAMIC_BASE` or `NX_COMPAT`, which MinGW's linker sets by itself. A DLL's
    header is not asked for them.
- **The record** of each pass, `runner-image-<pass>-windows_amd64`, also names the date of Debian's archive, its security archive's when `mingw.txt` has one, and the sha256
  of `go-lib/mingw.txt`.
- **A look each week for something newer.** `.github/workflows/mingw-look.yml` (Mondays, and by hand) runs
  `go-lib/mingw-look.sh`, which reads `go-lib/mingw.txt` and asks whether Debian 13 (its release with
  `trixie-updates`) or its security archive has a newer version of a package, by `dpkg --compare-versions`, and
  whether the image's tag has another digest. It is red with a line for each: the package, the two versions and
  Debian's advisory where one names it, or the two digests. An answer that cannot be had or read is red too, with its
  reason. It writes nothing, and turns no caller's run and no pull request red.
- **At a red.** For something newer, renew `go-lib/mingw.txt` in a pull request: the image's digest, and the
  packages by the three steps the file has. A version that the security archive alone has is named by its path there, with
  its date, as the file says. Until then the run is red each week. For an answer that could not be had,
  run the workflow again; one that cannot be read twice is a fault of the script.

## An engine check before the tag

A dry run is for main alone, so a pull request that breaks an engine's link is red only after it lands.
`go-lib/engine-check.sh` builds one `linux_*` target, or `windows_amd64` with cgo, on the pull request, as the `engine` job builds it: it
runs the release's own two scripts, `release-cgo.sh` and `release-container.sh`, in `engine-image`. A caller
runs it from a task of its own, named in go-lib.yml's [`extra-checks`](go-lib.md#extra-checks), at
`$RUNNER_TEMP/birdtable-ci/go-lib/engine-check.sh`:

```yaml
# test.yml, in the with: of the go-lib.yml call
      extra-checks: '[{"task": "engine-check", "systems": ["ubuntu-24.04-arm"]}]'
```

```yaml
# Taskfile.yml
  engine-check:
    env:
      TARGET: linux_arm64
      CGO: 'true'
      ENGINE_COMMAND: bash scripts/engine.sh
    cmds:
      - bash "$RUNNER_TEMP/birdtable-ci/go-lib/engine-check.sh"
```

It reads its settings from the environment. Give each the value `release.yml` gives the input:

| Variable | go-release's | When it is not set |
|---|---|---|
| `TARGET` | the row's `target`, `linux_*`, or `windows_amd64` with `CGO` `true` ([built on Linux](#a-windows-row-built-on-linux), on an X64 runner). With `CGO` `true` it is of the runner's own architecture, or it is refused; without, any runner builds it, as in the release | refused |
| `ENGINE_COMMAND` | `engine-command` | refused |
| `CGO` | the row's `cgo`, `true` or `false` | `false` |
| `ENGINE_IMAGE` | `engine-image`; not read for `windows_amd64` | the input's default |
| `SYSTEM_PACKAGES` | `system-packages` | the input's default |
| `GOFLAGS_IN`, `CFLAGS_IN`, `LDFLAGS_IN`, `LDFLAGS_WINDOWS` | `cgo-goflags`, `cgo-cflags`, `cgo-ldflags`, `cgo-ldflags-windows` | the input's default |
| `ENGINE_PATH` | `engine-path`, read for `windows_amd64` alone | the input's default |
| `EPOCH_IN` | `source-date-epoch` | the input's default |
| `VERSION` | the version, a leading `v` dropped | `0.0.0-dry.<the commit's first 7 characters>` |

- **The defaults are read from go-release.yml** at the commit the caller pins go-lib.yml to, with `yq`, which
  GitHub's Ubuntu images have. Pin go-release.yml to the same commit, or the check and the release can differ.
- A variable that is set and empty is empty, as an input is.
- `DRY_RUN` is `1`. A cgo target's flags reach `engine-command` alone, not the task's later commands.
- What `engine-command` writes is in the checkout, owned by the runner's user, for the task's next command to
  look at.
- The job is an extra-check like any other: 10 minutes at most. Its runner needs Docker.

**What it does not prove:** that the target builds to the same bytes twice. It builds once, and the second
pass and the comparison are the release's; [a dry run](#a-dry-run) on main does both. Nor does it build a
darwin target, a windows one with no cgo or of arm64, or one whose release sets `engine-image: ''`: those build on their own
runner, and it refuses them. It does not start a Windows program. It builds with the Go that go-lib.yml's job sets up, from `go.mod`; the release sets up the
Go of its own `go-version-file`, so a release that names another file can build with another Go.

## Private modules

A program whose `go.mod` requires a module of a private repository of its own organization names
those repositories in `private-modules` and passes a GitHub App's id and key by name:

The program's own repository must be private: the copy of the modules is a run artifact, and a
public repository's run serves its artifacts to anyone. `guard` refuses `private-modules` in a
repository that is public or internal, and `modules` refuses it again. Even in a private
repository, anyone with read access to it can download `release-modules` from the run for the
artifact's one day of retention: that is the source of every listed repository, so give read access
to the program only to those who may read those repositories.


```yaml
    with:
      private-modules: '["corelib"]'
    secrets:
      modules-app-id: ${{ secrets.BIRDTABLE_APP_ID }}
      modules-app-key: ${{ secrets.BIRDTABLE_APP_KEY }}
```

| Secret | Required | Notes |
|---|---|---|
| `modules-app-id` | when `private-modules` is set | The id of a GitHub App installed on those repositories with `contents: read`. Passed by name, never `secrets: inherit`. |
| `modules-app-key` | when `private-modules` is set | That app's private key. |

The `modules` job alone reads them, after `verdict` is green and before anything is built:

1. `actions/create-github-app-token` mints a token for the caller's organization with
   `contents: read` on the repositories of `private-modules` alone.
2. `go-lib/release-modules.sh fetch` runs `go mod download` at the tag's commit with `GOPRIVATE`
   set to those repositories and the token in git's `http.https://github.com/<owner>/.extraheader`,
   set through `GIT_CONFIG_*` in that one command's environment: never in git config, `GITHUB_ENV`,
   an output or a command's arguments. Then it revokes the token (`DELETE /installation/token`, the
   header on curl's stdin), red unless GitHub answers 204, whether the download passed or not. An
   exit on a refusal, a cancel or the job's timeout revokes it too, and the token action's post
   step, which runs however the job ends, revokes what is left.
3. It copies each listed repository's folder of the module cache's `cache/download` (zips,
   `go.mod` files, version lists: no git remote, and never `cache/vcs`) and uploads it as
   `release-modules`, red if the copy holds the token or if a listed repository is one `go.mod`
   does not require.

`engine`, `build`, `rebuild`, `install` and `os` then download `release-modules`, and
`go-lib/release-modules.sh use` puts it into the job's module cache
(`$(go env GOMODCACHE)/cache/download`) and sets `GOPRIVATE`, `GONOPROXY` and `GONOSUMDB` to the
listed repositories, leaving `GOPROXY` as it was. `go` reads the private modules from the cache,
held to `go.sum`, and every other module as before; a version the copy lacks fails on a git fetch
with no token, so no proxy and no checksum database is asked for a private module's path. No job after
`modules` holds a token that reads the private repositories, and no caller command runs where one
exists. With `private-modules` empty, `modules` is skipped, no job reads a secret, and nothing else
changes.

## nightly-vuln

A release is a Go program's module graph as well as its code, and govulncheck runs at night, in
go-nightly's `deps` job, not in the release. `nightly-vuln` holds the tag to that scan: `verdict`
runs `go-lib/release-nightly.sh`, which reads, through the API, with the run's `actions: read`:

1. the newest run of the named file on main that a schedule or a dispatch started, never a
   pull request's, whose job `nightly / deps` has ended, whether or not the run has. A run still
   going without that job's end is passed over for an older one; a completed run without the job is
   red. The newest 10 runs of each event are listed, and nothing older than a full list of 10 is read, so
   ten newer runs still going without that job's end are red even when an older run passed. The run read
   must have begun within two days. go-nightly has no commit input, so the run read its `head_sha`;
2. every file govulncheck reads, of that commit's tree and of the tag's: each `go.mod`, `go.sum`,
   `go.work` and `go.work.sum`, a nested module's included, and each `.go` file but a test's. The
   two lists must be the same, path and blob. `govulncheck ./...` reports a vulnerable symbol only
   where the code reaches it, so its result is the code's as well as the graph's: a tag whose code
   reaches a vulnerable function the night's did not must have its own scan. A `_test.go` file, and
   a file that is not Go (a page, a script), may differ;
3. the run's job `nightly / deps`, which must have succeeded: the caller's job that calls go-nightly
   is named `nightly`, as [tools/callers](own-ci.md) writes it. The jobs are read 30 a page, since GitHub
   answers HTTP 502 to 100 of a large run. A page that fails, or pages that do not hold the number of jobs
   GitHub counts, are red.

Each doubt is red: no such run, an older one, a Go file or module file that differs, a truncated
tree, a skipped or failed deps job, an API error. After a change to the code or the module files,
dispatch the nightly on main before tagging. The read takes no caller command, and no command is given the token.

## nightly-jobs

A check that runs only at night is no part of the tree's proof. `nightly-jobs` names such jobs, and
`verdict` is red unless each of them passed at the tag's commit:

```yaml
      nightly-jobs: '{"workflow": "long-runs.yml", "jobs": ["nightly / extra-check smoke ubuntu-latest"]}'
```

The value is one JSON object with the keys `workflow`, a workflow file's name, and `jobs`, a list that
is not empty, of job names as GitHub shows them, each once, none empty and none with a control
character. It may have one key more, `night`, whose one value is `"newest"`
([The newest night](#the-newest-night)); what follows here is the rule without it. Any other value is red before GitHub is asked anything. `verdict` runs
`go-lib/release-nightly-jobs.sh`, which reads, through the API, with the run's `actions: read`:

1. the runs of that file on main at the tag's commit that a schedule or a dispatch started, never a
   pull request's. There is no age limit, and a run at another commit does not count, whatever its
   files hold. A list GitHub does not give whole (over 100 runs of one event) is red;
2. of those, from the newest by the time it was created: a run that has not completed in its first
   attempt is passed over. A run being run again (attempt 2 or later, not completed) is red, since it
   had an answer and an older run must not stand in for it. The first completed run is the one read,
   whatever its own conclusion: no older run is read in its place, though this one is red or cancelled
   or lacks the job. A rerun of a run older than the one read changes nothing;
3. that run's jobs, 30 a page, 300 at most ([A run's jobs](tree-proof.md#a-runs-jobs)). Each job named
   must be there exactly once by its full name, completed, and ended `success`.

It takes no new permission and no secret, and runs no caller command. A tag whose commit no nightly
has run at is red: dispatch the nightly on main at that commit before tagging.

A run that ran `deps` alone (main [not moved](go-nightly.md#when-main-has-not-moved), or
[`scan-only`](go-nightly.md#the-scan-alone)) is refused whatever job is named: its `gate` is green and says
nothing of the tree. So where the run read lists unit jobs, each job of the workflow that calls go-nightly
must have one that ended, green or red; a run with no unit job at all, of a workflow that does not call
go-nightly, is judged by the names alone. That run is refused, not passed over for an older one: a commit
whose full nightly was green is red too, until a full night runs there, which is a dispatch on main without
`scan-only`, or the scheduled night that tests an unmoved main again, about once a week. Once main has moved
on, the release needs a newer commit.

Name jobs of the call to go-nightly itself, not a job beside it that runs `if: always()`: when the whole call
is skipped, there is no unit job to judge, and such a job can still be green. A call with
`target-repository` tests another repository's tree, so its jobs must not be named.

### The newest night

With `"night": "newest"` the jobs may come from the newest full night on main, so a release does not wait
for a night of its own:

```yaml
      nightly-jobs: '{"workflow": "long-runs.yml", "night": "newest", "jobs": ["nightly / extra-check smoke ubuntu-latest"]}'
```

It holds for every job in the list. The runs are walked from the newest, as above, with these differences:

1. a quiet night is passed over: a completed run that lists unit jobs, all of them skipped, with the
   `gate` of each job that calls go-nightly green. A night on a main that has not moved and the scan alone
   look so. But a job named may stand beside that call and run in a quiet night too: one that the night lists
   and that ended neither `success` nor `skipped` makes the tag red. Nothing else is passed over but a first
   attempt that has not completed;
2. the runs at the tag's commit come first. If a full night ran there, the newest one is judged, whatever
   its age;
3. if none did, the newest full night on main is judged. It must have been created two days ago at most,
   and its commit must be in the history of the tag's commit, which GitHub's compare answers with the run's
   `contents: read`. A rerun keeps the time its run was created, so it makes no night younger;
4. the night judged is the only one: when it is too old, outside the tag's history, red in a job named,
   cancelled or being run again, the tag is red, and no older night is read in its place. A cancelled night
   is red even when the jobs named had passed. A run whose units were all skipped and whose `gate` is red
   is no quiet night, and is red;
5. each walk is of the newest 30 runs, at the tag's commit and then on main. When none of 30 is a full
   night that has completed, the tag is red, and no older run is looked for.

Each job named is then judged as without the key. A refusal says which night was read, its commit, its age
and what to do.

What this gives up:

- What came to main after that night has not been through these jobs when it is released. The next night
  finds it.
- The night's jobs are the ones its own commit defined, not the tag's.
- A job newly named, renamed or split makes a tag wait for the first night that has it.

## Install digests

`install` runs the archive on each runner it names; `install-digest` also asks that those runners
installed the same thing. Each runner it names runs `install-command` with `DIGEST_FILE`, and the
command writes there one line, a digest of what it installed (`sha256:<64 hex>`, say, of the
installed binary, or of what that binary reports of itself): 1 to 200 characters of
`[A-Za-z0-9:_.+/=-]`, a carriage return and blank lines aside. `go-lib/release-digest.sh record`
holds the leg to that line, prints it and puts it in the job summary, and the leg uploads it as
`install-digest-<os>`. `check` downloads them, and `go-lib/release-digest.sh compare` is red unless
each runner named left its line and every line is the same, naming the two that differ; `publish`
needs `check`, so a release whose runners install different things is never published.

```yaml
      install: >-
        [{"os": "ubuntu-latest", "archive": "skein_{version}_linux_amd64.tar.gz"},
        {"os": "macos-latest", "archive": "skein_{version}_darwin_arm64.tar.gz"}]
      install-command: .github/release/install-leg.sh
      install-digest: '["ubuntu-latest", "macos-latest"]'
```

A runner of `install` that `install-digest` does not name runs as before, and its `DIGEST_FILE`
is not read. With `install-digest` `[]`, nothing is recorded or compared.

## Artifacts and their digests

Each artifact one job of the release hands to another is held to the digest its own job gave. The job that
uploads it gives the upload's `artifact-digest`, the SHA-256 of the artifact's zip, as a job output. The
job that reads it needs that job, downloads the zip as it is (`skip-decompress: true`) into a folder of its
own, and its next step, `go-lib/release-artifacts.sh`, hashes the zip, compares, and only then unpacks it.
A dry run does the same.

| Artifact | Uploaded by | The digest is in | Read by |
|---|---|---|---|
| `release-notes` | `guard`, with `notes-command` | `notes-digest` | `check` |
| `release-modules` | `modules` | `digest` | `engine`, `build`, `rebuild`, `install`, `os` |
| `engine-<pass>-<target>` | `engine` | `slot-<n>`, first | `build` its own pass's, `rebuild` and `check` both passes' |
| `runner-image-<pass>-<target>` | `engine` | `slot-<n>`, second | `check` |
| `release-build` | `build` | `digest` | `install`, `check` |
| `release-rebuild` | `rebuild` | `digest` | `check` |
| `install-digest-<os>` | `install` | `slot-<n>` | `check` |
| `release-<tag>` | `check` | `digest` | `publish` |

`engine` and `install` are matrices, and each leg gives its digests in an output of its own: `guard`
numbers the rows, and the leg of row `n` fills `slot-<n>`. A workflow declares its outputs by name, so their number is a limit: `engine-targets` names 8 targets
at most (16 slots, two passes each) and `install-digest` 8 runners. `guard` refuses more. A row [built once on
a tag](#rows-built-once-on-a-tag) keeps its two slots and leaves the second empty; for any other row an empty
slot is red. `rebuild` holds every engine of the run to its digest, and unpacks for use its own pass's and,
for a row built once, `build`'s.

It is red when a job gave no digest or something that is not one, when an artifact is not there, when there
is one more than the rows name, and when the zip has another digest. An entry that is neither a file nor a
folder is refused. Each message names the artifact: [failure messages](#failure-messages). When one job was run again by itself, run the whole release again.

The files come out as download-artifact unpacks them: no mode is kept, so a program is made executable by
the script that runs it. The canary shows all of this live on Linux, Windows and macOS
([the artifacts fixture](canary.md#the-artifacts-fixture)).

## The commands

Each `*-command` is a bash script, run with `bash -euo pipefail -c` at the tag's commit. It
reaches its step through `env:` alone, never as `${{ }}` in the script, so the runner never reads
an input as code. These are the settings, and the names each one's script is given:

| Setting | Job | Its environment |
|---|---|---|
| `notes-command` | `guard` | `VERSION`, `NOTES_DIR`; the script as `NOTES_COMMAND` |
| `guard-command` | `guard` | `TAG`, `VERSION`, `MODE`; the script as `GUARD_COMMAND` |
| `engine-command` | `engine` | `TAG`, `VERSION`, `TARGET`; the script as `ENGINE_COMMAND`; on a [cgo row](#cgo-rows) also `CGO_ENABLED`, `GOFLAGS`, `CGO_CFLAGS`, `CGO_LDFLAGS`, `SOURCE_DATE_EPOCH`, `ENGINE_BUILD_ID` |
| `prebuild-command` | `build`, `rebuild` | `TAG`, `VERSION`; the script as `PREBUILD_COMMAND` |
| `build-command` | `build`, `rebuild` | `TAG`, `VERSION`, `GORELEASER_CURRENT_TAG` (the tag); the script as `BUILD_COMMAND` |
| `check-command` | `build` | `TAG`, `VERSION`, `DIST`; the script as `CHECK_COMMAND` |
| `install-command` | `install` | `TAG`, `VERSION`, `DIST` (build's files), `ARCHIVE`, `DIGEST_FILE` (where a runner of `install-digest` writes its digest); the script as `INSTALL_COMMAND` |
| `os-command` | `os` | `TAG`, `VERSION`; the script as `OS_COMMAND` |

`GORELEASER_CURRENT_TAG` names the tag the run builds: without it GoReleaser asks git which tag is
on the commit, and a test tag and its release on one commit take each other's name.

### notes-command

`go-lib/release-guard.sh notes-command` runs it in the tag's checkout, before the notes check,
and holds it to one write: `<notes-dir>/<version>.md`, made or rewritten. It is red when:

- the checkout is not clean before it (ignored files included);
- it exits non-zero;
- it moves `HEAD`;
- it changes go-lib's own checkout in any way;
- it writes, changes or removes any other file of the checkout, ignored ones included;
- it leaves the notes a symbolic link.

The notes check then reads the file as it reads a committed one. `guard` uploads it as
`release-notes`, and `check` stages that copy, so the notes published are the ones `guard` checked.
`publish hold` asks GitHub for no notes file at the commit then, since none was committed.

## Outputs

| Output | Value |
|---|---|
| `sha` | The tag's 40-hex commit, checked on main and proved. |
| `version` | `vX.Y.Z` or `vX.Y.Z-rc.N`; a test tag's, without `-ci-test`. |
| `mode` | `release`, or `test` for a test tag, whose release `publish` leaves a draft. |
| `prerelease` | `true` for `vX.Y.Z-rc.N`, else `false`. |
| `proved-tree` | The tag's tree, which a green whole-tree run proved. |
| `proof-run` | The proving run's page. |
| `artifact` | `release-<tag>`, holding `assets/` and `notes.md`; empty unless `check` uploaded it. |
| `asset-count` | The number of files under the artifact's `assets/`, the checksums file with them. |
| `assets` | A JSON list of those files' names. |
| `ci-sha` | The commit of birdtable/ci the run used. |
| `publish` | `true` when the run is on the tag itself, so `publish` runs once every job before it is green; else `false`. |
| `release-url` | The release's page, once `publish` created it and read it back; else empty. |

## Jobs

Every job checks birdtable/ci out at `job.workflow_sha`, refusing a commit it cannot name, and the
caller's code only through validate-sha at the tag's commit, with `on-main: true`.

| Job | Runs when | What it does |
|---|---|---|
| `guard` | always | `go-lib/release-settings.sh` (the settings, and the plan), `go-lib/release-guard.sh tag` (a dry run: `dry-run`; from GitHub, so a private repository needs no credential in git), validate-sha with every commit and tag, `go-lib/release-guard.sh notes-command` when `notes-command` is set, `go-lib/release-guard.sh notes`, then `guard-command`. |
| `verdict` | `guard` is green, and the run is not a dry run | validate-sha, then tree-proof with `sha` and `tag-sha` the tag's commit, then, with `nightly-vuln` set, `go-lib/release-nightly.sh`, then, with `nightly-jobs` set, `go-lib/release-nightly-jobs.sh`. |
| `modules` | `verdict` is green and `private-modules` is not empty | validate-sha, setup-go with no cache, the two secrets checked passed, the app token minted (`contents: read` on `private-modules`), then `go-lib/release-modules.sh fetch`; uploads `release-modules`. |
| `engine <pass> <target>` | `verdict` is green and `engine-targets` is not empty | setup-go with no cache, on a cgo row `go-lib/release-cgo.sh`, `engine-command` (on a `linux_*` row in `engine-image`, by `go-lib/release-container.sh`), and uploads `engine-path` as `engine-<pass>-<target>` and the pass's runner image as `runner-image-<pass>-<target>`; then, on a `darwin_*` row on a macOS runner, `go-lib/release-start.sh`. |
| `start <target>` | the run is a dry run, every `engine` is green, and a `windows_*` row's runner is not a Windows one | on `windows-latest`: `engine-build-<target>`, held to its digest, then `go-lib/release-start-windows.sh` ([a Windows program must start](#a-windows-program-must-start)). No job needs it. |
| `build` | `verdict` and every `engine` are green | validate-sha with every commit and tag, setup-go (and setup-node) with no cache, the `engine-build-*` artifacts into `engine-path`, `prebuild-command`, `build-command`, `check-command`; uploads the assets and the checksums file as `release-build`. |
| `rebuild` | as `build` | the same on a runner of its own, with no `check-command`, and with the `engine-rebuild-*` artifacts in `engine-path`, but `engine-build-<target>` for a row [built once](#rows-built-once-on-a-tag) (it downloads every `engine-*`); uploads the checksums file as `release-rebuild`. |
| `install <os>` | `build` is green and `install` is not empty | `release-build` into `dist`, then `install-command` with the matrix's `ARCHIVE`; on a runner of `install-digest`, `go-lib/release-digest.sh record` and the digest uploaded as `install-digest-<os>`. |
| `os <os>` | `verdict` is green and `os` is not empty | setup-go with no cache, then `prepare` when named, then user namespaces on a GitHub-hosted Ubuntu runner ([go-lib.md](go-lib.md#user-namespaces-on-ubuntu)), then `os-command`, within `os-timeout-minutes`. |
| `check` | `build` and `rebuild` are green, and `install` and `os` are green or not asked for; on a dry run, `build` and `rebuild` are green, so a red `install` or `os` does not hide whether the two builds are the same | `go-lib/release-check.sh`: each engine's two passes the same, but for a row `guard`'s plan says was built once, which it names; the two checksums files the same, build's files held to it, each asset named in it; with `install-digest` set, `go-lib/release-digest.sh compare` after it; then `assets/` and `notes.md` (the notes without their heading) uploaded as `release-<tag>`. |
| `sign` | `attest` is set, the run is on a release's tag itself, and `guard`, `verdict` and `check` are green | with `contents: read`, `id-token: write` and `attestations: write`: `release-<tag>` downloaded, then `actions/attest` over its assets and checksums file; uploads the attestation as `release-attestation` ([a signed release](#a-signed-release)). |
| `publish` | the run is on the tag itself, `guard`, `verdict` and `check` are green, whatever was skipped before them (a `modules` with no `private-modules`), and `sign` is green, or skipped with no signature asked for | with `contents: write` alone: `release-<tag>` downloaded, and `release-attestation` after a green `sign`, then `go-lib/release-publish.sh hold` (the proved commit on main, by validate-sha's check run again, and `<notes-dir>/<version>.md` a file at it, unless `notes-command` wrote it; the tag still at that commit; no release of it yet, the files `check` staged, each held to the checksums file and, with `attest`, to its signature), `create` (`gh release create --verify-tag --draft`, a pre-release for a candidate), `read` (GitHub's draft read back) and `public` (a release tag's draft read back again and the tag checked, made public by its id, and read back not a draft; a test tag's stays a draft). |

`engine`, `build`, `rebuild`, `install` and `os` each need `modules` green, or skipped with
`private-modules` empty, and after setup-go take `release-modules` through
`go-lib/release-modules.sh use`. Each job that downloads an artifact holds it to the digest the job before
gave, before anything reads it: [artifacts and their digests](#artifacts-and-their-digests).

There is no gate: a red job is red on its own, and `publish` needs `guard`, `verdict`, `check` and `sign`.

## Failure messages

`guard` and `verdict` also give validate-sha's ([validate-sha.md](validate-sha.md#failure-messages))
and tree-proof's ([tree-proof.md](tree-proof.md#failure-messages)).

| Message | Why | What to do |
|---|---|---|
| `go-release: refused: <setting> ...` | a setting it cannot use: the message names it and what it takes | Fix the caller's `with:`. |
| `go-release: guard: refused: <tag> is not vX.Y.Z or vX.Y.Z-rc.N` | the tag's name | Tag `vX.Y.Z` or `vX.Y.Z-rc.N`, either with `-ci-test` for a test. |
| `go-release: guard: refused: <tag> is a lightweight tag` | `git tag` without `-a` | Delete it, and tag again with `git tag -a`. |
| `go-release: guard: refused: GitHub has no tag <tag> in <repo>` | the tag was deleted, or never pushed | Push the tag. |
| `go-release: guard: refused: no change notes for <version>` | no `<notes-dir>/<version>.md` at the tag's commit | Land the notes, then tag the commit that has them. |
| `go-release: guard: refused: <file> holds no notes under its heading` | the notes file is a heading alone | As above. |
| `go-release: guard: refused: <v> is later than <version> in <notes-dir>` | a later version's notes are already at the commit | Release the latest version, or tag an earlier commit. |
| `go-release: guard: refused: notes-command wrote <path> (<status>): it may write <notes-dir>/<version>.md alone` | the command wrote, changed or removed another file (`??` new, ` M` changed, ` D` removed, `!!` ignored) | Have it write the version's notes file alone, and anything else outside the checkout. |
| `go-release: guard: refused: notes-command exited <n>: ...` | the command failed | Read its output above. |
| `go-release: guard: refused: notes-command moved HEAD off the tag's commit <sha>` · `changed go-lib's own checkout at <dir>` · `left <file> a symbolic link: the notes are a file` | the command checked out another commit, wrote into go-lib's checkout, or linked the notes | Have it write the notes file alone, as a file. |
| `go-release: guard: refused: the tag's checkout is not clean before notes-command: ...` | an earlier step left a file in the checkout | Report it: guard's steps before it write nothing there. |
| `go-release: refused: private-modules names "<name>", which is not a repository name: …` · `… names a repository twice` · `… is not a JSON list of repository names` (`go-lib: modules: …` in go-lib.yml, `go-release-proof: refused: …` in go-release-proof.yml) | a name that is not 1 to 100 letters, digits, `.`, `_` or `-` (a comma, a slash, a space, dots alone), a name twice, or not a list. It is refused before any app token is minted: in `guard`, in go-release-proof's `proof`, and in go-lib's `modules` before its token step | Name each repository once, by its name alone (`corelib`, not `birdtable/corelib`). |
| `go-release: refused: private-modules is set, but the repository is '<visibility>', not private` · `go-lib: modules: private-modules is set, but the repository is ...` | the caller is public or internal, so the modules' copy would be readable beyond the repository | Make the repository private, or require no private module. |
| `go-lib: modules: private-modules is set but the secret modules-app-id is not passed` · `modules-app-key` | the caller sets `private-modules` and does not pass the secret | Pass both secrets by name in the call's `secrets:`. |
| `go-lib: modules: go mod download failed, so the modules could not be fetched ...` | the app is not installed on a listed repository, lacks `contents: read`, or `go.mod` names a module that is not there | Install the app on each repository of `private-modules` with `contents: read`; read `go`'s error, with the token masked. |
| `go-lib: modules: the app token was not revoked: GitHub answered <code> and not 204` | GitHub refused the revocation | Run again; report it if it repeats. The token expires within the hour. |
| `go-lib: modules: private-modules names <repo>, but go.mod requires no module of <path>` | a repository listed that the build does not need | Take it out of `private-modules`: the token reads no more than the build needs. |
| `go-lib: modules: the copy of the modules holds the app token: nothing is uploaded` | a downloaded file holds the token | Report it; nothing was uploaded. |
| `go-lib: modules: the copy of the modules lacks <repo>` | `release-modules` is not what `modules` uploaded | Run again; report it if it repeats. |
| `go-release: nightly-vuln: refused: no scheduled or dispatched run of <file> on main that could be read has a nightly / deps job that ended` · `the newest run of <file> on main left to read, run <id> (<event>), began <time>, more than two days ago` | the nightly has not run on main, or not lately, or its deps job has not ended, or 10 newer runs hide the one whose job has | Dispatch the nightly on main, and run the release again once `nightly / deps` is green. |
| `go-release: nightly-vuln: refused: run <id> of <file> read <sha>, whose scanned files are not the tag's (<files>)` | the code or the module graph changed after the nightly's run, or the tag is not main's head | Dispatch the nightly on main at the tag's commit, then run the release again. |
| `go-release: nightly-vuln: refused: the nightly / deps job of run <id> (<event>) of <file> ended <conclusion>` | govulncheck found a vulnerability, or the job did not run | Read the deps job; fix the finding, land it, and tag again. |
| `go-release: nightly-vuln: refused: run <id> (<event>) of <file> has no job named nightly / deps` | the caller's job that calls go-nightly is not named `nightly`, or `nightly-vuln` names another file | Name the job `nightly`, or name the go-nightly caller. |
| `go-release: nightly-vuln: refused: GitHub truncated the tree of <sha>` · `reading ...: <GitHub's error>` · `the jobs of run <id> of <file> could not all be read: ...` | the tree is too large to list at once, or GitHub refused, or left a job out, or a run still going gained a job while its pages were read | Run again; report it if it repeats. |
| `go-release: nightly-jobs: refused: nightly-jobs cannot be used: <why>` | the value is not the object [nightly-jobs](#nightly-jobs) takes | Fix the caller's `with:`. |
| `go-release: nightly-jobs: refused: no scheduled or dispatched run of <file> on main at <sha> has completed, ...` | the nightly has not run at the tag's commit, or has not ended | Dispatch the nightly on main at that commit, or wait for it, and run the release again. |
| `go-release: nightly-jobs: refused: run <id> (<event>) of <file> at <sha> is being run again (attempt <n>, <status>), ...` | the newest run that has had an answer is being rerun | Wait for it to end, and run the release again. |
| `go-release: nightly-jobs: refused: run <id> (<event>) of <file> at <sha> ran no unit job to its end (<calling job>), ...` | the newest completed run ran `deps` alone (main not moved, or `scan-only`), or did not get through its unit jobs | Dispatch the nightly on main at that commit without `scan-only`, or wait for its next full night there, and run the release again. Once main has moved on, release a newer commit. |
| `go-release: nightly-jobs: refused: run <id> (<event>) of <file> at <sha> has no job named "<job>"` · `has <n> jobs named "<job>"` | the name is not the job's full name, the run did not make it, or two jobs have it | Name the job as the run shows it. |
| `go-release: nightly-jobs: refused: run <id> (<event>) of <file> at <sha> has the job "<job>" ended <conclusion>` · `... not completed: <status>` | the job did not succeed in the run read | Read the job; fix the finding, or dispatch the nightly again and run the release once it has passed. |
| `go-release: nightly-jobs: refused: the newest full night of <file> on main, run <id> (<event>), was created more than two days ago, ...` | with `"night": "newest"`: no full night has run on main lately; quiet nights after it do not count | Dispatch a full night on main, not the scan alone, and release once it is green. |
| `go-release: nightly-jobs: refused: the newest full night of <file> on main, run <id> (<event>), ran at <sha>, which is not in the history of the tag's commit <sha>, ...` | with `"night": "newest"`: the tag is older than the night, or beside it | Release a commit that has the night's commit in its history. |
| `go-release: nightly-jobs: refused: run <id> (<event>) of <file> at <sha> was cancelled, ...` | with `"night": "newest"`: the newest full night was cancelled | Run its jobs again, or dispatch a full night on main, and release once it is green. |
| `go-release: nightly-jobs: refused: no scheduled or dispatched run of <file> on main is a full night that has completed, ...` · `none of the newest 30 runs of <file> on main is a full night that has completed, ...` | with `"night": "newest"`: every run read was quiet or had not completed | Dispatch a full night on main, or wait for the one going, and release once it is green. |
| `go-release: nightly-jobs: refused: whether <sha> is in the history of <sha> could not be read, ...` · `run <id> (<event>) of <file> names no commit, ...` · `was created at a time that cannot be read, ...` | with `"night": "newest"`: GitHub refused, or its answer is not one this check knows | Run again; report it if it repeats. |
| `go-release: nightly-jobs: refused: asking GitHub for the <event> runs of <file> ...` · `GitHub's answer for the <event> runs ... is not a whole list ...` · `reading the jobs of run <id> of <file>, page <n>, ...` · `the jobs of run <id> of <file> cannot be judged, ...` | GitHub refused, or did not give a list whole | Run again; report it if it repeats. |
| `go-release: start <target>: <file> does not start: run with --version, it ended with the Windows error code <code>` · `was still running after 30s` · `was refused by Windows, with error <n>` | the program was built on another system, and does not run on Windows | Read what it printed, above the message. `0xC0000135` is a DLL that is not there: link with `-static`, or put the DLL beside the program. A program that waits when it is given `--version` must answer it, or exit. |
| `go-release: start <target>: <file> could not be run: release-start-windows.ps1 gave no answer; ...` | PowerShell failed on the runner, so nothing is known of the program | Read the lines above it, and run the job again; report it if it repeats. |
| `go-release: start <target>: START_SECONDS '<value>' is not a number of seconds from 1 to 9999` · `the target is not a windows_* one` · `the engine's folder '<folder>' is not a folder` · `no temporary folder` | the job gave the script what it cannot use, or the runner's disk is full | Run the job again; report it if it repeats. |
| `go-release: start <target>: the engine holds no Windows program, so nothing was started` (a warning) | `engine-path` holds no program | Nothing, when the engine is an archive or a DLL. |
| `go-release: engine-image: windows_amd64: neither deb.debian.org nor snapshot.debian.org gave <package>, ...` | Debian's servers did not answer | Run it again later. |
| `go-release: engine-image: windows_amd64: <server> gave <package> with the sha256 <sum>, not <sum>, ...` | the server's file is not the one `go-lib/mingw.txt` holds | Report it; nothing was installed. |
| `go-release: engine-image: windows_amd64: engine-path holds no Windows x64 program: ...` | `engine-command` built for the runner, or for another folder | Set `GOOS`, `GOARCH`, `CC` and `CXX` on its build for Windows. |
| `go-release: engine windows_amd64: <file> asks for <dll>, which no Windows has and which does not lie beside it: ...` | a MinGW library is linked as a DLL | Link with `-static`, or put the DLL beside the program. |
| `go-release: engine windows_amd64: <file> is linked without <protections>: ...` | a linker flag turned a protection off | Take that flag out of `engine-command`. |
| `go-release: engine <target>: <file> has no LC_UUID load command, ...` | the program was linked with `-Wl,-no_uuid`, so macOS will not start it | Take `-Wl,-no_uuid` out of the caller's `cgo-ldflags-darwin` or `cgo-ldflags`, and out of `engine-command`'s own linker flags. |
| `go-release: engine <target>: <file> does not start: run with --version, it was killed by signal <n>` · `ended with exit code <n>` · `was still running after 30s` | the program built, and does not run on the row's own runner | Read what it printed, above the message. With `missing LC_UUID load command`, as the row above. A program that waits when it is given `--version` must answer it, or exit. |
| `go-release: engine <target>: <folder> holds no Mach-O executable, ...` (a warning) | `engine-path` holds no program, so none was checked | Nothing, when the engine is an archive or a library. |
| `go-release: check: the two builds of <tag> differ` | the release does not build to the same bytes; the diff of the two checksums files is printed | Find what differs (a time, a path, an order) and make the build reproducible. |
| `go-release: refused: engine-targets: the rebuild of <target> is <value>, not "always" or "dry-run"` | a row's `rebuild` has another value | Use one of the two, or leave it out. |
| `go-release: refused: engine-targets: "rebuild": "dry-run" is for darwin_* and windows_* rows alone, not <targets>: ...` | the setting is on a row of another system | Take it off that row ([rows built once on a tag](#rows-built-once-on-a-tag)). |
| `go-release: check: engine <target>: rebuild left no files` | the row is built twice, and its second build is not there | Read that `engine` leg's log, and run the whole release again. |
| `go-release: check: engine <target>: said to be built once, but there is a rebuild of it` · `ROWS is not the matrix release-settings.sh wrote` | `guard`'s plan and the run's artifacts do not agree | Report it. |
| `go-release: check: build made no <checksums>` · `rebuild made no <checksums>` | `build-command` wrote no checksums file | Set `checksums`, or have the build write one. |
| `go-release: check: <file> does not hold to <checksums>` | a file changed after its sum was taken | Take the sums last. |
| `go-release: check: <file> is not named in <checksums>` | an asset the checksums file leaves out | Sum every asset, or narrow `assets`. |
| `go-release: check: build made no asset that assets names` | `assets` matches nothing | Fix `assets`. |
| `go-release: publish: <tag> is at <sha>, which is not on main: nothing is published off main` | the commit is not main's head or behind it (validate-sha's message comes first) | Tag a commit on main. guard and verdict refuse it first; this is publish's own check. |
| `go-release: publish: no change notes for <version>: ...` | `<notes-dir>/<version>.md` is not a file at the commit | Land the notes, then tag the commit that has them. guard refuses it first. |
| `go-release: publish: <tag> is at <sha>, not <sha>, the commit verdict proved: the tag moved` | the tag was moved after the run started, or between `create` and `read` | Release from a run on the tag as it is now. |
| `go-release: publish: a release of <tag> already exists: delete it to publish <tag> again` | a run of this tag published it already, or someone made it by hand. A reason after `exists` names what keeps a draft from being this run's own | Delete the release if it is to be made again, and run again. |
| `go-release: publish: the artifact holds <files>, not the <files> check staged` · `<file> does not hold to <checksums>` | the downloaded artifact is not what `check` uploaded | Run again; report it if it repeats. |
| `go-release: refused: attest is set, but the repository is '<visibility>', not public: ...` | `attest: true` in a private or internal repository | Take `attest` out of the call. |
| `go-release: refused: attest is '<value>', not true or false` · `go-release: publish: attest is ...` | go-release.yml gave the script something it does not take | Report it. |
| `go-release: check: the release has a file named attestation.json, ...` · `the release has <n> files: attest signs 1024 at most, ...` | `attest` is set, and `assets` takes in a file with the signature's name, or too many | Name the file otherwise, or release fewer. |
| `go-release: publish: attest asked for a signature on <tag>'s files and there is none: ...` | `sign` made no attestation, and `publish` ran | Read `sign`'s log, and run the whole release again; report it if it repeats. |
| `go-release: publish: <file> is not signed by <workflow> at <sha> for <repo>, <tag> at <sha>: <gh's error>` · `<file> is signed by <names>, not by <workflow>` | the attestation is not of these bytes, or was not made by this workflow for this tag | Do not publish the files by hand. Run the whole release again; report it if it repeats. |
| `go-release: publish: check's assets is not a JSON list of names without attestation.json, ...` · `no workflow to hold the signature to: ...` · `no commit to hold the signature's workflow to: ...` | go-release.yml gave the script something it does not take | Report it. |
| `go-release: publish: gh release upload <tag> failed: <GitHub's error>` | GitHub refused a file of the draft an earlier attempt left | Read GitHub's error, and run the failed job again. |
| `go-release: publish: the artifact holds no notes for <tag>` | `notes.md` is empty | As guard's notes messages. |
| `go-release: publish: gh release create <tag> failed: <GitHub's error>` | GitHub refused the release | Read GitHub's error; delete any half-made release, and run again. |
| `go-release: publish: GitHub has <n> releases of <tag>, not 1` · `the release of <tag> is titled ...` · `has draft ...` · `has pre-release ...` · `does not hold the notes check staged` · `holds <files>, not the <files> check staged` · `holds assets not uploaded: <files>` | the release read back is not the one asked for; before `public` it is still a draft, which no one but the repository's writers sees | Delete the release, and run again; report it if it repeats. |
| `go-release: publish: making the release of <tag> public failed: <GitHub's error>` · `GitHub's release of <tag> has no id` | GitHub refused to make the draft public | Read GitHub's error; the release is still a draft: delete it, and run again. |
| `go-release: install digest: <os>: install-command wrote no digest file to $DIGEST_FILE` · `wrote <n> lines, not one` · `wrote '<line>', not 1 to 200 characters ...` | the runner is in `install-digest`, and its `install-command` wrote no digest, or not one line in form | Have `install-command` write one line to `$DIGEST_FILE`. |
| `go-release: install digest: <os> installed <digest>, and <os> installed <digest>: the runners do not install the same release` | two runners of `install-digest` installed different things | Read each `install` leg's summary; nothing is published. Find why the archives install different binaries, and tag again. |
| `go-release: install digest: <os>: the leg wrote no digest file` | `check` found no `install-digest-<os>` | Read that `install` leg's log. |
| `go-release: refused: engine-targets names <n> targets: 8 at most, ...` · `install-digest names <n> runners: 8 at most, ...` | more than go-release.yml has an output for ([artifacts and their digests](#artifacts-and-their-digests)) | Name 8 at most. |
| `go-release: artifacts: <artifact>: the zip downloaded has the digest <digest>, not <digest>, which its job gave; ...` | the artifact is not the one its own job uploaded | If one job was run again by itself, run the whole release again. Otherwise report it. |
| `go-release: artifacts: <artifact>: its job gave no digest; ...` · `what its job gave is not a digest, ...` · `what its job gave is not two digests` | the job that uploads it left its output empty, or put something else there | As above. |
| `go-release: artifacts: <artifact>: not there: the run has no such artifact` | the artifact was deleted, or has expired | Run the whole release again. |
| `go-release: artifacts: <artifact>: one more than the <kind> artifacts of this run` | an artifact has a name the rows of the run do not give | Take the upload of that name out of the caller's workflow. |
| `go-release: artifacts: <artifact>: its download holds <n> files, not one zip` · `its download is not one zip` · `its zip cannot be read` · `its zip does not unpack: ...` · `its files cannot be read` · `no folder to unpack in` · `its files cannot be put in <folder>` | the download is not whole, or the runner has no room | Run again; report it if it repeats. |
| `go-release: artifacts: <artifact>: its zip holds an entry that is neither a file nor a folder` | an entry that is neither a file nor a folder is refused | Report it. |
| `go-release: artifacts: FROM and TO each name a folder` · `NAME names no artifact` · `PASS is build, rebuild or both, ...` · `ROWS ...` · `OUTPUTS ...` · `<artifact>: slot <n> cannot be read` · `release-artifacts.sh takes one, ...` | go-release.yml gave the script something it does not take | Report it. |

## The workflow's own rules

`go-lib/rules.sh` reads go-release.yml by go-lib.yml's rules
([go-lib.md](go-lib.md#the-workflows-own-rules)), with these differences:

- `permissions` holds `contents: read` and `actions: read`, once, at the top, and only `publish` and `sign`
  set their own: `publish` `contents: write`, and nothing else; `sign` `contents: read`, `id-token: write` and
  `attestations: write`, and nothing else. A write anywhere else is red;
- `sign` is what the rule holds, word for word: its `needs:` and `if:`, `engine`'s first four steps, `check`'s release
  held to its digest, `actions/attest` given the folder of its assets alone, the upload of the attestation, and the
  two steps of the API call count. So an `environment:`, a cache, a secret, a checkout or a command of the
  caller's in it is red. `actions/attest` is at a full commit, and in no other job;
- `guard`, `check` and `publish` are given `ATTEST` from the input, and `publish` runs
  `go-lib/release-publish.sh` `hold`, `create`, `read` and `public` in that order, each step word for word: `hold` is given
  the workflow to hold a signature to, written in the file and never an input, and the commit the run used;
- only `modules-app-id` and `modules-app-key` are declared as secrets, and only `modules` reads them
  or a minted token; it mints one token, once, with `permission-contents: read` alone, for
  `github.repository_owner` and the repositories of `private-modules`;
- `publish` needs `[guard, verdict, check, sign]`, and its `if:` is exactly
  `${{ !cancelled() && needs.guard.outputs.publish == 'true' && needs.guard.result == 'success' && needs.verdict.result == 'success' && needs.check.result == 'success' && (needs.sign.result == 'success' || (needs.sign.result == 'skipped' && needs.guard.outputs.sign != 'true')) }}`:
  off the tag it is skipped, after a red `verdict` it is skipped, and so it is after a `sign` that is red, or
  that was asked for and did not run. canary.yml proves it on a pull
  request through [the publish fixture](canary.md#the-publish-fixture), which has it word for word, and
  the `needs:` and `if:` of `install`, `check` and `sign` too, but for one term of `sign`'s;
- a job with an `if:` whose needs, however far back, hold a job with an `if:` (one that can be
  skipped) starts its own `if:` with `!cancelled()` or `always()`: with no status function GitHub adds
  `success()`, which skips the job whenever any job before it was skipped. A job with no `if:` is not
  checked: every job but `guard` has one;
- an `if:` folded over lines (`>-`, `|`) is read whole, its lines joined by one space, so each of these
  rules reads all of it, and a `#` in one is refused: YAML keeps it as text there, so it is no comment;
- nothing runs `gh release` in the file, and only `publish` runs `go-lib/release-publish.sh`;
- `verdict` runs validate-sha before tree-proof, and no job checks out the caller's code but
  through validate-sha (go-lib's own checkout at `job.workflow_sha` aside);
- no job runs `test.sh`;
- each setup-go is given `cache: false` and each setup-node `package-manager-cache: false`;
- a `run:` script reads no `${{ }}`: every input, and every `*-command`, reaches it through `env:`;
- each job that runs `build-command` sets `GORELEASER_CURRENT_TAG` to `inputs.tag`;
- `engine` keeps its container step (`id: container`, `if: matrix.container != ''`, running
  `go-lib/release-container.sh`) and the upload of its record
  (`runner-image-${{ matrix.pass }}-${{ matrix.target }}`, with no `if:` and
  `if-no-files-found: error`), which `check` reads. After both its uploads it runs
  `go-lib/release-start.sh`, given `TARGET` and `ENGINE_PATH`, with the `if:`
  `startsWith(matrix.target, 'darwin_') && runner.os == 'macOS'`; the step holds nothing else, so no
  `shell:`, `working-directory:` or other `env:`, and no step of it
  has `continue-on-error` but the one that keeps the API call count. No CI run goes through
  that wiring before a caller's release or dry run, so the rule is what holds it;
- `build` and `rebuild` keep their `if:` word for word, each in it `engine` green, or skipped when no
  engine was planned: `engine` uploads an engine before it can refuse it, so this condition is what keeps
  a refused one out of the release;
- `start` is what the rule holds, word for word: a dry run alone, on `windows-latest`, `engine`'s first four steps, the
  engine held to its digest, `go-lib/release-start-windows.sh` given `TARGET` and `ENGINE` alone, and after it the two
  steps of the API call count and nothing else. So it checks out nothing of the caller's, and uploads nothing that `check`,
  `build` or `publish` reads;
- the twelve jobs are `guard`, `verdict`, `modules`, `engine`, `start`, `build`, `rebuild`, `install`, `os`,
  `check`, `sign` and `publish`, and their needs are: `verdict` needs `guard`; `modules` `[guard, verdict]`;
  `engine` `[guard, verdict, modules]`; `start` `[guard, engine]`; `build` and `rebuild` `[guard, verdict, engine, modules]`;
  `install` `[guard, build, modules]`; `os` `[guard, verdict, modules]`; `check`
  `[guard, engine, build, rebuild, install, os]`; `sign` `[guard, verdict, check]`; `publish`
  `[guard, verdict, check, sign]`;
- each download keeps its zip (`skip-decompress: true`, and a `path:` of its own under
  `${{ runner.temp }}/artifacts/`), and the next step, on the same `if:` and with `env:` and `run:` alone,
  is the one that holds it: `go-lib/release-artifacts.sh`, given the output of the job that made it. An
  artifact no job gives a digest for is not downloaded;
- each job that uploads an artifact gives its digest as an output, word for word, and in `engine` and
  `install` each slot is filled by the leg of that number alone. The API call count is no artifact of the
  release: no job reads it;
- `check` keeps its `if:` word for word: on a release `install` and `os` green, or skipped when not asked
  for, since `publish` asks nothing of them itself; on a dry run `build` and `rebuild` alone;
- `rebuild` downloads `engine-*`, and its next step takes them with `PASS: rebuild`; `check` downloads the same
  with `PASS: both`;
- `check` gives `go-lib/release-check.sh` the engine matrix of `guard` as `ROWS`, word for word: that is how it is told
  which rows were built once;
- `check` runs, once each and in this order, `go-lib/release-check.sh`, the download of `install-digest-*`,
  the step that holds them, `go-lib/release-digest.sh compare` and the upload of the release. Every other
  download is before the first. The first and the last have no `if:`, the three between them only `if: fromJSON(needs.guard.outputs.run).digest`, and none has a key besides those it needs, so no
  `shell:` or `working-directory:`. Nothing else is uploaded there but the API call count. Of the values in
  a step's `env:` and `with:`, only the artifact's name or pattern and `if-no-files-found: error` are checked,
  and another step between these five is not refused, but for one between a download and the step that holds it;
- in every job, nothing has `continue-on-error` but the one step that keeps the API call count
  ([api-calls.md](api-calls.md)): not the job, and not a step that takes that one's name or artifact;
- `defaults:` is there, `run: shell: bash`, at the top, and nothing else: another shell or folder there would
  be every `run:` step's, and with none a `run:` step on Linux has no `pipefail`. No step has a `shell:` of its
  own;
- there is no `gate`;
- the file's first lines point to this page.

## Tests

`tests/release` holds the cases of [a signed release](#a-signed-release), over a real attestation of a public release that another project's workflow made: `attest-byte` (a changed byte), `attest-signer` (another workflow signed it), `attest-signer-prefix` (the workflow asked for is only the beginning of the one that signed, with a `gh` that compares the beginning alone), `attest-none` (no signature), `attest-ref` (the right workflow at another ref) and `attest-commit` (the right workflow at the tag while it named another commit) are each refused; `attest-draft` (the attestation is in the draft under its one name, and a second attempt puts its own in place of the last one's, and nothing else); `settings-attest`, `guard-attest`, `check-attest` and `check-attest-many` (the value and a repository that is not public, which run signs, and the names and number of files); and `rules-sign` (`sign` as the workflow rules hold it, and its scopes planted elsewhere).

It holds the cases of [a Windows row built on Linux](#a-windows-row-built-on-linux): `settings-windows-linux-tag` (built on a tag, and in the job `start`'s matrix in a dry run alone), `check-elsewhere` (what `check` says of it on a tag), `artifacts-start` (the engine `start` takes, held to its digest), `rules-start` (the job `start` as the workflow rules hold it), `start-windows-exit`, `start-windows-running`, `start-windows-answer` and `start-windows-programs` (`release-start-windows.sh` with PowerShell stubbed: a Windows error code, a program still running, no answer that can be read, and which files are programs), `settings-windows-linux` (which rows have MinGW's image), `cgo-windows-linux` (its flags, and the runners and containers it refuses), and `windows-linux` and `windows-linux-*`, which run `release-container.sh` with `docker` stubbed by a script that runs what the container would: the record; no token among the container's variables; no apt with `system-packages` set; another sha256; servers that do not answer; no Windows program, or one that cannot be read; a DLL of MinGW's that is not there; each protection missing; another thread model, C library or image; a bad `mingw.txt`; and `engine-check.sh` for the row; of `windows-linux-security*`: a package of the security archive is taken from it alone, a wrong sum there, its path without its date, and a main package never asked for there. `tests/go-lib`'s `mingw-look` and `mingw-look-*` run `mingw-look.sh` over planted answers: nothing newer, a newer package in the release, one in the security archive alone, a newer image, no answer and an answer that cannot be read. canary's `engine-windows-build` and `engine-windows` run it for real, and `engine-windows` starts programs of each kind on Windows, one that lacks a DLL and one that never ends among them ([canary.md](canary.md)). It holds `cgo` (a cgo row's environment per system, the runner it must run on, and a real
program built in two folders to the same bytes, which loses `-buildid=` when its build passes its own
`-ldflags`; go-release.yml's own default adds no darwin linker flag; `ENGINE_BUILD_ID` on darwin is the
same in two checkouts of one tree and another for another tree, version, target or flag, and empty elsewhere), `engine-check` (`engine-check.sh` with `docker` and `go` stubbed: a cgo target's flags reach the container in one step, an unset setting has go-release.yml's default and one set empty is empty, a target without cgo gets none of the job's own cgo environment, and `engine-command`'s exit status is the check's; refused: no target or a darwin one, no command, an image that is empty or not by digest, another architecture's runner, and an input with no default; it needs `yq`), `start-uuid`, `start-signal`,
`start-timeout` and `start-exit` (`release-start.sh` over programs that are scripts, with `file` and
`otool` stubbed: no `LC_UUID`, in one architecture of two as well, a death by signal, an exit code of 126,
127 or 134, and a program still running at its time are red; any other exit code counts as started, and
the program sees none of the job's environment), `settings-once` (a row whose `rebuild` is `"dry-run"` has no `rebuild` leg on a tag, a test tag among them, says `once` and keeps its slots, and has both legs in a dry run; `"always"` is the same as nothing), `settings-once-value` and `settings-once-linux` (another value, and a row that is not `darwin_*` or `windows_*`, are refused), `settings` (skein's settings give each engine target twice and the install
and os matrices; `{version}` is filled in; each bad setting is refused, `install-digest` naming one
runner or one not in `install` among them), `digest` (`record` holds a leg to one line in form and
names its runner when it is not; `compare` passes the same digests, and is red on two that differ,
naming both, and on a runner that left none), `artifacts` (`release-artifacts.sh` over zips: each artifact read by its name is
unpacked when it has the digest its own job gave, and red with another), `artifacts-missing` (no digest, one that is not a digest, no artifact, and a download
that is not one zip), `artifacts-entries` (an entry that is neither a file nor a folder is refused), `artifacts-engine`, `artifacts-runner-image` and `artifacts-install-digest` (the rows of a
matrix, each held to the digest in its slot), `artifacts-once` (`rebuild` takes `build`'s engine for a row built once, and its own for each other), `artifacts-once-digest` and `artifacts-once-missing` (that engine with another digest, with none, or not there is red), `artifacts-once-images` (such a row has the build pass's runner image alone), `check-engine-differs` and `check-once-missing` (a row built twice whose two engines differ, or whose second is missing undeclared, is red), `check-once` (a row built once is named in the log and the summary, and a second build of it is red), `private` (`private-modules` is refused unless the repository is private), `modules` (with `go` and `curl` stubbed: `fetch` refuses a repository that is not private, gives `go mod download`
the token in git's extraheader alone, in `GIT_CONFIG_*` and never in an argument, and `GOPRIVATE` the listed repositories alone, revokes the token
with its header on curl's stdin whether the download passed or not, on a refusal and on a TERM, copies only the listed repositories and never `cache/vcs`, writes
no output, and is red on an unrevoked token, a failed download, a copy holding the token, a listed
repository not required and an empty token; `use` puts the copy into the module cache, with `GOPRIVATE`, `GONOPROXY` and `GONOSUMDB` and no `GOPROXY`), `offline` (a real `go`, offline: the copy's version builds from the module cache, and a version the copy lacks fails on git and never asks the proxy or the checksum database), `guard` (GitHub's answers recorded: an annotated
tag, a test tag and a candidate pass; a lightweight tag, a missing tag and a bad name are refused;
the latest notes pass, by version order; `notes-command` passes writing or keeping the version's notes, and is refused for another file made, changed, removed or ignored, a failed exit, a moved HEAD, a change to go-lib's checkout, a linked notes file and an unclean checkout; a run on the tag says `publish` runs, a run on a branch,
another tag or no ref says it is skipped), `nightly` (a fake `gh` answering from fixtures: the newer of a schedule and a dispatch is read, and passes with its scanned files the tag's, a test's `.go` file and a file that is not Go aside; refused: no run, one over two days old, a module file or a `.go` file that differs, a module file missing, a truncated tree, a tag with no `go.mod`, a deps job failed, skipped or absent, an API error, and a name that is not a workflow file, which asks GitHub nothing), `nightly-ended` (a run still going is read once its deps job has ended, and passed over for an older one until then), `nightly-ended-red` (that job ended failed, cancelled or skipped is red, though an older run passed), `nightly-full-page` (nothing older than a full list of 10 runs is read), `nightly-pages`, `nightly-page-fails` and `nightly-page-unread` (the deps job on the second page passes or is refused as on the first; a page that fails is red whatever the first had printed; pages short of a job are red), `check` (two same builds stage their assets and notes;
builds that differ, a changed file and an unnamed asset are red), `publish` (GitHub's answers
recorded: `hold` passes the commit on main with its notes file, the tag at it, no release and the
assets held to the checksums file, and refuses a commit off main (ahead or diverged), no notes file
or one that is not a file, a moved tag, a release that exists, an asset missing or changed and no notes;
`create` always makes a draft, and a pre-release only for a candidate; `read` is red on each
mismatch read back, with nothing made public: no release, its title, not a draft, pre-release,
notes, an asset missing or not uploaded, a tag moved after; `public` makes a release tag's draft
public by its id and reads it back, leaves a test tag's a draft, and is red on a tag moved first,
with nothing made public, on GitHub refusing, and on a release still a draft after), `step-nightly-vuln` and `step-nightly-jobs` (`verdict`
keeps each of its two reads of the nightly: after tree-proof, on its own input), the `nightly-jobs` cases
(`nightly-jobs-newest`, `-other-commit`, `-going-first`, `-rerun` and `-no-run`: which run is read, and red
with none; `-absent`, `-job-twice`, `-job-ended`, `-two`, `-name-end` and `-name-quotes`: each job named is
there once, by its whole name, and passed; `-list-not-whole`, `-jobs-not-whole` and `-page-fails`: an answer
that is not whole is red; `-value-control`, `-value-empty-name`, `-value-extra-key`, `-value-file`,
`-value-json`, `-value-missing-key`, `-value-no-jobs`, `-value-twice` and `-value-two`: an unusable value is
red and asks GitHub nothing; `-deps-red`, `-deps-green`, `-two-calls` and `-call-unit`: a run that ran
`deps` alone is red; `-unit-red`: a red unit job alone is not), the `nightly-jobs-night` cases, of
`"night": "newest"` (`-older-commit`, `-own-commit`, `-quiet-schedule`, `-quiet-start`, `-scan-alone` and `-going`: which
night is read; `-old`, `-old-quiet`, `-red`, `-cancelled`, `-none`, `-history`, `-rerun`, `-gate-red`,
`-half`, `-start-skipped`, `-quiet-start-red` and `-limit`: a night that refuses the tag, with no older one read in its place;
`-list-not-whole`, `-history-unread` and `-unnamed`: an answer that cannot be judged is red; `-value`:
another value of `night` is red and asks GitHub nothing; `-says`: a refusal names the night, its commit,
its age and what to do) and `rules` (the file keeps its rules, and each broken copy is
red, naming the rule: among them a `publish` off the tag, one past a red `guard` (a tag off main,
or with no notes) or a red `verdict`, one with more
than `contents: write` or none, and a write or `release-publish.sh` in another job, a secret declared besides the two, a secret or the token
read outside `modules`, a token asking more than `contents: read` or not scoped to `private-modules`,
a building job that does not need `modules`, and an `engine` job whose container step loses its id or
its `release-container.sh`, whose record upload is gone or no longer `if-no-files-found: error`, or whose darwin start check is
gone, on another `if:`, before the uploads, under `continue-on-error`, or given a `shell:`, a
`working-directory:` or another `env:`, any job with `continue-on-error` anywhere but on the step that keeps the
API call count, a `check` job with its comparison, its digest steps
and its upload out of order, missing, twice, or given another `if:` or key, another `defaults:` or none, a step with a `shell:`
of its own, a download that does not keep its zip or that the next step does not hold, an upload whose digest is no
output of its job, a key that is not written plain, a job whose step for that count lacks it, and a `build` or a `rebuild` without the
`engine` condition), each green on the repository and red under
its planted break: `bash tests/run.sh release`. The canary calls the workflow on a tag this
repository never has, so GitHub reads the whole file and guard refuses the tag; `publish` never
runs there ([canary.md](canary.md)).
