# content

`.github/workflows/content.yml` is the `content` preset ([presets.md](presets.md)): the called
workflow for a repository of rules, configuration or documents. It validates rather than tests. It
runs the repository's own validate command over the tree, checks the links of its Markdown, and
scans the commits the run brings for secrets.

```
  changes ─┬─► validate   the caller's prepare script, then its validate command
           ├─► links      lychee, offline, over every tracked Markdown file
           ├─► secrets    hatch secrets and gitleaks over the run's commits
           ├─► extra-check  the repository's own tasks (extra-checks), when it sets any
           └─► js         vitest, Storybook and node --test legs (js), when it sets any
                    │
                    ▼
  gate ──► actions/verdict: red unless each job is green, or skipped where changes ordered it
```

`changes` reads the diff with `select: paths` ([selection.md](selection.md)). A pull request that
touches only non-code files (an image, `CHANGELOG.md`) runs `secrets` alone, beside `changes` and
`gate`: a secret can sit in any file, so selection never skips the scan, and only `secrets-range`
turns it off. Any other pull request runs `validate`, `links` and `secrets` over the whole tree,
each switched off only by its own setting: a content repository's checks read the whole tree in a
minute or two, so there is nothing to select among them.

A Markdown file is a document to `changes`, and documents come before domains. So a pull request
that changes `README.md` runs all three checks, whatever the domains file says. The domains `changes`
finds are an output, for the caller's own jobs: a checker module's tests, say, selected on
`needs.ci.outputs.domains` and joined at the caller's verdict.

## Use

A caller, beside its own public-text workflow. The pull request types list `ready_for_review`,
because a draft runs nothing here:

```yaml caller=tests/docs/callers/content.yml
# .github/workflows/test.yml: the content preset.
# What each job does and every setting: birdtable/ci docs/content.md
name: test
on:
  pull_request:
    types: [ready_for_review, synchronize]
  merge_group:
  push:
    branches: [main]
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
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
permissions:
  contents: read
jobs:
  ci:
    if: ${{ !github.event.repository.private && (github.event_name == 'merge_group' || github.event_name == 'pull_request' && (contains(github.event.pull_request.labels.*.name, 'ci:full') || startsWith(github.head_ref, 'drain-') && github.event.pull_request.draft != true && github.event.action != 'synchronize')) }}
    uses: birdtable/ci/.github/workflows/content.yml@main
    with:
      validate: gragas validate && gragas check
      prepare: .github/ci/prepare.sh
  verdict:
    if: ${{ !github.event.repository.private && always() && github.event_name != 'push' }}
    needs: [ci]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@main
        with:
          needs: ${{ toJSON(needs) }}
```

`.github/ci/prepare.sh` installs the checker `validate` runs: a pinned release, checked against its
sha256 before it is used, put on `PATH` through `GITHUB_PATH`
([presets.md, "A prepare script"](presets.md#how-to-override)). This repository's canary calls
content.yml the same way, with `tests/content/prepare.sh`.

A job of the caller's own reads the call's outputs:

```yaml
  checkers:
    needs: [ci]
    if: contains(fromJSON(needs.ci.outputs.domains), 'checkers')
    runs-on: ubuntu-latest
    steps: ...
```

and the caller's `verdict` then needs `[ci, checkers]`, with `may-skip: '["checkers"]'`.

## Inputs

| Input | Type | Default | Meaning |
|---|---|---|---|
| `validate` | string | required | The repository's validate command, run with `bash -c` from its root. Empty is refused. |
| `validate-minutes` | number | `30` | The minutes the job `validate` may take, and no other job: a whole number from 1 to 90. Anything else is refused in `changes`, and the gate is red. |
| `validate-artifact` | path | empty | A folder `validate` makes, which the job hands out once it has ended green ([validate-artifact](#validate-artifact)). |
| `validate-artifact-name` | string | empty | That artifact's name. Set both or neither. |
| `prepare` | string | empty | A script in the repository, run with `bash` before `validate`, on the same runner. It must be a regular file git tracks, named from the root with `[A-Za-z0-9._/-]` alone and no `.` or `..` part. Empty runs none. |
| `links` | boolean | `true` | Check the relative links and anchors of every tracked Markdown file. A repository that tracks none sets `false`. |
| `secrets-range` | boolean | `true` | Scan the commits the run brings for secrets. |
| `secrets-config` | path | `.gitleaks.toml` | The rules file of the secrets scan, a slash path below the repository's top, read at the base alone ([secrets-config](#secrets-config)). A range that changes it is red, but for [one that changes it alone](#rules-change). |
| `extra-checks` | JSON list | `[]` | The repository's own tasks, each its own job ([extra-checks](#extra-checks)). |
| `js` | JSON object | `{}` | JavaScript legs, each its own job and all off by default ([js](#js)). `{}` runs none, so no current caller changes. |
| `runner` | string | `ubuntu-latest` | The Linux runner, one runs-on label, of every job here: an extra check's legs and the js legs too, with their names unchanged ([Runner and legs at once](#runner-and-legs-at-once)). A label no runner carries leaves the run queued, not red. |
| `max-jobs` | number | `0` | The most extra-check or js legs that run at once; `1` runs them in turn and stops at the first red. `0` is no cap. |
| `fail-fast` | boolean | `false` | `true`: the extra-check and js matrices stop at their first red leg whatever `max-jobs` is. `false`: only `max-jobs: 1` does. |
| `tools-file` | path | empty | A YAML file whose top-level `go` and `node` keys give the versions every extra-check installs ([tools-file](#tools-file)). Not with an entry's `go-version-file` or `node-version-file`. |
| `select` | string | `paths` | How `changes` selects: `paths`, or `off` to run everything always ([selection.md](selection.md#the-grains)). |
| `domains-file` | string | `.github/ci/domains.txt` | The domains file `changes` reads at the base commit: `<domain> <glob>` lines. Without one, any change to a non-code file runs everything. |

## Outputs

`changes`' own outputs, passed through ([selection.md](selection.md#outputs)):

| Output | Meaning |
|---|---|
| `skip` | `true` when only non-code files changed, and nothing ran but `changes`, `secrets` and `gate`. |
| `full` | `true` when `changes` ran everything. |
| `domains` | JSON list of the domains the change reaches, in the domains file's order. |
| `docs` | `true` when a document changed. |
| `reason` | One line per job, runs or left out, and why. |

## Jobs and when

| Job | When | What it does | Runner |
|---|---|---|---|
| `changes` | the pull request is not a draft | Reads the diff, and decides which checks run. | `ubuntu-latest` |
| `validate` | `skip` is false | Checks the repository out at the commit under test, with its whole history; runs `prepare`, then `validate`, then hands out `validate-artifact`'s folder where it is set. `CI_BASE` is the commit the change is read against (a pull request's base, a push's earlier commit, or empty) and `CI_FULL` whether `changes` ran everything; `CI_JOB_ID` is the id of the job's check run. | `ubuntu-latest`, `validate-minutes` (30) |
| `links` | `skip` is false and `links` is true | lychee 0.24.2, `--offline --include-fragments`, over every Markdown file git tracks, each given as `./<path>` after `--`. A web link is not followed; a relative link must name a file that exists, and an anchor a heading or id in it. | `ubuntu-latest`, 10 minutes |
| `secrets` | `secrets-range` is true, on every change, whatever `changes` answered | hatch v0.28.1's `secrets --range` with gitleaks 8.30.1, over what a pull request's commits add to files and over each commit's own text (its message, author and other headers), from its base to its head, or a push's from the earlier commit to the pushed one (the pushed commit alone when no earlier one is named). The rules are the rules file (`secrets-config`, `.gitleaks.toml` by default) of the base the pull request goes into, or gitleaks's own less their allowances by path, with one for a whole Go checksum line (`gitleaks-base.toml`, which `content/tools.sh` writes), when there is no `.gitleaks.toml`. | `ubuntu-latest`, 15 minutes |
| `extra-check <task> ubuntu-latest` | `extra-checks` names a task, and `skip` is false (an entry with `paths`: a changed file matches one, `skip` or not) | The repository at the commit under test, the task runner from `tools.lock`, `prepare`, the entry's `input-artifact` fetched and checked where it has one, then the task, which has the entry's `timeout` in minutes (default 10; at most 10, or 60 in a run started by hand: [extra-checks](#extra-checks)); the job has 10 more for its set-up. | `ubuntu-latest` |
| `js <leg>` | `js` names the leg, `skip` is false, and `changes` switched the leg's check on (a leg of a run that is not narrowed always runs) | The repository at the commit under test with its whole history, the Node the setting's `node-version-file` names and the npm cache restored, by [setup-node-npm](setup-node-npm.md), then the leg ([js](#js)); the job's minutes are the setting's `timeout`. | `ubuntu-latest` |
| `gate` | always | `actions/verdict` over the six: red unless each is green, or skipped where `changes` ordered it. On a draft, red with a message. | `ubuntu-latest`, 5 minutes |

The tools are fetched by `content/tools.sh` at their pins: lychee and gitleaks as release archives
checked against their sha256, and hatch built from its Go module, whose sum is checked first, with
Go 1.27.5 checked against its sha256.

**A draft runs nothing here.** The standard runs public-text alone on a draft
([SPEC §2](../SPEC.md#2-stages)), so `changes` and every check are skipped, and `gate` is red,
saying so. It is never green, so a draft's run cannot stand for the ready pull request's. Marking it
ready runs everything again when the caller's types list `ready_for_review`.

**What secrets reads.** Each file a commit of the range adds or changes, whatever its size, and the text
of each commit itself, a merge's too: its message, its author and its other headers. The same rules read
both. A finding in a commit's text names the rule and the commit, never the value. An allowance on the
rule or on the matched text applies there as in a file. A commit's text has its bare id for a path, so an
allowance by path applies there only when it matches that, as one that covers any name in the root does
(`^[^/]+$`, `.*`). Over all rules, it leaves the commits' texts unread and every range is red: narrow it.
Held to one rule (`[[rules.allowlists]]`, or `targetRules`), it leaves that rule out of the commits' texts
**with no word of it**, and so does a rule's own `path`: write such a path so that no bare commit id
matches. The text of an annotated tag is not read here, as no tag is part of a range; tag-push.yml's scan
reads that of each tag it is about to push ([tag-push.md](tag-push.md)).

**What secrets refuses.** hatch reads `gitleaks:allow` as any other line. It is red on a commit that
holds a NUL byte, past which git shows a reader nothing, on a
`.gitleaksignore` anywhere in what it scans, and on any path holding `gitleaks.toml` but a root
`.gitleaks.toml`. A pull request that changes the rules file, a root `.gitleaks.toml` or the one
`secrets-config` names, is red but when it changes that file [alone, for review](#rules-change). A
repository's first root `.gitleaks.toml` comes in [the same way](#rules-first).

<a id="secrets-config"></a>**secrets-config: a rules file by another name.** A repository that keeps its
rules elsewhere than a root `.gitleaks.toml` names the file, as `hatch leak --secrets-config` names
one: `secrets-config: gate/leaks-plugins.toml`. The named file takes over every guard of the root
file. It is read at the base alone; a range whose commits add, change, delete or rename it, or turn a
folder above it into a link, is red, even when a later commit puts it back, but for the one change
[below](#rules-change). The base must hold it as a regular file under folders that are folders: a link is never followed, and a
named file the base lacks is red, never gitleaks's own rules alone. Its `[extend] useDefault = true`
takes `gitleaks-base.toml`, and what could take rules some other way is refused as for
`.gitleaks.toml` (below). The name is a slash path below the top, of letters, digits, `.`, `_`, `-`
and `/`, with no empty, `.` or `..` part and no leading or trailing `/`; a name holding
`gitleaks.toml`, but the root's, is refused as hatch refuses it. A root `.gitleaks.toml` the range
adds or changes is red when another file is named; a range that only deletes one is not.

<a id="rules-change"></a>**How the rules file changes: alone, and on review.** A range that changes the
rules file, the one `secrets-config` names or a root `.gitleaks.toml` when it names none, and nothing else,
can be green. **The check does not hold such a change: only
review does.** The job cannot see a review, so it is green on a change that loosens the rules as on one that
tightens them, and from the landing on every range is scanned by the new rules. Land one only on a
reviewer's verdict that names the file.

- **Nothing else** is read over every commit: a file added and taken out again is another file. A merge
  counts for the paths where it differs from every parent, so merging in the base brings none; a merge that
  takes a file back to an older copy changes it.
- The file is changed in place, and is a regular file at every commit: added, deleted, renamed or made a
  link, it is red, but for [the first root `.gitleaks.toml`](#rules-first).
- The range is scanned by the rules it replaces. The push that lands it brings the same commits, so it is
  scanned by the rules at the commit the branch was at, and is red when the push names none or does not
  follow it. Land the change by itself: a push that brings another file too is red.
- The new rules are read as the branch holds them, so they must be those that land: when the base changed the
  file too since the branch left it, the range is red until the branch merges the base in. Land a rules change
  on a branch that is up to date.
- New rules that the next scan could not read, by the limits below or as gitleaks cannot load them, are red
  here, since they would leave every later range red.
- A green job says so in a warning, `the secrets rules change here, in <path>, ...`, and in its summary with
  the file's diff, shown only once the scan is green. A control character or a letter past ASCII in the
  diff is spelled out (`^M`, `M-b`), so nothing in it is hidden; a diff over 500000 bytes is cut, and says so.

<a id="rules-first"></a>**The first `.gitleaks.toml`.** Where the base holds no root `.gitleaks.toml` and
`secrets-config` names no other file, a range that adds it and nothing else can be green, on the same terms: a
reviewer's verdict that names the file, no other path in any commit, and rules the next scan can read. Every
commit of the range holds the file, so add it in the first one. The range is scanned by gitleaks's own rules,
as every range there was until then, never by the file it adds. A file `secrets-config` names is not added this
way: land it first, under its name, and then name it.

go-lib.yml's `leaks` and make-lib.yml's `leaks` do the same. tag-push.yml's scan does not: no reviewer
reads a tag there, so a tag whose commits change the rules file is red.

<a id="rules-unreadable"></a>**When the base's own rules cannot be read.** Every range is then red, and so is
the one that would put the rules right, as it is scanned by the rules it replaces. For go-lib.yml and
content.yml, the way out is two pull requests, each on a reviewer's verdict:

1. One puts the rules file right, and sets `secrets-range: false` in the workflow that calls. The scan does
   not run on it, so it holds nothing else, and its reviewer reads every line of it.
2. The next takes `secrets-range: false` out again. It is scanned by the rules put right. Land no other pull
   request between the two.

make-lib.yml has no such setting: there an administrator lands the first over the red job.

**The settings are named on every run.** A call that sets `secrets-range: false`, or a rules file other than
`.gitleaks.toml`, is named by the caller's own verdict in a warning and in its summary
([own-ci.md](own-ci.md#the-secrets-scans-settings)).

**No allowance by path but the repository's own, and one for a Go checksum line.** gitleaks's own rules skip some paths unread:
images, documents and binaries by extension, `go.mod` and `go.sum`, lockfiles, `vendor/` and
`node_modules/`. A secret there is as public as anywhere else, so the scan's defaults are
`gitleaks-base.toml`, which `content/tools.sh` writes beside the tools it fetches: gitleaks's own
`config/gitleaks.toml` at the pinned version, refused unless its sha256 is the pinned one, with every
allowance by path taken out by `content/gitleaks-base.awk`, [one](#gosum) put in, and nothing else changed. It is fetched, not
kept here, as its own patterns read as secrets to a scan of this repository's text. They are the
rules with no `.gitleaks.toml`, and a
`.gitleaks.toml`'s `[extend] useDefault = true` takes them in place of gitleaks's own. A real
`go.sum` passes by that one allowance, and a real npm lockfile on its lines alone; any other false positive is answered by an allowance on
the rule or on the matched text, in the repository's `.gitleaks.toml`. An allowance by path that file
names itself still applies. Any other way to take rules in is refused, as hatch refuses a rules file
in the tree: outside comment lines, an `[extend]` table holding anything but `useDefault = true` or
`false`, the word `extend` on any line but one that is exactly `[extend]`, and `\u`, `\U` or `\x`.

<a id="gosum"></a>**A whole Go checksum line in a Go checksum file is no key.** A module path that holds a word such as
`auth` or `api` puts that word and the checksum on one line, which the rule `generic-api-key` reads as a key
and its value. `content/gosum-allowance.toml` is the one allowance put in for it, on that rule alone, and
both must hold: the file is a `go.sum` or `go.work.sum` in any folder, or `tools/<name>.sum`, and the line is
one whole checksum line, `<module> <version> h1:<checksum>`, with nothing before or after it. These are still
red: a key on a line of its own in a `go.sum`, or on a checksum's line; one in the module or the version, as
`name=value`; a checksum line in any other file, or in a commit's message; and another rule's secret in a
`go.sum`. Not seen: a value written in the checksum's own place in the checksum's own form, which no rule can
tell from a checksum. End the file with a newline, as `go` does: a last line without one can be red. A
`.gitleaks.toml` with `useDefault = true` has the allowance too, beside its own; one without it has only
what it names itself.

## What it needs from the caller

`permissions: contents: read`, and nothing more. content.yml declares the same, takes no secret, and
no checkout keeps a credential. It runs on `pull_request`, `push` and `workflow_dispatch`, and refuses any other event,
`pull_request_target` above all.

The caller's `prepare` and `validate` run in the `validate` job alone. `links` and `secrets` only read
the repository: they run nothing from it. Every job first names the commit content.yml was loaded
from (`job.workflow_sha`), and is red when that is not a commit of birdtable/ci. Each job that runs
one of this repository's scripts checks it out at that commit, so the workflow and its scripts are
one version. Each moves that checkout out of the caller's tree before the caller's script runs.

## extra-checks

The setting is go-lib.yml's ([go-lib.md](go-lib.md#extra-checks)): a JSON list of task names and
`{"task", "timeout", "paths"}` objects, each task its own job, red unless green, read by `gate`. A content run
has one system, so an entry names no other than `ubuntu-latest`. The task runner is the `task` line of the
repository's own `tools.lock`, the file setup-go-lib reads, so there is one pin: a release binary,
`task linux amd64 <sha256> <https url>`, checked against its sha256 before it is opened. There is no Go here,
so a line that builds `task` from source is refused. `prepare` runs first, as for `validate`. The task
reads `CI_FULL`, `CI_JOB_DEADLINE` and the other variables of [go-lib.md](go-lib.md#variables-each-job-hands-to-the-repositorys-task).

An entry's `timeout` is a whole number of minutes, 10 when it names none. The most is 10, since a pull request
waits for its run, and 60 in a run started by hand (the caller's event is `workflow_dispatch`), which keeps none
waiting. The check is made on every run, so a call that runs on a pull request or a push too cannot hold a
`timeout` over 10 for those runs: they are refused.

An entry may also name its toolchain, which the job installs before `prepare` and the task, so the
repository's own steps install nothing: `go-version-file` (a go.mod: `actions/setup-go` at birdtable/ci's
pinned commit, no cache, and `GOTOOLCHAIN=local`, so the version the file names is the one that runs) and
`node-version-file` (a file such as `.node-version`: `actions/setup-node`, no package-manager cache). Each is
a path from the repository's root of `[A-Za-z0-9._/-]`, not absolute, with no `.` or `..` part, naming a
regular file git tracks at the commit under test. go-lib.yml refuses both fields: its Go is pinned already.

```json
[{"task": "checkers", "go-version-file": "checkers/go-analyzers/go.mod"},
 {"task": "checkers-node", "node-version-file": ".node-version"}]
```

### artifact

An entry's `artifact` names a folder its script makes, from the repository's root, and the job uploads it
once the script has ended green, for 7 days. Without the field nothing is uploaded.

```json
[{"run": ".github/ci/bundle.sh", "artifact": "dist/bundle"}]
```

- **The path** is of `[A-Za-z0-9._/-]`, with no leading `/` or `-`, no trailing `/` and no `.`, `..` or
  `.git` part. `changes` refuses any other before a job runs.
- **The folder** is read again after the script. The job is red, and uploads nothing, when the folder is
  missing or holds no file, when it really lies outside the checkout or in `.git`, and when it holds a link
  that leads out of it or to nothing, anything named `.git`, or anything that is not a file, a folder or a
  link. A link that stays inside is uploaded as the file it names. A hidden file is uploaded.
- **The name** is `extra-<task>-ubuntu-latest`, where `<task>` is the task's name or the script's path, and
  each character outside `[A-Za-z0-9._-]` is written `-`: the entry above gives
  `extra-.github-ci-bundle.sh-ubuntu-latest`. Two entries that come to one name are refused. A re-run
  replaces the artifact. Two calls of content.yml in one run share the run's names, so give a task an
  artifact in one of them alone: in both, the later upload replaces the earlier.

**In a public repository the artifact is public.** Anyone who can read the run can fetch it for those 7 days,
and no leak scan reads it: put nothing in the folder that the repository itself may not show.

**A release takes it only from a run it can trust.** The same job runs on a pull request, where the script is
the pull request's own, and the test caller runs nothing on a push to the default branch. So a release's
artifact has a caller of its own, run by hand and beside the test caller, that names the one script:

```yaml caller=tests/docs/callers/content-artifact.yml
name: bundle
on:
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('bundle-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('bundle-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('bundle-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('bundle-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('bundle-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('bundle-ci-full-{0}', github.ref)
    || format('bundle-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
jobs:
  bundle:
    uses: birdtable/ci/.github/workflows/content.yml@main
    with:
      validate: "true"
      links: false
      extra-checks: '[{"run": ".github/ci/bundle.sh", "artifact": "dist/bundle"}]'
```

Start it on the default branch, or on the tag, with `gh workflow run bundle.yml --ref <branch or tag>`. It
takes no input: a run is of the tip of the ref it is started on. Before a release takes the artifact, its
script checks four things of the run, and then the sha256 of what it fetched:

- its workflow file (`path`) is this one;
- its `event` is `workflow_dispatch`;
- its `head_branch` is the default branch, or the tag;
- its `head_sha` is the commit being released.

When the default branch has moved on, release its new tip, or start the run on the tag. own-ci accepts this
file as it stands, and not with an input, an `if:`, a `name:` or a job of another kind added
([own-ci.md](own-ci.md#the-test-caller)).

go-lib.yml and go-nightly.yml refuse the field.

### validate-artifact

The inputs `validate-artifact` and `validate-artifact-name` hand out a folder of the job `validate`, as
an entry's `artifact` does for an extra check. Set both or neither.

- **The folder** is a path under the same rules as `artifact`'s, is read again after a green `validate`
  in the same way, and is uploaded for 7 days, hidden files too.
- **The name** is 1 to 200 of `[A-Za-z0-9._-]`, the first a letter, a digit or `_`. A re-run replaces the
  artifact. A name that an entry's `artifact` of the same call comes to is refused.
- `changes` refuses one input alone, another folder or another name before a job runs.

### input-artifact

An entry's `input-artifact` and `input-sha256` give its script one file of an artifact of the same run:

- `input-artifact` is the artifact's name, as above;
- `input-sha256` is the sha256 of the artifact's one file, 64 lowercase hex digits.

The script gets the file's path in `CI_INPUT_FILE`. The file lies in a new folder below `RUNNER_TEMP`,
outside the checkout, under the name the artifact gives it. It is downloaded after `prepare` and checked
right before the script, with no other step between.

- **Both or neither.** One alone is refused, and so is an empty value, another name or another digest, in
  `changes`, before a job runs. An entry that takes a file is its task's only entry.
- **The artifact** holds exactly one plain file, no folder and no link, of at most 100 MiB (104857600
  bytes), whose sha256 is `input-sha256`. Anything else, and no such artifact, is red before the script.
  `content/artifact-fetched.sh` makes these checks; with `--print-sha256`, which
  [proof-join.yml](proof-join.md) alone passes, for the file it joined, it holds the file to no digest and gives
  the one it found.
- **It comes from an earlier job of the caller's.** `validate` and the extra checks of one call run side
  by side, so a call cannot take its own `validate-artifact`: the job that takes it `needs` the one that
  hands it out. Where that job's `validate` was skipped there is no artifact: a check that wants it is
  red. A digest that a skipped job left empty is refused like any other.
- go-lib.yml and go-nightly.yml refuse the fields.

**In a public repository an artifact is public**: anyone who can read the run can fetch it for as long as
it is kept, and no leak scan reads it.

## run and tools-file

An entry names a script in place of a task: `{"run": "bin/check.sh", "paths": [...], "timeout": 5}`. `run` and `task` are exclusive. The path is written from the repository's root, as the toolchain files are (no `.` or `..` part, no leading `/` or `-`, no space, so no arguments and no inline shell), and the file must be tracked with the executable bit; the job runs it as `./<path>` and the task runner is not installed for it. The job is named by the path.

### tools-file

`tools-file: tools.yaml` reads the versions from the repository's own YAML file: its top-level `go:` and `node:` keys, each a plain version (`1.27.4`, `24.23.0`, quoted or not). Every extra-check then installs both, Go with `GOTOOLCHAIN=local`, so a repository keeps each tool version in one file. A key the file lacks, or one that holds no version, is red, with no default. It is refused with an entry's `go-version-file` or `node-version-file`.

## js

`js` is one JSON object, `{}` by default, which runs nothing. A repository that holds a JavaScript or
TypeScript app names the legs it wants, and each is its own job, selected by `changes` like an
extra-check with `paths`:

```json
{"node-version-file": ".node-version", "dir": "frontend", "vitest": "whole",
 "storybook": {"command": "npx vitest run --project storybook", "playwright": true,
  "paths": ["frontend/src/**/*.stories.*", "frontend/src/shared/**"]},
 "node-test": ["tools", "endpoint"], "static": {"biome": "npx biome ci .", "tsc": "npx tsc --noEmit"}, "timeout": 15}
```

| Key | Meaning |
|---|---|
| `node-version-file` | Required. A tracked file whose first line is a Node version, written from the repository's root as the extra-checks toolchain files are ([extra-checks](#extra-checks)). |
| `dir` | The folder of the app's `package.json` and `package-lock.json`, default `.`. Every leg but `node-test` runs there. |
| `vitest` | `true` adds the `vitest` leg: `npm ci` from the lockfile, then `vitest run --passWithNoTests --changed <base>`, so vitest runs the tests related to the change. `"whole"` runs every test, and so does a run where `changes` ran everything (`full`) or that names no base commit. It is selected when a file under `dir` changed. |
| `storybook` | `{"paths": [globs], "command": "npm run build-storybook", "playwright": false}` adds the `storybook` leg: `npm ci`, then the command. `playwright: true` installs Chromium's system packages ([playwright-system-packages](playwright-system-packages.md): two tries, each cut after 150 s) and then Playwright's headless Chromium shell (`--only-shell`, cut after 120 s where the runner has `timeout`) first, and caches the browsers: the command is then the caller's `@storybook/addon-vitest` run. It runs only when a file matching one of `paths` (a story, a shared part, the styles) changed, or the run is not narrowed. `paths` is required; the command is optional. |
| `node-test` | A list of directories, each its own `node-test <dir>` leg: `node --test` in it (after `npm ci` when it holds a `package-lock.json`). It is selected when a file under the directory changed. |
| `static` | An object of name to command, each its own `static <name>` leg: `npm ci`, then the caller's command with `bash -c`, such as `npx biome ci .`, `npx tsc --noEmit`, `npx knip`, `npm audit --audit-level=high` or a licence check. A name is `[a-z0-9-]`. It is selected when a file under `dir` changed. |
| `timeout` | Minutes of each leg, a whole number from 1 to 30, default 15. |

How it is selected. `content/js.sh` turns the setting into whole-tree check lines for `changes`
(`extra-check:js:vitest <dir>/**`, `extra-check:js:storybook <path>`,
`extra-check:js:node-test:<dir> <dir>/**`), which place no file ([selection.md](selection.md#inputs));
`content/plan.sh` reads the `checks` it answers and writes the legs that run as the `js` matrix. A
leg `changes` left out is skipped, which the gate allows; a run where only non-code files changed
runs no leg. An extra-check whose task is named `js:vitest`, `js:storybook` or `js:node-test:<dir>`
would share a name with a leg, so do not name one so.

Every leg installs from the lockfile with `npm ci`, with the npm cache (npm's own folder, `npm config get cache`, by [setup-node-npm](setup-node-npm.md), and the Playwright browsers, `~/.cache/ms-playwright`, for a Storybook leg that sets `playwright`) restored on every run and saved on a push to the repository's default branch alone, so a
pull request never writes it. A leg runs the caller's own scripts on the caller's checkout, as
`validate` does, with the job's `contents: read` and no secret. Goldens, end-to-end runs with a
system Chrome, packaging and any other leg that needs a particular machine are not legs here: they
stay on the caller's own machine.

Each leg writes the minutes it took, passed or failed, to its job summary, and a failed leg uploads its output as the artifact `js-log-<n>`, kept three days. The workflow runs on `pull_request`, `push` and `workflow_dispatch`: on a dispatch `changes` runs everything, and the secrets scan reads the commit dispatched ([private-callers.md](private-callers.md)).

## Runner and legs at once

`runner` and `max-jobs` are go-lib.yml's settings of the same names ([go-lib.md](go-lib.md#runner-and-legs-at-once)):
`runner` names the one Linux runner every job runs on, and `max-jobs` is the extra-check and js matrices'
`max-parallel`, with `fail-fast` at `1`. In `changes`, content/runner.sh refuses a `max-jobs` that is not a whole number from 0 to 256
before a matrix reads it. `changes` itself runs on `runner`, so a label no runner carries (a typo, a list, an expression) is never red:
the run stays queued until GitHub drops it. Cancel it and fix the label. A public repository names GitHub-hosted labels only, as in
go-lib.yml. With neither set a run is as before.

## Failure messages

| Message | Job | What to do |
|---|---|---|
| `content: refused: js ...` (not a JSON object, a key it does not take, a value of the wrong type, no leg, no `node-version-file`, a `dir` or `node-test` entry that is not a path from the root, a directory twice, `storybook` without `paths`, a `timeout` outside 1 to 30) | `changes` | Fix the setting: read the message. |
| `content: js <leg>: <dir> holds no package.json and package-lock.json ...` · `content: js <leg>: <dir>, is not a directory of the repository` | `js` | `npm ci` installs from a lockfile: commit it, or fix `dir`. |
| `validate-minutes is '<value>', which is not a whole number from 1 to 90` | `changes` | Set a whole number from 1 to 90, or leave the input out for 30. |
| `the workflow cannot name its own commit: job.workflow_repository is '<repo>' and job.workflow_sha is '<sha>'` | any | content.yml was loaded from somewhere other than birdtable/ci, or GitHub gave no commit. Call `birdtable/ci/.github/workflows/content.yml`. |
| `content.yml runs on pull_request, push and workflow_dispatch, and this run is <event>` | `changes` | Call it from a `pull_request`, `push` or `workflow_dispatch` workflow. |
| `content: refused: extra-checks ...` (the messages of go-lib.yml's setting, with `names a system that content.yml (ubuntu-latest alone) does not list`) | `changes` | Fix the setting: read the message. On a pull request or a push, a `timeout` over 10 is refused: split the check, or run it by hand. |
| `task.sh: no tools.lock: ...`, `... has no task line: ...`, `... builds task from source, which needs Go: ...` (a build line with no release binary for linux amd64), `... has no task line for linux amd64 ...` | `extra-check` | Pin `task linux amd64 <sha256> <url>` in `tools.lock`. |
| `tools.lock:<n>: task for linux/amd64 is sha256 <got>, and the lock says <want>` | `extra-check` | The download is not the pin: take the sha256 from the release's checksums. |
| `content: go-version-file, <path>, is not a regular file git tracks in the repository` (also `node-version-file`; `... in the checkout`; `... has no go line naming a version`; `... holds no version on its first line`) | `extra-check` | Commit the file, or fix the path; a go.mod needs a `go` line, a node file a version first. |
| `content: refused: extra-checks holds a go-version-file or node-version-file that is not a path ...` | `changes` | Write it from the repository's root, with no `.` or `..` part. |
| `content: refused: extra-checks holds an entry with both task and run` · `... holds a run that is not a path ...` · `extra-checks holds run, which only content.yml takes` | `changes` | Name the check one way; write run as a path from the root; go-lib.yml takes tasks alone. |
| `content: refused: tools-file, <path>, is not a path ...` · `tools-file is set, and extra-checks holds go-version-file or node-version-file` | `changes` | Write the path from the root; name the versions one way. |
| `content: refused: extra-checks holds an artifact, <value>, that is not a folder's path ...` · `extra-checks holds two entries whose artifact would have one name, <name>: ...` | `changes` | Write the path from the root ([artifact](#artifact)); rename a task or a script. |
| `content: extra-check <task> ubuntu-latest: the artifact folder, <path>, ...: nothing is uploaded` | `extra-check` | The script left no such folder or no file in it, or something in it leads elsewhere: the line says which ([artifact](#artifact)). |
| `content: validate: the artifact folder, <path>, ...: nothing is uploaded` | `validate` | As above, for `validate-artifact`. |
| `content: refused: validate-artifact and validate-artifact-name are set together or not at all` · `... validate-artifact is not a folder's path ...` · `... validate-artifact-name is not a plain artifact name ...` · `... would have one name, <name>: ...` | `changes` | Set both inputs as [validate-artifact](#validate-artifact) says, with a name no extra check's artifact has. |
| `content: refused: extra-checks holds an entry with one of input-artifact and input-sha256 alone` · `... holds an input-artifact, <value>, that is not a plain artifact name ...` · `... holds an input-sha256, <value>, that is not a sha256 ...` · `extra-checks holds input-artifact or input-sha256, which only content.yml takes` | `changes` | Give the entry both fields ([input-artifact](#input-artifact)). An empty value is most often the output of a job that was skipped. |
| the download step's own error, naming the artifact | `extra-check` | No artifact of that name is in the run: the job that hands it out did not run, or names it otherwise. |
| `artifact: extra-check <task> ubuntu-latest: the fetched artifact ...` (is not there, holds another number of entries than one, a link, not a plain file, over the limit, with another sha256) | `extra-check` | The artifact is not the one file `input-sha256` names: read the line ([input-artifact](#input-artifact)). |
| `content: run, <path>, is not an executable file` · `content: tools-file, <path>, has no top-level go key holding a version` (also `node`) | `extra-check` | Track the script with the executable bit; give the file both keys. |
| `extra-checks holds go-version-file or node-version-file, which only content.yml takes` | `changes` | go-lib.yml pins its Go: drop the field. |
| `extra-check <task> ubuntu-latest: task <task> failed: its output is above` | `extra-check` | The task failed: read its output. |
| any `changes` message ([selection.md](selection.md#failure-messages)) | `changes` | A setting or the domains file is wrong: read the message. |
| `the prepare setting holds a character outside [A-Za-z0-9._/-]: ...`, `... is an absolute path: ...`, `... holds a . or .. part: ...` | `validate` | Name the script from the repository's root, as `.github/ci/prepare.sh`. |
| `the prepare setting, <path>, is not a file git tracks in the repository` | `validate` | Commit the script, or fix the path. A folder or a link is refused too. |
| `the prepare setting, <path>, is not a regular file in the checkout` | `validate` | The path is tracked as something other than a file: make it a file. |
| `the validate setting is empty: name the command that validates the repository` | `changes` | Set `validate`. |
| the validate command's own output | `validate` | The repository does not validate: read the log. |
| `the repository tracks no Markdown file, so there is nothing to check: set links: false` | `links` | Set `links: false`, or track a Markdown file. |
| lychee's `File not found` or `Cannot find fragment`, with the file and link | `links` | Fix the link, or the heading it points at. |
| `secrets runs on pull_request and push, and this run is '<event>'` | `secrets` | As for `changes`. |
| `the pull request's base is not a full commit sha`, `... head ...`, `the pushed commit ...` | `secrets` | The event carries no commit to scan from. Re-run; if it stays, report it. |
| `<sha> is not a commit in the clone` | `secrets` | The range's end is not in the history. Re-run; a force push can cause it. |
| `hatch secrets: red: gitleaks exited 1: it found a secret: <n> finding(s), named by rule and place, ...` | `secrets` | A commit of the range adds a secret. Removing it in a later commit does not clear the range: revoke the secret, and open the change again from a branch no commit of which holds it. |
| `hatch secrets: red: gitleaks exited 1: it found a secret: <n> finding(s), named by rule and object, ...: rule <rule> in commit <sha>` | `secrets` | That commit's message or another of its headers holds a secret. Revoke it, and open the change again from a branch with the message written anew: a later commit does not clear the range. For a false positive, reword the message, or allow the matched text in the rules file. |
| `hatch secrets: red: commit <sha> holds a NUL byte, ...` | `secrets` | Write that commit again without it. |
| `hatch secrets: red: gitleaks did not read all of the commit and tag objects, ...` · `gitleaks did not read commit <sha>, ...` | `secrets` | Most often an allowance by path in the rules file covers any name in the root: narrow it to the paths it is for. |
| `<sha> adds or changes a root .gitleaks.toml, and the rules here are <path>: ...` | `secrets` | The rules file is the one `secrets-config` names. Take the root file out of every commit of the range. |
| `hatch secrets: red: "<path>" holds gitleaks.toml, ...` or `... is a .gitleaksignore ...` | `secrets` | Rename or delete the file. |
| `hatch secrets: red: gitleaks exited 1 over the pushed .gitleaks.toml: it found a secret in it, ...: rule <rule> at .gitleaks.toml:<line>` | `secrets` | The changed rules file itself holds text the rules it replaces find. Revoke a real secret, and open the change again from a branch no commit of which holds it. |
| `the commits of <range> change the rules file <path>, ...` | `secrets` | The range changes the rules file, and the rest of the line says what else is wrong. Change it in place, in a pull request that changes no other file in any commit, and land it on review ([how](#rules-change)). |
| `the commits of <range> change the rules file <path>, ..., and the base changed it too since this branch left it, ...` | `secrets` | The rules this branch holds are not those that would land. Merge the base in, and push. |
| `gitleaks cannot load the rules file <path> at <sha>, ...` | `secrets` | The new rules are no TOML, or hold a pattern gitleaks cannot compile: its error is the line above. |
| a warning, `the secrets rules change here, in <path>, ...` | `secrets` | Nothing is wrong with the scan. The range changes the rules file alone: land it only on a reviewer's verdict that names the file. |
| `secrets-config '<path>' ...`, `secrets-config is empty: ...` | `secrets` | The caller's `secrets-config` is no slash path below the top: name the file from the root, or leave the setting out for `.gitleaks.toml`. |
| `the rules file <path> is not at <sha>: ...`, `... is no regular file at <sha> ...`, `... is under <folder>, which <sha> holds as no folder ...` | `secrets` | The base has no regular file at the name `secrets-config` gives, or reaches it through a link. Land the rules file first, as a regular file, and then name it by `secrets-config`. |
| `the rules file <path> at <sha> is refused, line <n>: ...` | `secrets` | The base's rules take rules some way other than `[extend] useDefault = true`: see "No allowance by path but the repository's own, and one for a Go checksum line" above. Reword the line. When `<sha>` is the range's head, that is the fix; when it is the base, no pull request can pass here until that line is gone from the base ([the way out](#rules-unreadable)). |
| a finding in an image, a lockfile, `vendor/` or `node_modules/` | `secrets` | gitleaks's own rules skipped that path; this scan does not, but for [a whole Go checksum line](#gosum) in a Go checksum file. Revoke a real secret. For a false positive, add an allowance on the rule or the matched text to `.gitleaks.toml`, not a path. |
| `tools.sh: ...` | `links`, `secrets` | A download did not match its pin, or failed: re-run, and if it stays, report it. Never move a pin to make it pass. |
| `a draft pull request runs public-text alone, and nothing here: ...` | `gate` | Mark the pull request ready for review. |
| `❌ <job> → 🔴 failure` (verdict) | `gate` | Read that job's log. |

## Tests

- `tests/content/lib.sh` (`bash tests/run.sh content`), standard-test's `content` job, runs the scripts
  with the real tools at their pins on repositories it builds. It covers:
  - prepare's refusals, and a script that runs, and one that fails;
  - the artifact fields' refusals, and what `artifact-fetched.sh` takes and refuses;
  - links green, a missing file, a missing anchor, a file named like an option, an untracked file left
    unread, and no Markdown at all;
  - secrets green, and red on a token it plants at run time. The token is caught in a pull request,
    in a push, and in a push with no earlier commit; and, in a pull request or a push of several
    commits, after a later commit removes it. The scan uses the base's rules and not gitleaks's
    alone, and is red on a `.gitleaks.toml` added or changed, but alone and for review, as the named file
    below. The first one is scanned by gitleaks's own rules and not by itself, and is red with a token in it or in
    its commit's message, beside another path in any commit, deleted again, as a link or a folder, under
    another name, and when a read of the base fails. With `secrets-config`, the named
    file's rule and allowance apply and a token beside allowed text is red; a change to it, a change put
    back, a deletion, a folder above it turned into a link and the file added are red; a named file the
    base lacks, a link at the base (the file, a folder above it, a root `.gitleaks.toml`), and every bad
    name are refused; a root `.gitleaks.toml` added beside it is red, by a merge commit alone too, and one deleted is not. A
    change to the named file alone is green with its warning and its diff, in a pull request, in the push
    that lands it and in a push of a merge commit, and red with another file in any commit, with a secret
    in it, with rules the next scan could not read, with two merge bases, with a base that changed the file
    too until it is merged in, and in tag-push's scan. A token in an annotated tag's own text is red in
    tag-push's scan and not shown, on a commit main holds or not, and in a tag it names. A
    token in a commit's message and in a merge commit's is red, named by its commit and not shown, and the
    same history with clean messages is green; a token in a file past hatch's size cap is red. A token in a change to
    `CHANGELOG.md` alone is caught. An event it does not take, a short sha and a commit not in the
    clone are refused;
  - a whole Go checksum line green in each Go checksum file, with no rules file at the base, with one that
    takes the defaults, and with one that has its own allowance on the same rule; and red, each by its rule and
    line: a key beside, before, after or inside a checksum line, another rule's secret there, and the same
    checksum lines in a file of another name and in a commit's message;
  - `gitleaks-base.toml` holding each of gitleaks's own rules, no line they do not but that one allowance, and
    no other allowance by path; each guard red on a second one, on that one with its condition gone, with one more
    path, and under another rule; the allowance's two expressions the same as public-text's; and no rules
    written when the rule it goes under is not there exactly once;
  - plan.sh ordering `secrets` when `changes` says skip, and leaving it out only by `secrets-range`;
  - tools.sh refusing a pin it cannot match: lychee's archive by its sha256, and hatch's module by
    its sum, with nothing unpacked or built;
  - gitleaks's version in tools.sh being the one `tools/gitleaks.mod` and `tools/gitleaks.sum` pin, which
    `hatch leak` builds at a push of this repository: another version, none, or a `replace` is red.
- The canary's `content-workflow` job ([canary.md](canary.md)) calls this head's content.yml on each
  pull request here, with `tests/content/prepare.sh` installing gragas v0.1.0 and `gragas version` as
  its validate, and checks this repository's Markdown. Its secret scan is off, since hatch refuses a
  range that touches public-text's `gitleaks*.toml` files.
