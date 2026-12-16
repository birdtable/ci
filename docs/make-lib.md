# make-lib

`.github/workflows/make-lib.yml` is the called workflow for a repository built with make, whatever its
language. Its checks are the repository's own make targets: each row of `targets` runs `make` for its
targets, in order, on the runner it names. Beside them, OSV-Scanner reads the repository's lockfiles
for known vulnerabilities on every run.

```
  changes ─┬─► supply-chain   OSV-Scanner over the repository's lockfiles, on every run
           ├─► leaks          gitleaks and hatch over the commits the run brings (go-lib.yml's scan)
           ├─► target         each row of targets off macOS: make <target>, in order, on its runner
           └─► target-macos   the macOS rows, target's steps word for word, at most macos-max-parallel at once
                    │
                    ▼
  gate ──► actions/verdict: red unless each job is green, or skipped where changes ordered it
```

`changes` reads the diff with `select: paths` ([selection.md](selection.md)). Any change to code
runs every row, and every push runs every row. A pull request that changes only non-code files (an
image, `CHANGELOG.md`, a Markdown file) runs `supply-chain` and `leaks` alone, beside `changes` and `gate`, unless
a changed file matches a row's `paths`: that row runs. make-lib only narrows: a row never runs less
than on every change to code. Selection goes no finer than the row, since make knows nothing of
packages. `Makefile` is tree-wide ([selection.md](selection.md#inputs)), so a change to it runs every
row.

## Use

A caller, beside its own public-text workflow. The pull request types list `ready_for_review`,
because a draft runs nothing here:

```yaml caller=tests/docs/callers/make-lib.yml
# .github/workflows/test.yml: the make-lib preset.
# What each job does and every setting: birdtable/ci docs/make-lib.md
name: test
on:
  push:
    branches: [main]
  pull_request:
    types: [opened, synchronize, reopened, ready_for_review]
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
  ci:
    uses: birdtable/ci/.github/workflows/make-lib.yml@main
    with:
      targets: >-
        [{"target": "tsan", "runner": "macos-26"},
         {"target": ["test", "coverage", "lint"], "runner": "macos-26", "paths": ["README.md"]},
         {"target": "docs-check", "timeout": 5}]
      osv-lockfiles: Package.resolved
  verdict:
    if: always()
    needs: [ci]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      # A commit of birdtable/ci's main, which Dependabot moves on.
      - uses: birdtable/ci/actions/verdict@077c7642edae75468549a600da9e600842b5730e # main
        with:
          needs: ${{ toJSON(needs) }}
```

Here `tsan` runs alone on one macOS runner. `test`, `coverage` and `lint` run one after another on a
second, so `coverage` reads what `test` left, and they run too when `README.md` alone changes. And
`docs-check` runs on Linux for at most five minutes. With the default `macos-max-parallel` of 2, both
macOS rows run at once.

## Inputs

| Input | Type | Default | Meaning |
|---|---|---|---|
| `targets` | JSON list | `[]` | The repository's make targets, as rows ([targets](#targets)). `[]` runs no target, and only `supply-chain` checks anything. |
| `toolchain` | string | empty | The toolchain to install. Empty, the only value taken today, installs nothing, and the runner's own toolchain is recorded and used ([The toolchain](#the-toolchain)). |
| `osv-lockfiles` | string | empty | The lockfiles OSV-Scanner reads, one path a line, from the repository's root: `[A-Za-z0-9._/-]`, not absolute, with no empty, `.` or `..` part and no leading `-`. Empty scans the whole tree (`--recursive ./`). |
| `macos-max-parallel` | number | `2` | The most macOS runners one run holds at once ([macOS runners](#macos-runners)). A whole number of 1 or more. |
| `leaks-config` | a slash path below the repository's top | `.gitleaks.toml` | The rules file `leaks` reads at the base alone, as go-lib.yml's `secrets-config`, under a name that keeps make-lib's text free of the word its rules refuse ([go-lib.md](go-lib.md#inputs)). A range that changes it is red. |
| `select` | string | `paths` | How `changes` selects: `paths`, or `off` to run every row always ([selection.md](selection.md#the-grains)). |

## Outputs

`changes`' own outputs, passed through ([selection.md](selection.md#outputs)):

| Output | Meaning |
|---|---|
| `skip` | `true` when `changes` found nothing but non-code files in the change. A row whose `paths` a changed file matches runs all the same. |
| `full` | `true` when `changes` ran everything. |
| `reason` | One line per job, runs or left out, and why. A row's `paths` are its whole-tree check, `target-<n>`, `n` its place in `targets` from 1. |

## targets

A JSON list of rows, each `{"target", "timeout", "paths", "runner"}`:

| Field | Meaning |
|---|---|
| `target` | A make target, or an ordered list of them, run one after another on one runner, so what one leaves (coverage's export, say) is there for the next. The first that fails ends the row. Each is a name, `[A-Za-z0-9_][A-Za-z0-9_.-]*`: no leading `-`, no `=`, no space, so make reads it as a target and never as an option or a variable. Required. |
| `timeout` | The job's minutes, a whole number from 1 to 10. 10 when left out. A target that needs longer is split into rows, or belongs in a nightly. |
| `paths` | Globs. The row runs when a changed file matches one, as well as on any change to code: its whole-tree check, `target-<n>` ([selection.md](selection.md#inputs), `whole-tree-checks`). No glob holds a space. |
| `runner` | A GitHub-hosted runner label: `ubuntu-*`, `macos-*` or `windows-*`. `ubuntu-latest` when left out. A self-hosted label is refused: a pull request's code never runs on a machine of the organization's. |

No other field is taken, and the same targets twice on one runner are refused. Each row is one job,
named `make <targets> <runner>`, as `make test coverage lint macos-26`, and that is its check's name.
The job checks the repository out at the commit under test, records the toolchain, then runs `make <target>` from the root for each target in turn (`make-lib/make.sh`),
each in a log group of its own.

A test target is red when its tests do not run: a run of no assertions is red in the repository's own
Makefile, since make sees only its exit.

## The toolchain

Nothing is installed: each target job runs the runner image's own compilers. Its first step after the
checkouts writes what they are into the job summary (`make-lib/record.sh`): the system, make's
version, on macOS the macOS version and the selected Xcode, and the version of each of `swift`,
`clang`, `gcc` and `cc` on `PATH`. When a run turns red because the runner image moved, the summary
says so before a compiler error has to be read. The record is never red.

`toolchain` is the setting a kind of install will take, such as a `swift-version-file`. None is built
yet, so any value but empty is refused. A repository that needs one version of a compiler names the
runner image that holds it, `macos-26` rather than `macos-latest`.

## macOS runners

An organization has few macOS runners (five on the hosted plan). `macos-max-parallel` (default `2`)
is the most macOS runners one run holds at once. The rest wait their turn, and the organization's
other macOS runners stay free for other work.

`strategy.max-parallel` bounds one job, so the plan (`make-lib/plan.sh`) splits the rows by system:
the macOS rows run in `target-macos`, capped at `macos-max-parallel`, and the others in `target`,
uncapped. `target-macos` runs `target`'s steps word for word, with its name, so a row's check name is
the same whichever job runs it. No other job runs on macOS, so one job's cap is the run's, and there is
no chain to build, as go-nightly's is ([go-nightly.md](go-nightly.md#macos-runners)).

## Jobs and when

| Job | When | What it does | Runner |
|---|---|---|---|
| `changes` | the pull request is not a draft | Refuses a setting it cannot take (`make-lib/settings.sh`), reads the diff, and plans the rows that run. | `ubuntu-latest`, 10 minutes |
| `supply-chain` | on every run but a draft's, whatever `changes` answered | OSV-Scanner v2.7.1 (`google/osv-scanner-action` at its commit), over `osv-lockfiles`, or the whole tree when it is empty. Red on a known vulnerability, and on a lockfile it cannot read. | `ubuntu-latest`, 10 minutes |
| `leaks` | on every pull request and push but a draft's, whatever `changes` answered; a `workflow_dispatch` run scans nothing and says so, as it brings no commit of its own | go-lib.yml's leak scan, `go-lib/leaks.sh` at `job.workflow_sha`: the content preset's pinned gitleaks and hatch over the commits the pull request or push brings, by the rules file (`leaks-config`) of the base a pull request goes into, so a pull request cannot loosen its own scan ([go-lib.md](go-lib.md#leaks)). | `ubuntu-latest`, 10 minutes |
| `make <targets> <runner>` (`target`) | a row off macOS runs | The row's targets, in order ([targets](#targets)). | the row's `runner`, its `timeout` |
| `make <targets> <runner>` (`target-macos`) | a macOS row runs | The same, at most `macos-max-parallel` at once. | the row's `runner`, its `timeout` |
| `gate` | always | `actions/verdict` over the four: red unless each is green, or skipped where `changes` ordered it. On a draft, red with a message. | `ubuntu-latest`, 5 minutes |

**A draft runs nothing here.** The standard runs public-text alone on a draft
([SPEC §2](../SPEC.md#2-stages)), so every job is skipped, and `gate` is red, saying so. Marking it
ready runs everything again when the caller's types list `ready_for_review`.

## What it needs from the caller

`permissions: contents: read`, and nothing more. make-lib.yml declares the same, takes no secret, and
no checkout keeps a credential. It runs on `pull_request`, `push` and `workflow_dispatch`, and refuses
any other event, `pull_request_target` above all.

The repository's own make targets run in the target jobs alone. `supply-chain` only reads the
repository. Every job first names the commit make-lib.yml was loaded from (`job.workflow_sha`), and is
red when that is not a commit of birdtable/ci. Each job that runs one of this repository's scripts
checks it out at that commit, so the workflow and its scripts are one version, and moves that
checkout out of the caller's tree before the caller's make runs.

## The workflow's own rules

`make-lib/rules.sh` reads make-lib.yml and is red, naming the rule, unless:

- its first lines point to this page;
- it sets no `concurrency:`, at the top or in a job: the caller's standard block decides
  ([own-ci.md](own-ci.md));
- `permissions` holds `contents: read` alone, at the top and in each job, and it takes no secret;
- each action is pinned at a full commit sha, or is one of this repository's own, at the workflow's
  commit;
- each job's first step names the workflow's commit, and is red when it cannot;
- each checkout sets `persist-credentials: false`; this repository's is at `job.workflow_sha` and is
  moved out of the caller's tree by the next step, and no step reads it where it was;
- `target-macos` holds `target`'s steps, name, runner, minutes, `needs`, `permissions` and
  `defaults` word for word, and reads the `macos` rows where `target` reads the others, capped by
  `max-parallel`;
- a target job's minutes are its row's; every other job runs on `ubuntu-latest`, for 1 to 10 minutes;
- `gate` runs always and needs every other job.

## Failure messages

| Message | Job | What to do |
|---|---|---|
| `the workflow cannot name its own commit: job.workflow_repository is '<repo>' and job.workflow_sha is '<sha>'` | any | make-lib.yml was loaded from somewhere other than birdtable/ci, or GitHub gave no commit. Call `birdtable/ci/.github/workflows/make-lib.yml`. |
| `make-lib.yml runs on pull_request, push and workflow_dispatch, and this run is <event>` | `changes` | Call it from one of those events. |
| `refused: targets is not a JSON list of {"target": name or [names], "timeout": minutes, "paths": [globs], "runner": label} objects` | `changes` | Fix the setting: a row with another field, or with no `target`, is refused too. |
| `refused: targets holds a target that is not a make target's name, [A-Za-z0-9_][A-Za-z0-9_.-]*` | `changes` | Name the target alone: no option, no variable. |
| `refused: targets names a runner that is not a GitHub-hosted label, ubuntu-*, macos-* or windows-*` | `changes` | Name a GitHub-hosted runner. |
| `refused: targets holds a timeout that is not a whole number of minutes from 1 to 10` | `changes` | Split the target, or move it to a nightly. |
| `refused: targets holds paths that are not a list of globs without spaces` | `changes` | Fix the row's `paths`. |
| `refused: targets names the same targets twice on one runner` | `changes` | Drop the second row. |
| `refused: toolchain is '<value>', and make-lib installs no toolchain yet: ...` | `changes` | Leave `toolchain` empty, and name the runner image that holds the toolchain. |
| `refused: macos-max-parallel is '<n>', which is not a whole number of 1 or more` | `changes` | Set 1 or more. |
| `refused: osv-lockfiles holds '<path>', which is not a path from the repository's root of [A-Za-z0-9._/-]` (or `... which has an empty, . or .. part`) | `changes` | Write each lockfile from the repository's root, one a line. |
| any `changes` message ([selection.md](selection.md#failure-messages)) | `changes` | A setting or the domains file is wrong: read the message. |
| OSV-Scanner's table of vulnerabilities | `supply-chain` | A dependency the lockfile pins has a known vulnerability: move it to a fixed version, and read the advisory. |
| a finding of gitleaks, naming the file and the rule | `leaks` | A commit of the range adds what reads as a key or token: take it out in a new commit, and rotate the key, which the push already published if it was a push. |
| `make <targets> <runner>: make <target> exited <n>: its output is in the group above` | target | The target failed: read its group of the log. The row's later targets did not run. |
| `a draft pull request runs public-text alone, and nothing here: ...` | `gate` | Mark the pull request ready for review. |
| `❌ <job> → 🔴 failure` (verdict) | `gate` | Read that job's log. |

## Tests

- `tests/make-lib/` (`bash tests/run.sh make-lib`), standard-test's script tests, runs the scripts on
  settings and stubs it builds. It covers:
  - settings.sh: the whole-tree checks and OSV-Scanner's arguments of a good setting, the defaults,
    and each refusal above;
  - plan.sh: the split by system, the cap, the rows that run on a change to code and on a match of a
    row's `paths` alone, and the jobs it orders skipped;
  - make.sh: the targets in order, the stop at the first that fails, and a name or an empty row it
    refuses;
  - record.sh: the summary's table;
  - rules.sh: make-lib.yml kept, and red on a copy that breaks each rule.

  Each case is red when the line it guards is broken in a copy.
- The canary's `make-lib-workflow` job ([canary.md](canary.md)) calls this head's make-lib.yml on each
  pull request here, with the root `Makefile`'s targets: `make-lib-suite` on Linux, and
  `canary-first` then `canary-second` as one row on `macos-latest` under a cap of one. OSV-Scanner
  reads `tests/make-lib/canary/Package.resolved`.
