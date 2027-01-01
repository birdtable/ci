# canary

`.github/workflows/canary.yml` runs this repository's shared units, as a pull request leaves them,
against the public callers at their main. A change that would turn a caller red is red here
first, before any caller picks it up at `@main`.

```
  pull request's head ─┬─► public-text-workflow   head's public-text.yml on this pull request
                       ├─► public-text-go-run     head's check.mjs + patterns.json over
                       │                          go-run main's last change
                       ├─► go-run (3 systems)     head's setup-go-lib on go-run's main,
                       │                          then go-run's build, vet and tests
                       ├─► go-lib                 head's go-lib.yml called on go-run's main,
                       │                          the whole tree, both modules
                       ├─► go-lib-lint-task       the same, with lint-task: lint and extra-checks
                       ├─► node-prepare           head's setup-node-npm with 24 and with
                       │                          tests/node-fixture/.nvmrc, then a prepare red on another Node,
                       │                          on each system
                       ├─► engine-image (2 archs) head's go-lib/engine-check.sh, in the default
                       │                          engine-image: a static cgo engine twice
                       ├─► engine-windows         head's go-lib/engine-check.sh for windows_amd64 on two
                       │                          Linux runners: the same bytes, started on Windows
                       │                          by its release-start-windows.sh, and two refused
                       ├─► engine-darwin          head's go-lib/release-cgo.sh and release-start.sh on
                       │                          macOS: a cgo engine twice, and one refused
                       ├─► apt-sources (4 legs)   head's setup-go-lib/packages.sh with real apt and a
                       │                          broken source planted: installs, a missing one red
                       ├─► userns                 head's go-lib/userns.sh on ubuntu-latest, then a
                       │                          test under go-testkit's NoNetwork
                       ├─► go-nightly             head's go-nightly.yml called on go-run's main
                       ├─► go-flake-hunt          head's go-flake-hunt.yml called on go-run's main,
                       │                          two tests, 2 shards × 2 systems
                       ├─► go-flake-hunt-task     the same on this repository, with a task of its
                       │                          root Taskfile.yml, on Windows
                       ├─► release-proof          head's go-release-proof.yml on main's commit
                       │                          and on this head, each red for its reason
                       ├─► artifacts (3 systems)  head's go-lib/release-artifacts.sh over the uploads
                       │                          of a matrix, each held to its leg's digest
                       ├─► golden-update          head's go-golden-update.yml called with a
                       │                          refs/ branch: red at its inputs step
                       ├─► go-tools               head's go-tools.yml called on the pull request's
                       │                          own event: red at its refusal, by name
                       ├─► table                  head's ref-against-base.yml at this head
                       │                          and main, then with a command red by design
                       └─► content-workflow       head's content.yml on this pull request,
                                                  with gragas as its validate, and the
                                                  artifact of one extra-check
                                                  (content-artifact); one file handed
                                                  from a call's validate to a later
                                                  call's extra-check (content-handout,
                                                  content-input)
                                       │
                                       ▼
                       canary ──► actions/verdict: red unless each job above is green
```

The shared units callers use are public-text, setup-go-lib, `go-lib.yml`, `go-nightly.yml`,
`go-flake-hunt.yml`, `go-release-proof.yml`, `go-golden-update.yml`, `go-tools.yml`, `go-release.yml`, content.yml,
make-lib.yml, `ref-against-base.yml`, `sticky-comment.yml` and `npm-release.yml`. The callers are go-run, and this repository itself: content.yml checks it as a content
repository's pull request is checked, go-flake-hunt.yml runs a task of its root Taskfile.yml, make-lib.yml runs its root Makefile's targets, and the release
proof and the release run on its commits. Each new caller or shared workflow becomes a job here, and a
need of the `canary` job.

## Jobs and when

All on `pull_request`, every pull request, and again when a draft is marked ready. A job's macOS runner is
taken only when the pull request changes a file the job reads: [macOS jobs](#macos-jobs).

| Job | Runner | What it proves |
|---|---|---|
| `mac-units` | `ubuntu-latest` | nothing of a unit: it says which of the jobs below run on macOS, and why ([macOS jobs](#macos-jobs)). |
| `public-text-workflow` | `ubuntu-latest` | this head's `public-text.yml` runs on a pull request as a caller runs it, and passes this pull request. The required public-text check is main's copy; this is the copy a merge would publish. |
| `public-text-go-run` | `ubuntu-latest` | this head's `check.mjs` and `patterns.json` find nothing in the last change go-run's main took: its patch, its commit's message and identities, and its subject and body as the title and body. A hit means the new patterns would turn go-run red on text go-run already publishes. gitleaks is not run here: its pin is proved by `public-text-test`. |
| `go-run` | Ubuntu, Windows, macOS | this head's setup-go-lib sets go-run's main up as go-run's own test job does, and go-run's two modules (`.` and `tools/gate`) build, vet and pass their tests, with the race detector on Ubuntu as go-run's own test job runs them. |
| `cgo` | Ubuntu, Windows, macOS | this head's setup-go-lib with `cgo: true` sets `CGO_ENABLED=1` and, on Windows, a MinGW gcc, and `tests/cgo-fixture`, one C function called through cgo, builds and passes its test there. |
| `engine-image` | `ubuntu-latest`, `ubuntu-24.04-arm` | this head's `go-lib/engine-check.sh`, the script a caller's extra-check runs ([an engine check before the tag](go-release.md#an-engine-check-before-the-tag)), runs `go-lib/release-cgo.sh` and `go-lib/release-container.sh` as go-release's engine job does, in one step, in go-release.yml's default `engine-image` (read from the file, and red unless it is by digest), with its default flags and `system-packages: jq`: `tests/cgo-fixture/cmd/engine`, one call into the C library, linked statically, twice, each pass's engine moved out of the checkout before the next, as each pass of go-release has a checkout of its own. Both builds are the same bytes, statically linked, owned by the runner's user, and run. |
| `engine-windows-build`, `engine-windows` | `ubuntu-latest` and `ubuntu-22.04`, then `windows-latest` | this head's `go-lib/engine-check.sh` builds `tests/windows-fixture`, a Go program whose C++ counts in four threads under a mutex, for `windows_amd64` [on Linux](go-release.md#a-windows-row-built-on-linux), on each of the two runner images: `go-lib/mingw.txt`'s packages are fetched from Debian, held to their sha256 and installed in its image, and the program's header and DLLs are checked. `engine-command` first builds and runs the same program for Linux, so a linker flag for Windows that reached that build would be red. The two Windows programs are the same bytes, and one starts on Windows and says what it counted, run by this head's `go-lib/release-start-windows.sh`, as go-release's job `start` runs it. `tests/actions/canary/start-windows.sh` then builds four more with the image's own MinGW: one that ends with 53, the low 8 bits of `0xC0000135`, starts; one prints what it is given, which is `--version`, no input and [the short environment](go-release.md#a-windows-program-must-start); one that lacks MinGW's DLLs is refused with `0xC0000135`; and one that never ends is refused after 5 seconds, and is gone. Two controls for the third: it starts under the runner's whole `PATH`, and a copy of the script given that `PATH` passes it. |
| `engine-darwin` | `macos-latest` | this head's `go-lib/release-cgo.sh`, with the `cgo-*` defaults read from go-release.yml (`tests/actions/canary/cgo-defaults.sh`), builds `tests/cgo-fixture/cmd/engine` twice with `go build -a`, in temporary folders whose paths have two lengths: both builds are the same bytes, and `go-lib/release-start.sh`, the check go-release's engine job ends with, finds the `LC_UUID` and starts the program. Two controls: the same two builds with an empty `-buildid` must differ ([a darwin engine's build id](go-release.md#a-darwin-engines-build-id)), and the engine linked with `-Wl,-no_uuid` must be refused by `release-start.sh`, for the missing `LC_UUID` and for the program killed by signal 6. Both builds are on one runner; that two runners agree is what go-release's `check` compares, on a release or a dry run. |
| `apt-sources` | `ubuntu-24.04`, `ubuntu-22.04`, `ubuntu-latest`, and `ubuntu-latest` in the default `engine-image` | `tests/actions/canary/apt-sources.sh` plants a broken source in `sources.list.d`, a `file:` folder with no Release file, and a plain `apt-get update` is red with it, as it was with a runner's `packages.microsoft.com` answering 403 (red otherwise, as the job would prove nothing; a source that refuses the connection is only an apt warning, so it would not do). This head's `actions/setup-go-lib/packages.sh` then installs `hello` all the same, from the system's own sources alone: 24.04's and `ubuntu-latest`'s `ubuntu.sources`, 22.04's and the image's `sources.list`. A package that does not exist is still red, at its install, and the planted list is still there. On the runner it runs through sudo; in the image as root, as `go-lib/release-container.sh` runs it. |
| `go-lib` | as go-lib.yml places each job | this head's `go-lib.yml`, called with `target-repository: birdtable/go-run`, `target-ref: main`, `modules: [".", "tools/gate"]`, `os-pr: ["ubuntu-latest", "windows-latest", "windows-11-arm"]` and `lint-modules: ["."]` (go-run lints its root module alone; `tools/gate`, its tool module, is vetted and tidied), is green on go-run's main. The call reads go-run's tree as a dispatch does: changes answers everything, so every job the plan has runs, on every system of `os-pr`. It names no proof tree: proof refuses another repository's tree. Its jobs check go-lib out at this head's commit, as a caller's call would at main's. |
| `go-lib-lint-task` | as go-lib.yml places each job | the same `go-lib.yml` on go-run's main with `lint-task: lint`: each static job runs go-run's own `lint` task, with the task runner and the linter pinned in `tools/`, in place of its `golangci-lint` step, and `extra-checks` runs the same task as one `extra-check` job. One `os-pr` runner and no race. |
| `node-prepare` | `ubuntu-latest`, `windows-latest`, `macos-latest` | this head's `actions/setup-node-npm`, one leg with `node-version: 24` and one with `node-version-file: tests/node-fixture/.nvmrc`, then go-lib's `prepare` step as it is, running `tests/node-fixture/prepare.sh`: red unless `node` on PATH is the major `.nvmrc` names, from setup-node's tool cache. go-lib.yml takes a target with a root `go.mod`, which this repository lacks, so this job runs go-lib's two steps itself; the go-lib calls above set no node input and skip the Node step. |
| `userns` | `ubuntu-latest` | the image refuses an unprivileged user namespace (`kernel.apparmor_restrict_unprivileged_userns` reads 1: red otherwise, as the job would prove nothing), then this head's `go-lib/userns.sh` runs as go-lib's test jobs run it, with `LABEL: ubuntu-latest`, and `tests/userns-fixture`, one test under go-testkit's `NoNetwork()` with no system let off, passes: a dial of 192.0.2.1:9 fails and loopback works. go-lib.yml takes a target with a root `go.mod`, which this repository lacks, so this job runs go-lib's step itself; the go-lib calls above run it in each test job, on go-run. |
| `content-workflow` | `ubuntu-latest` | this head's `content.yml` runs on a pull request as a content repository calls it: `tests/content/prepare.sh` installs gragas v0.1.0, checked against its sha256, as a caller's prepare script installs its checker; `gragas version` is the validate command; `links` checks every tracked Markdown file here. `secrets-range` is off: hatch refuses a range that touches public-text's `gitleaks*.toml` files, and `standard-test`'s `content` job runs the scan, red and green, with the real tools. On a pull request that changes only non-code files it runs `changes` and `gate` alone. On a draft its `gate` is red until the pull request is marked ready. Two `extra-checks` scripts make the same folder, and one entry names it as its `artifact`. |
| `content-artifact` | `ubuntu-latest` | that run holds one artifact of an extra-check, `extra-tests-content-canary-artifact.sh-ubuntu-latest`, with every file of the folder, the hidden one too; the entry without `artifact` uploaded nothing. When only non-code files changed no extra-check runs, and it holds that none is there. |
| `content-handout` | `ubuntu-latest` | this head's `content.yml` whose `validate` writes one file and hands it out as `validate-artifact`, with `select: off`. |
| `content-handout-digest` | `ubuntu-latest` | that artifact is there by its name, and gives the file's sha256 as an output. |
| `content-input` | `ubuntu-latest` | a later call of `content.yml` whose `extra-checks` entry takes the file as `input-artifact` and `input-sha256`: its script reads it at `CI_INPUT_FILE`, outside the checkout. |
| `content-input-make` | `ubuntu-latest` | the fetch steps of `tag-push.yml`'s `make`, on the same artifact: `tag-push.yml` refuses a pull request, so it is not called here. |
| `make-lib-workflow` | `ubuntu-latest`, one `macos-latest` | this head's `make-lib.yml` runs on a pull request as a repository built with make calls it, with the targets of this repository's root `Makefile`, which builds nothing here: `make-lib-suite` runs `bash tests/run.sh make-lib` on Linux, and runs too when `docs/make-lib.md` alone changes, through its `paths`; `canary-first` then `canary-second`, one row on `macos-latest` under `macos-max-parallel: 1`, prove a row's targets run in order on one runner, and that `target-macos` and the toolchain record run on macOS. `supply-chain` runs OSV-Scanner over `tests/make-lib/canary/Package.resolved`, one real pin. On a pull request that changes only non-code files and not `docs/make-lib.md` it runs `changes`, `supply-chain` and `gate` alone. |
| `go-nightly` | as go-nightly.yml places each job | this head's `go-nightly.yml`, called with `target-repository: birdtable/go-run`, `target-ref: main`, both modules, `os-extra: ["ubuntu-24.04-arm"]` and `fuzztime: 10s`, is green on go-run's main. `target-repository` makes it a dispatch, so `moved` is true and every job runs. Its `cache-write` runs setup-go-lib/save, whose gate refuses a pull request, so nothing is written. The job grants `actions: read` for the moved lookup. |
| `go-flake-hunt` | as go-flake-hunt.yml places each job | this head's `go-flake-hunt.yml`, called with `target-repository: birdtable/go-run`, `target-ref: main`, a `test` pattern naming two of the `exit` package's tests, `packages: ./exit`, `count: 3`, `shards: 2`, `systems: ["ubuntu-latest", "windows-11-arm"]`, `race: true` and `minutes: 5`, is green on go-run's main: the plan names four hunt jobs, race on Linux and off on `windows-11-arm`, each runs the two tests 3 times, and the gate joins them. The empty plan, of no job, is the `find` case of `tests/flake-hunt`. The token reads contents alone. |
| `go-flake-hunt-task` | `windows-latest`; its plan and gate as go-flake-hunt.yml places them | this head's `go-flake-hunt.yml`, called on this repository at this head with `task: hunt-fixture`, `every-package: true` and `minutes: 5`: the task runner the root `tools.lock` pins runs the root `Taskfile.yml`'s task once, its events reach test-counts, and both packages of `tests/hunt-task-fixture` have a passing test. The refused settings are the `task-*` cases of `tests/flake-hunt`. |
| `release-proof` | `ubuntu-latest` | this head's `go-release-proof.yml` is called twice on this repository, as `release-proof-on-main` and `release-proof-off-main`, and each must be red for its own reason. At main's head, read by a `main-sha` job whatever the pull request's base is, validate-sha passes and tree-proof finds no proof, since nothing here uploads one: `proved=false` with the tree named. At the pull request's head, validate-sha refuses it: `proved=false` with no tree. The two calls are not needs of `canary`; this job is. |
| `artifacts` | `ubuntu-latest`, `windows-latest`, `macos-latest` | how go-release.yml's jobs hand an artifact on, through [the artifacts fixture](#the-artifacts-fixture): each leg of a matrix gives the digests of its uploads in a slot of its own, and on each system this head's `go-lib/release-artifacts.sh` holds the downloads to them and unpacks them as download-artifact does; and, on Linux, a row built once goes through `rebuild`'s and `check`'s scripts. |
| `publish-if` | `ubuntu-latest` | the `if:` of go-release.yml's `install`, `check`, `sign` and `publish` as GitHub reads them, through [the publish fixture](#the-publish-fixture), called five times: as `publish-if-modules-skipped`, where `modules` and `engine` are skipped, no signature is asked for, and `install`, `check` and `publish` must run (`success`, `published` `true`); as `publish-if-check-red`, where `check` is red and `publish` must be skipped (`failure`, `published` empty); and, with a signature asked for, as `publish-if-sign-green`, where `publish` must run, `publish-if-sign-red`, where `sign` is red and `publish` must be skipped (`failure`, `published` empty), and `publish-if-sign-skipped`, where `sign` does not run and `publish` must be skipped too (`success`, `published` empty). The two red calls are not needs of `canary`; this job is. |
| `golden-update` | `ubuntu-latest` | this head's `go-golden-update.yml` is called as `golden-update-refused` with `branch: refs/heads/x`, a ref's full name that its inputs step refuses before any of the caller's code is fetched, so the call must be red with an empty `artifact` and an empty `sha`. The call is not a need of `canary`; this job is. |
| `go-tools` | `ubuntu-latest` | this head's `go-tools.yml` is called as `go-tools-refused` on the pull request's own event, and must be refused by name, as only a push to main may run it. `tools/canary/go-tools-refused.sh` reads the run: the call is red at its step `a push to main, with prepare and tools-bin`, its error says `the event is 'pull_request', not a push`, and the checkout of the caller's code and every step that uses it were skipped. `go-tools.yml` has no output, so the job's token reads the run's jobs (`actions: read`) and their annotations (`checks: read`). A write of the entry is not shown here, since no pull request may write: `standard-test`'s `shared-tools` job shows the save's on a push to main. The call is not a need of `canary`; this job is. |
| `table` | `ubuntu-latest` | this head's `ref-against-base.yml` is called twice on this repository. As `table-head-main` it runs a command that prints a table of this tree's file counts at this head and at main, each on its own runner, and must be green: `ref-sha` is this head, `base-sha` another commit, `changed` is `true`, `ref-saved` is `true`, and the comment it uploads holds the table and a `diff` block and stops at `end`. As `table-red-command` its command prints a table with a run of four backticks, saves its fixtures and exits 3, and the call must be red: `ref-status` 3, `ref-saved` `true` (the cache kept what a red run built), and the table in a five-backtick fence. `tests/ref-against-base/canary/check.sh` reads both. The red call is not a need of `canary`; this job is. |
| `canary` | `ubuntu-latest` | `actions/verdict` over every job above but eight calls that are red by design, each judged by a job of its own that is a need: the two release-proof calls, the two red publish-if calls, the golden-update call, the go-tools call and the two table calls: the one check a ruleset requires, by this name. |

Each go-run job prints the go-run commit it ran on, as `canary: go-run at <sha>`.

## macOS jobs

A macOS runner is the scarcest there is, so a job of `canary.yml` or `standard-test.yml` takes one only when a
file it reads changes. Linux and Windows run as they always do; a job on several systems loses its macOS leg
alone.

`tools/mac-units/units.txt` is the table: for each such job the files and folders it reads, and one list,
`none`, of what no macOS job reads. The first job of each workflow, `mac-units`, runs `tools/mac-units/run.sh`,
which holds the names of the changed files to the table. A renamed file counts by its old name and its new one.
The names are those between the merge base and the head on a pull request, and those of the push's own range on
a push to main.

Every macOS job runs when:

- a changed file is in no line of the table;
- `canary.yml`, `standard-test.yml` or a file of `tools/mac-units` changed;
- the names cannot be read, or there are none;
- the base commit has no table, or one that cannot be read;
- the pull request's base is not `main`, compared by its exact name, letter case included. A change of base
  starts no run, so a green won against another branch would stand once the pull request is moved to main.

The table and the script are the base commit's, never the pull request's, so a pull request cannot shorten the
list for itself: a new line counts from the next one. The summary of `canary`, and of standard-test's
`verdict`, names each job left out and the reason in one line:

    macOS left out of go-run, cgo: none of the 3 changed files is one they read
    macOS: every job runs: a changed file is in no line of the table

`engine-darwin` runs on macOS alone, so it is skipped whole, and `canary` takes that skip only when `mac-units`
gave it. A `mac-units` that is red, or did not run, is a red `canary`.

A new job on macOS needs a line in the table, and a job that starts to read another folder needs that folder in
its line. `tests/mac-units` is red when a macOS job has no line, or names a path of this repository that its line
does not hold. It reads names in the workflows and in the scripts they run, not what a program opens while it
runs: add that by hand.

## Inputs

canary.yml has none. It is not called: it runs on this repository's pull requests. go-run is always its main.
canary-publish-if.yml, the [publish fixture](#the-publish-fixture) canary.yml calls, has three, and
canary-artifacts.yml, the [artifacts fixture](#the-artifacts-fixture), has one, `os`:

| Input | Type | Default | Notes |
|---|---|---|---|
| `check-red` | boolean | `false` | Turns the publish fixture's `check` red, so its `publish` must be skipped. |
| `sign` | string | `off` | What becomes of the publish fixture's `sign`: `off`, nobody asked for a signature; `green` and `red`, it ran and passed or failed; `skipped`, a signature was asked for and `sign` did not run. Its `publish` must run after the first two alone. |
| `dry-run` | boolean | `false` | go-release.yml's input of that name, which `check`'s `if:` reads. No call sets it. |
| `os` | string | required | The runners of the artifacts fixture's `read` job, a JSON list. |

## Outputs

canary.yml and canary-artifacts.yml have none. canary-publish-if.yml has one:

| Output | Notes |
|---|---|
| `published` | `true` when the fixture's `publish` ran, else empty. |

## What it needs

`permissions: contents: read`, with `actions: read` for the jobs that read runs and `checks: read` for `go-tools`,
which reads one job's annotations, and nothing more: no write, no secret, and no checkout keeps a credential.
No pull_request run holds `contents: write`, so go-release.yml is not called here: see
[canary-release](#canary-release).
It runs nothing from a caller's pull request: go-run is checked out at its main, which go-run's
own required checks guard. setup-go-lib's cache is read and never written, since no job runs the
save.

A pull request from a fork runs `public-text-workflow` red: public-text refuses a workflow loaded
from any repository but birdtable/ci.

## The publish fixture

`.github/workflows/canary-publish-if.yml` is go-release.yml's job graph cut to its shape: `guard` says
`publish=true`, `verdict` is green, and `modules` and `engine` are skipped, as a call with no
`private-modules` and no `engine-targets` skips them. `build`, `rebuild` and `os` follow, `install` needs
`modules`, and `check` needs `engine` and is red when the call sets `check-red`. `sign` signs nothing: it is green, red or skipped as the call's
`sign` says. Its `install`, `check`, `sign` and
`publish` jobs have go-release.yml's `needs:` and `if:` word for word, but for one term more in `sign`'s
that skips it (`inputs.sign != 'skipped'`), which `go-lib/rules.sh` holds, so a
change to one of those is proved here on a pull request, with no tag and no write: the fixture checks
nothing out, runs nothing but `echo`, and its token has no permission. With no status function in an `if:`,
GitHub adds `success()`, which asks every job before it to have passed, so a skipped `modules` or `engine`
would skip the job: each `if:` starts with `!cancelled()` and keeps its own result checks, which a red
`check` fails. `publish` runs only when `check` did, and `check` only when `install` did, so a `publish`
that ran shows all three.

| Message | Job | What to do |
|---|---|---|
| `canary::go-release's publish if: after a skipped modules: want publish run (success, published 'true')` | `publish-if` | `install`, `check` or `publish` was skipped after a skipped `modules` or `engine`: its `if:` has no `!cancelled()`, or asks for the success of a job that was skipped. Read `publish-if-modules-skipped`'s log. |
| `canary::go-release's publish if: after a red check: want publish skipped (failure, published '')` | `publish-if` | `publish` ran past a red `check`: its `if:` no longer asks for `check`'s success. |
| `canary::go-release's publish if: after a green sign: want publish run (success, published 'true')` | `publish-if` | a signed release would not be published: `sign` or `publish` was skipped. Read `publish-if-sign-green`'s log. |
| `canary::go-release's publish if: after a red sign: want publish skipped (failure, published '')` · `with a signature asked for and sign skipped: want publish skipped (success, published '')` | `publish-if` | a release asked to be signed would be published unsigned: `publish`'s `if:` no longer asks for `sign`'s success, or takes a skipped `sign` without asking `guard` whether a signature was asked for. |

## The artifacts fixture

`.github/workflows/canary-artifacts.yml` is how go-release.yml's jobs hand an artifact on, cut to its
shape ([artifacts and their digests](go-release.md#artifacts-and-their-digests)). Its `engine` job is a
matrix of five legs, whose rows this head's `go-lib/release-settings.sh` wrote for a test tag, a name that is
never made: `linux_amd64` and `windows_amd64` built twice, and `darwin_arm64`
[built once](go-release.md#rows-built-once-on-a-tag). Every leg runs on Linux and uploads text files. Each
uploads two artifacts and gives their digests in the output of its own slot, 1 to 5. The job declares a sixth
slot, which no leg has, and the leg of slot 2 ends last on purpose. Its `read`
job runs on Linux, Windows and macOS, downloads the same artifacts as zips and as the action unpacks them,
and runs `tests/actions/canary/artifacts.sh`, which is red unless:

- the five slots are all there, and the sixth is empty;
- this head's `go-lib/release-artifacts.sh` finds each zip to have the digest its leg gave;
- the files it unpacks have the names, bytes and modes of the action's own unpacking, among them a name
  with spaces, one with a leading dot, one with a letter past ASCII, and files that were 755 and 400;
- with two slots changed over, or one empty, the script is red and unpacks nothing;
- a zip with an entry that is neither a file nor a folder is refused.

Each of its messages starts with `canary::artifacts: ` and says what differs. The job's log has the
difference above it.

Its `once` job, on Linux, takes the same engines as go-release.yml's `rebuild` and `check` do, and runs
`tests/actions/canary/artifacts-once.sh`, which is red unless:

- `rebuild` gets `build`'s engine for `darwin_arm64` and its own for the two others, and is red when that
  engine has another digest or is not there;
- `darwin_arm64` has the build pass's runner image alone;
- `go-lib/release-check.sh` is red on `linux_amd64`, whose two engines differ on purpose, on `darwin_arm64`
  when the matrix does not say it is built once, and on a second build of it when the matrix does;
- without `linux_amd64` it is green, and its log and summary name `darwin_arm64` as built once.

Its messages start with `canary::artifacts-once: `. It does not show go-release.yml's own `env:` lines on a
tag, which only a release runs: `go-lib/rules.sh` holds those.

## canary-release

`.github/workflows/canary-release.yml` calls this repository's `go-release.yml` as
`release-no-tag`, with `tag: v0.0.0-ci-test.0`, which this repository never has. GitHub reads the
whole called file when the run starts, so a file it refuses is red, as is an input the call passes
and the file lacks (the call passes `install`, with `{version}`, `install-command` and
`install-digest`, as a program does); and guard must refuse the tag,
since GitHub names no commit for it: the `release` job is red unless the call is red with no `sha`
and no `artifact`. Nothing is built, and `publish` never runs: the run is on a branch, not the tag,
and guard is red.

The call grants `contents: write` and `actions: read`, since GitHub refuses a call whose `publish`
job asks for more than its caller grants. It also grants `id-token: write` and `attestations: write` for the
job `sign`, which is skipped here as `publish` is: the call does not set `attest`, and guard is red. No pull_request run holds a write, so it is not a leg of the canary: it runs on each push to main, and by hand, by whoever lands a pull request that
changes go-release.yml, before it lands: `gh workflow run canary-release.yml --ref <branch>`. On a
pull request, go-release.yml is held by actionlint, zizmor, `go-lib/rules.sh` and
`bash tests/run.sh release`. It holds no secret, and no checkout keeps a credential.

| Message | Job | What to do |
|---|---|---|
| `canary-release::go-release on a missing tag: want refused by guard (failure, no sha, no artifact)` | `release` | go-release.yml ran past guard on a tag with no commit, or GitHub refused the file: read `release-no-tag`'s log. |

## canary-release: tag-push

The same file calls this repository's `tag-push.yml` as `tag-push-no-source`, with `source` the all-zero sha, which no repository has, and `records` named, so the call grants `contents: write` and `pull-requests: write`. `make` must be red at its checkout, before any task: the `tag-push` job is red unless the call is red with no `tags` and no `pr-url`. `push` and `records-pr` never run, so nothing is tagged, pushed or opened. It runs with the rest of canary-release, on a push to main and by hand, never on a pull request.

| Message | Job | What to do |
|---|---|---|
| `canary-release::tag-push on a missing source: want refused by make (failure, no tags, no pull request)` | `tag-push` | tag-push.yml ran past make on a source that does not exist, or GitHub refused the file: read `tag-push-no-source`'s log. |

## canary-release: sticky-comment

`sticky-comment.yml` may write a pull request, and no workflow a pull request starts here may, so it
is called by canary-release too, on a push to main and by hand. `sticky-pr` finds the pull request to
post to: the dispatch's `pr`, else the one the run's commit belongs to (on main, the one that merged
it). `sticky-body` calls the head's `sticky-comment.yml` with the header `canary-sticky` and a body;
`sticky-artifact` calls it again with the same header and a body from an artifact,
`sticky-artifact-make`'s, as `ref-against-base.yml`'s table job uploads one; `sticky-no-body` calls it
with no body, red by design at `check`. The `sticky` job is red unless the first two are green, the
third red, exactly one comment on the pull request holds the header, it is `github-actions[bot]`'s,
it holds this run's second body and not the first, and no comment holds the refused call's header.
Before a pull request that changes sticky-comment.yml lands, run it on the branch:
`gh workflow run canary-release.yml --ref <branch> -f pr=<number>`.

| Message | Job | What to do |
|---|---|---|
| `canary-release::no pull request for <sha>: dispatch with -f pr=<number>` | `sticky-pr` | The commit belongs to no pull request: dispatch with one. |
| `canary-release::sticky-comment: <what>` | `sticky` | One expectation above is broken: read `sticky-body`'s, `sticky-artifact`'s or `sticky-no-body`'s log, and the pull request's comments. |

## canary-release: npm-release

`npm-release.yml`'s call must grant `id-token: write`, and no workflow a pull request starts here may, so it is
called by canary-release too, on a push to main and by hand. `npm-dry-run` calls the head's file with
`dry-run: true`: `guard` takes the run's commit, `pack` packs the small package of `tests/npm-release/package`
with plain `npm pack`, and `publish` is skipped. Its `publish-command` is `exit 1`. The `npm` job is red unless
the call is green and the one archive was handed on. It does not show the publishing: only a caller's first
real tag does ([npm-release](npm-release.md#what-to-know-before-the-first-tag)).

| Message | Job | What to do |
|---|---|---|
| `canary-release::npm-release on a dry run: want success, and birdtable-ci-canary-0.0.0.tgz alone packed` | `npm` | npm-release.yml refused a dry run, packed something else, or GitHub refused the file: read `npm-dry-run`'s log. |

## The private canary

Callers that are not public are checked by a canary of their own, outside this repository, which
calls this repository's workflows at a given ref. It is started by `workflow_dispatch` with the
pull request's head sha, by whoever lands the pull request, before it lands. Nothing in this
repository starts it, and no token for it is given to a pull request.

## Failure messages

| Message | Job | What to do |
|---|---|---|
| any public-text message (`docs/public-text.md`) | `public-text-workflow` | This pull request's own text, or the edited workflow, is red: read the message. |
| `public-text <class>::<place>: <what>` | `public-text-go-run` | A pattern this head adds or changes matches go-run's published text. Narrow the pattern, or, if go-run's text is truly private, fix go-run first. |
| `the check could not run, so nothing was checked: ...` | `public-text-go-run` | Re-run; go-run's clone or check.mjs failed. |
| any `setup-go-lib::` message (`docs/setup-go-lib.md`) | `go-run` | The edited setup-go-lib fails on a real caller. |
| a build, vet or test failure | `go-run` | Read the log. If go-run's main is red by itself (its own last run on main), the canary is red for every pull request here until go-run is fixed: say so on the pull request, and do not land around it. |
| any go-lib message (`docs/go-lib.md`, "Failure messages") | `go-lib` | The edited go-lib.yml or one of its scripts fails on a real caller, or go-run's main is red by itself: read the job's log, as for `go-run`. |
| any content message (`docs/content.md`) | `content-workflow` | The edited content.yml or its scripts fail on this repository, or a Markdown link here is broken. |
| `content-artifact: ...` | `content-artifact` | The run holds another set of `extra-*` artifacts, or other files, than the two scripts under `tests/content/` make: read content.yml's upload step. When `content-workflow` is red too, start there. |
| `a draft pull request runs public-text alone, and nothing here: ...` | `content-workflow` | Mark the pull request ready for review: the canary runs again. |
| `canary::table-head-main: <what>` · `canary::table-red-command: <what>` | `table` | The edited ref-against-base.yml or its scripts gave another table, status or cache result: read the call's log and its job summary. |
| `canary::go-tools-refused: <what>` | `go-tools` | The edited go-tools.yml or `go-lib/go-tools.sh` ran on a pull request, was red elsewhere or for another reason, or renamed a step the check reads: read `go-tools-refused`'s log. When the run's jobs or annotations could not be read, re-run. |
| `❌ <job> → 🔴 failure` (verdict) | `canary` | Read that job's log. |

## Tests

The canary is its own test: each of its jobs runs the real units on a real caller. A planted
break, a pattern that matches go-run's last title, turns `public-text-go-run` red with exit 1;
a broken setup-go-lib turns `go-run` red as standard-test's `wrong-sha` shows; a broken go-lib script
turns `go-lib` red as its case in `tests/go-lib` shows.
