# tree-proof

`actions/tree-proof` finds the run that proves a commit's tree, so that a release can use that proof
instead of testing again. It is the lookup of the standard's `release-proof` job (SPEC.md, section
8). The run must be a green whole-tree run, from the repository's own runs of the caller's workflow
files: by default a batch, a push to main, the nightly or a merge queue's run. The tree must be the
tag's own. It answers in named outputs and is red when no run proves the tree. It reads GitHub's API
alone: nothing is checked out, and nothing is written.

```
  sha ──► the commit's tree                   (GitHub, git/commits)
            │
            ▼  tag-sha's tree the same?        (GitHub, tag-sha's commit, when it is another)
            │
            ▼  sha's own runs of each workflow file, by head_sha; then the green runs of every
            │  commit, newest first, 100 a page (GitHub's status-filtered listing can leave a
            │  green run out for good, so sha's own runs are asked for by their head first)
            ▼  each run whose head commit has the tree:
               this repository's run, of its own code (no fork), of a workflow-paths file, green?
               a batch, a push to main, a schedule on main, a merge queue's run for main, a
               pull request's (label) or a dispatch (dispatch), and in proof-sources?
               a dispatch: the repository private, the run of the tag's own commit, started by a
               person with write access?   (GitHub, the repository; each person's access)
               holds proved-tree-<tree>?            (GitHub, the run's artifacts)
               every job green or skipped?          (GitHub, the run's jobs)
                                       │
                 the first run that passes all ──► proved=true, green
                 none, after `pages` pages ──► proved=false, red, each refused run named
```

A run proves a tree only when it tested that whole tree and every one of its jobs was green. The
artifact `proved-tree-<tree>` is uploaded only then, by the caller's required job: the call's
`gate` job sets its `proof-tree` output when `changes` answered everything and the run is a proof
source, and the required job uploads the artifact once every job it needs, the caller's own
included, is green. Every whole-tree run the standard makes uploads it: a batch, a push to main that
runs the tests, the nightly and a merge queue's run. A `ci:full` pull request's run uploads it only
when the caller sets `proof-from-label: true`. So the artifact is the proof, and tree-proof accepts
no run without it. The event only narrows where tree-proof looks. A pull request's run of a
selection, a push that ran only the cache write, and a dispatch are never proof.

`<tree>` is the 40-hex tree id (`git rev-parse <sha>^{tree}`), so any commit with that tree is
proven, such as a batch's head and the main commit it became. A pull request's run tests the merge
with main, and its proof names the tree of that merge. The artifact's name must be the sha's own
tree, so a batch that was behind main proves nothing about the sha.

The proof must be the tag's. `sha` may name another commit than the tag's (`tag-sha`), but its tree
must be the tag's tree, so a tag on an untested commit is never proven by passing a tested commit as
`sha`. Two commits of one tree are one tree, so that is proven.

It is red on:

- a `sha` or `tag-sha` that is not 40 lower-case hex digits, a `workflow-paths` that is not a JSON
  list of files under `.github/workflows/`, a `proof-sources` value other than `batch`, `push`,
  `nightly`, `merge_group`, `label` and `dispatch`, a `batch-branch` with characters a branch glob here does
  not take, and `pages` outside 1 to 10;
- a `sha` whose tree is not `tag-sha`'s;
- `proof-sources` naming `dispatch` in a public repository, or in one GitHub does not say is private;
- a commit the repository does not have, a workflow file it does not have, and any error from
  GitHub's API: a refused question is red, never green;
- no run that proves the tree among the runs read. Each run of the tree that was not taken is named
  in the log, with the reason.

## Use

```yaml caller=tests/docs/callers/tree-proof.yml
on:
  push:
    tags: ['v*']

permissions:
  contents: read

jobs:
  release:
    runs-on: ubuntu-latest
    timeout-minutes: 15
    permissions:
      contents: read
      actions: read
    steps:
      - uses: birdtable/ci/actions/validate-sha@main
        with:
          sha: ${{ github.sha }}
      - id: proof
        uses: birdtable/ci/actions/tree-proof@main
        with:
          workflow-paths: '[".github/workflows/test.yml"]'
          batch-branch: drain-*
      # ... the release's own checks, reading steps.proof.outputs.proof-run ...
```

validate-sha refuses a commit that is not on main before tree-proof looks for its proof. `sha` and
`tag-sha` both default to the tag's commit, `github.sha`. A tag never runs a test: when there is no
proof, the job is red, and the remedy is a whole-tree run of that tree (the night's run re-run, or a push to
main), then the tag's job re-run. A release that reads `proved` itself marks the step
`continue-on-error: true`. The outputs are written on every path, so a refused or unproven tree
reads `proved=false`, never an empty value.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `sha` | string | `${{ github.sha }}` | 40 lower-case hex digits, as git prints a commit sha | nobody, at a tag: it is the tag's commit | `${{ github.sha }}` |
| `tag-sha` | string | `${{ github.sha }}` | 40 lower-case hex digits; `sha`'s tree must be this commit's tree | nobody, at a tag. A release run by dispatch passes the tag's commit. | `${{ github.sha }}` |
| `workflow-paths` | JSON list, required | none | files under `.github/workflows/`, named from the repository's root; a run of any other file is refused | the repository: its standard caller, and its nightly when that is a file of its own | `[".github/workflows/test.yml", ".github/workflows/nightly.yml"]` |
| `proof-sources` | string | `batch,push,nightly,merge_group` | any of `batch`, `push`, `nightly`, `merge_group`, `label` and `dispatch`, separated by commas, spaces or lines | the repository, to narrow where a release looks (e.g. one that lands only by batch), or to add `label`, or `dispatch` in a private repository | `batch` |
| `batch-branch` | string | empty | a branch glob of letters, digits, `.`, `_`, `/`, `-` and `*` (`*` matches any text) | the repository that lands by batch: the same glob its caller passes to go-lib.yml | `drain-*` |
| `pages` | number | `10` | `1` to `10`: pages of 100 green runs of each file, newest first. GitHub lists no more than 1,000. | the repository, to read less | `3` |

`workflow-paths` is required because the release runs from another file than the run it reads.

### A dispatch as proof

In a private repository whose CI does not run on a push or in the merge queue, the whole tree is tested by
a run someone starts by hand. `dispatch` lets that run prove the tree, and only when all of these hold:

- **The repository is private**, as GitHub says (`repos/<repo>`), never as an input: a public
  repository naming `dispatch` is red before any run is read.
- **The caller names it**: `dispatch` is never a default, so `proof-sources` must list it.
- **The run is of the tag's own commit**: its `head_sha` is `tag-sha`, not merely a commit of the
  same tree.
- **A person started it**: the run's `actor` and `triggering_actor` are each a `User`, not a bot or
  an app, and each has `write` or `admin` access to the repository, as GitHub says now
  (`repos/<repo>/collaborators/<login>/permission`).

The person who starts the run is the proof, so whoever can write to the repository vouches for the
tree when they start it. The run must still pass everything else here: green, of a `workflow-paths`
file, holding `proved-tree-<tree>`, every job green or skipped.

```yaml
    with:
      proof-sources: dispatch
```

The sources are:

- `batch`: a pull request run whose branch matches `batch-branch`.
- `push`: a push to `main`. A tag's push is not a push to main, except that GitHub gives a tag's
  run the tag's name as its branch, so a tag named `main` reads as one. Whoever pushes that tag
  runs their own commit's workflow, and the proven tree holds it. Even so, a release pairs
  tree-proof with validate-sha's `on-main: true` check of `tag-sha`, so a release never rests on
  the run's branch name alone.
- `nightly`: a schedule run on `main`.
- `merge_group`: a merge queue's run for `main` (its branch starts `gh-readonly-queue/main/`).
- `label`: any other pull request run, from this repository's own branch. Only a `ci:full` run
  whose caller sets `proof-from-label: true` uploads the artifact, so the artifact still decides.
  It is never a default: a `ci:full` run tests the merge of a pull request with main as it was
  then, a tree main holds only if that pull request merges as it is, onto that main.
## Outputs

| Output | Value |
|---|---|
| `proved` | `true` when a run proves the tree, else `false`. |
| `proved-tree` | The sha's 40-hex tree. Empty when the sha was refused, or GitHub has no such commit. |
| `proof-run` | The proving run's page, `https://github.com/<repo>/actions/runs/<id>`. Empty when not proved. |
| `proof-source` | `batch`, `push`, `nightly`, `merge_group` or `label`. Empty when not proved. |
| `proof-jobs` | A JSON object of each job's name and conclusion in the run whose jobs were read last: the proving run, or the last run refused for a red job. `{}` when no run's jobs were read. When GitHub lists a name twice, the worse conclusion is kept. |

A caller reads these outputs, never a job name: inside a reusable workflow, job names become
`<caller job> / <job>`. The proof is also a line of the job's summary:
`tree-proof: proved: tree <tree> (<sha>'s) by <source> run <id>: <url>`.

## Jobs and when

It is a step of a release's job, after validate-sha. It runs on Linux, macOS and Windows runners
with bash, jq and the GitHub CLI, as GitHub's hosted images have them. It makes one call for the
tree, one for each file's runs by head_sha and one for each page it reads, plus, for each run
of the tree that gets as far as its artifacts, one for those and one for each 30 of its jobs.
Ten pages take a few seconds.

### A run's jobs

GitHub answers HTTP 502 to 100 jobs of a large run, at every try, so the jobs are read 30 a page and
joined before they are judged. A run may have 300 jobs at most. `go-lib/run-jobs.sh` reads them, for
tree-proof, for [os-proof](go-release-proof.md#os-proof), for go-release's
[nightly-jobs](go-release.md#nightly-jobs) and for go-nightly's `moved`, which runs the night where a
release is red ([When main has not moved](go-nightly.md#when-main-has-not-moved)). A page
whose request fails is red. The run is no proof when the list is not surely the whole of one attempt:

- an answer is not a list of jobs and their number: an empty one, say, or one with an entry that is no job;
- GitHub's count of the jobs differs between two pages;
- the jobs listed, or their different ids, are not as many as GitHub counts;
- the jobs are of more than one attempt. After a re-run of the failed jobs alone, GitHub lists the kept
  jobs as the new attempt's too, so such a run can be proof.

## What it needs from the caller

- The job's token, which it uses by itself, with `contents: read` (the commit's tree) and
  `actions: read` (runs, their artifacts and their jobs). It writes nothing.
- No secret, and no checkout.
- A standard caller that uploads `proved-tree-<tree>` on its whole-tree runs: go-lib.yml's `gate`
  job names the tree, and go-nightly.yml's.

## Failure messages

Each message is an `::error title=tree-proof::` line. An input is echoed only as printable ASCII,
cut to 100 characters, and the sha only once it is known to be 40 hex digits.

| Message | Why | What to do |
|---|---|---|
| `sha is empty: pass the full 40-hex commit sha` | no input | Pass the sha. |
| `sha is not a full 40-hex commit sha in lower case: pass it as git prints it` | a short hash, upper case, a ref, any other text | Pass the commit's full sha. |
| `the repository is not owner/name` | `github.repository` is not owner/name | Nothing a caller passes: report it. |
| `tag-sha is empty: pass the tag's full 40-hex commit sha, as ${{ github.sha }} at a tag` | an empty `tag-sha` | Leave the default, or pass the tag's commit. |
| `tag-sha is not a full 40-hex commit sha in lower case: pass it as git prints it` | as for `sha` | Pass the tag's full commit sha. |
| `workflow-paths is empty: pass a JSON list of the caller's workflow files, as [".github/workflows/test.yml"]` | no `workflow-paths` | Name the files. |
| `workflow-paths is not a JSON list of file names: pass it as [".github/workflows/test.yml"]` | words, an empty list, a list holding other than text | Pass a JSON list. |
| `workflow-paths holds '<text>', not a file in .github/workflows: name it from the repository's root` | a bare name, another folder, another extension | Pass `.github/workflows/<file>.yml`. |
| `proof-sources holds '<text>': it takes batch, push, nightly, merge_group, label and dispatch` | another source, such as `tag` | Pass only those six. |
| `proof-sources is empty: it takes batch, push, nightly, merge_group, label and dispatch` | no source | Leave the default, or name one. |
| `proof-sources names dispatch, and <repo> is public: a dispatched run proves only a private repository's tree` | `dispatch` in a public repository | Leave `dispatch` out: a public repository's tree is proven by its batch, push, nightly or merge queue. |
| `GitHub's answer for <repo> does not say whether it is private, which proof-sources dispatch needs` | GitHub answered for another repository, or without `private` | Re-run the job; if it stays red, read the answer GitHub gave. |
| `could not ask GitHub whether <repo> is private, ...` / `could not ask GitHub for <login>'s access to <repo>: ...` | GitHub's API refused | Re-run the job when GitHub answers. |
| `batch-branch '<text>' is not a branch glob: letters, digits, . _ / - and * alone` | a class, `?`, a space | Write the glob with `*` alone. |
| `pages is '<text>', not 1 to 10: GitHub lists no more than 1,000 green runs` | `pages` out of range | Pass 1 to 10. |
| `<repo> has no commit <sha>` | GitHub answered 404 | Check the sha is this repository's, and pushed. |
| `could not ask GitHub for <sha>'s tree: <gh's error>` | the API refused or failed | Fix what gh names and re-run. |
| `GitHub's answer for commit <sha> names no tree` | the answer is not that commit's | Report it. |
| `<repo> has no commit <tag-sha> (tag-sha)` | GitHub answered 404 for the tag's commit | Pass the tag's commit, pushed. |
| `could not ask GitHub for the tag's commit <tag-sha>: <gh's error>` | the API refused or failed | Fix what gh names and re-run. |
| `GitHub's answer for the tag's commit <tag-sha> names no tree` | the answer is not that commit's | Report it. |
| `sha <sha> has the tree <tree>, and the tag's commit <tag-sha> has the tree <tree>: a proof of sha would not be the tag's` | `sha` is another tree than the tag's | Pass the tag's commit as `sha`, or leave both defaults. A tag on an untested tree is proven by a whole-tree run of that tree. |
| `<repo> has no workflow file <file>` | GitHub answered 404 for the file's runs | Name the caller's file as it is in the repository. |
| `could not ask GitHub for page <n> of <file>'s green runs: <gh's error>`, or `for <sha>'s runs of <file>` | the API refused or failed: a rate limit, a token without `actions: read`, an outage | Fix what gh names and re-run. It is never passed over. |
| `GitHub's answer for page <n> of <file>'s runs is not a list of runs`, or `for <sha>'s runs of <file>` | GitHub's answer changed | Report it. |
| `could not ask GitHub for run <id>'s artifacts: <gh's error>` or `... jobs, page <n>: ...` | as above | As above. |
| `no green whole-tree run proves the tree <tree> (<sha>'s): N green runs read, M of them of this tree and refused above` | no run passed | Read the lines above it: each run of the tree is named with the reason it was not taken. Run the whole tree on this tree (re-run the night's run, or push to main), then re-run the tag's job. |

The log line for each run of the tree that was not taken is
`tree-proof: run <id> <sha, 12 digits> (<event> on <branch>) is not proof: <reason>`. The reasons are:

| Reason | Why |
|---|---|
| `it is a run of <repo>, not <this repo>` | the listing's run belongs to another repository |
| `it ran the code of a fork, <repo>` | a pull request from a fork |
| `it is a run of <file>, not <file>: workflow-paths is <list>` | another workflow file's run |
| `it is not green: <status>, <conclusion>` | not completed, or not a success |
| `its page is not one of <repo>'s runs` | the run's URL is not this repository's run |
| `a <event> run on <branch> is no proof source` | a tag's push, a merge queue's run for another branch than main |
| `it is a <source> run, and proof-sources leaves <source> out` | the source is narrowed out: `label` for a pull request run from a branch that does not match `batch-branch`, unless it is listed; `dispatch` unless it is listed |
| `a dispatch run proves only the tag's own commit <sha>, and it ran <sha>` | a dispatch of another commit, even of the same tree |
| `a dispatch run proves only when a person started it, and its actor is <login> (<type>), started by <login> (<type>)` | a bot or an app ran it or started it |
| `a dispatch run proves only when a person with write access started it, and <login> has <access> access` | a person with `read` or `triage` access, or none |
| `a dispatch run proves only when a person with write access started it, and <login> is no collaborator of <repo>` | GitHub does not know the person as a collaborator |
| `it holds no proved-tree-<tree>: its required job uploaded none, so the run did not prove the whole tree green` | a selection, a push with only the cache write, a `ci:full` run whose caller did not set `proof-from-label`, or a red job, the caller's own included |
| `job <name> is <conclusion>, ...` | a job GitHub lists now is not green or skipped, as after a re-run |
| `it has N jobs, and tree-proof reads 300` / `it lists no job` | the jobs could not all be read |
| `GitHub counts N jobs of it, and lists M`, or `M by their id` | a job is left out of the list, or is on it twice ([A run's jobs](#a-runs-jobs)) |
| `GitHub counted N jobs of it, and M at page <n>` / `its jobs are of N attempts: it was run again while they were read` | the run changed while it was read. Re-run the tag's job once the run has ended |
| `GitHub's answer for page <n> of its jobs is not a list of jobs and their number` / `its jobs could not be read` / `the list of its jobs is not whole` | an empty answer, or one of another shape. Re-run the tag's job |

## Tests

`tests/tree-proof/<name>.json` holds one case per rule: the inputs, GitHub's answer to each call by
its path, the exit, a line the log must hold, and every output. The answers are in
`tests/tree-proof/answers/`.

- `go-proc-*` are birdtable/go-proc's own answers, recorded on 9 December 2026 and cut to the fields
  tree-proof reads. They are three pages of 100 green runs of its test.yml, a commit, two runs' jobs,
  a run's artifacts and a 404.
- The others are edits of those, each named for the change. No repository uploaded
  `proved-tree-<tree>` when they were recorded, so the artifact listings that hold one are written
  in GitHub's shape. The two commit answers for `tag-sha` (`commit-147bb1a-same-tree`,
  `commit-43b65df-other-tree`) hold what go-proc's recorded runs say of those commits' trees, and
  the merge queue's runs are go-proc's push run with the event and branch changed.

`bash tests/run.sh tree-proof` (`tests/tree-proof/lib.sh`) runs `run.sh` on each case, with a `gh`
on PATH that answers from the case. It checks
that GitHub was asked exactly the case's paths, in their order: a refused run's artifacts are never
asked for, and the proving run on page 3 is reached. On page 3 of go-proc's runs, one tree has a
tag's push run, a push to main and a pull request:

- `page-3`: the push to main proves the tree, after the tag's run is refused as no source.
- `push-holds-no-proof`: go-proc's push run holds no artifact, as recorded, so it is not proof.
- `batch-only`: with `proof-sources: batch`, the push is passed over and the batch pull request
  proves the tree.
- `selected-run`: a batch-branch pull request with no artifact, a selection, is not proof.
- `red-job`: the artifact is there but a job is listed red. Not proof, and `proof-jobs` names it.

The other cases each cover one more rule:

- runs that are refused: a fork's (`fork`), another workflow file's (`other-workflow`), another
  repository's (`other-repo`), a page that is not this repository's (`other-url`), a red run in the
  listing (`not-green`), a dispatch (`dispatch`);
- the right artifact name on another run (`artifact-other-run`);
- the jobs: a forged job name (`forged-name`), no jobs (`no-jobs`), a name listed twice
  (`name-twice`);
- the pages of jobs (`jobs-*`): 99 jobs over four pages and 300 over ten are proof, and so is a re-run of
  the failed jobs alone; a red job on the last page is named; a first or a third page that fails is red;
  and each list that is not whole is refused: over 300, one missing, one twice, one more, an id that is
  not a number, a count that moves, two attempts, an empty answer, no count, no list, an entry that is no object
  beside a red job, a list refused with no reason given. Each of these cases has a `break`, a line changed
  in a copy of the script, under which it must be red;
- reading: the nightly (`nightly`) and a second workflow file (`second-file`), and a run met on two
  pages (`drift`);
- the tag's commit: another commit of the same tree is proven (`tag-same-tree`); another tree is
  red before any run is read (`tag-other-tree`); GitHub has no such commit (`tag-no-such-commit`),
  or answers for another (`tag-commit-other-sha`); a short or empty `tag-sha` (`tag-sha-short`,
  `tag-sha-empty`);
- `workflow-paths` as words (`paths-words`), as an empty list (`paths-empty-list`) or empty
  (`paths-empty`);
- the sources: a merge queue's run for main proves the tree by default (`merge-group`), one for
  another branch is no source (`merge-group-release`), and one is passed over when `proof-sources`
  leaves `merge_group` out (`merge-group-left-out`); a pull request run from a branch that is not a
  batch proves the tree with `proof-sources: label` (`label`), and is passed over without it
  (`label-left-out`);
- a `label` run refused: it holds no `proved-tree` artifact, as go-lib leaves an unlabelled run, a
  run whose caller did not set `proof-from-label`, and a run whose changes answered a selection
  (`label-no-artifact`); it holds the artifact and GitHub now lists a job red (`label-red-job`); it is
  red in the listing (`label-not-green`); it is of another tree than sha's (`label-other-tree`).
  go-lib's own side, that a `ci:full` run names no tree when unlabelled, without `proof-from-label`,
  with a selection or with the gate red, is `tests/proof/full-label.sh`;
- a dispatch: passed over when `proof-sources` leaves it out (`dispatch`); proves the tree in a private
  repository when a person with write access started a run of the tag's own commit
  (`dispatch-proved`); red in a public repository (`dispatch-public`); passed over for a run of another
  commit of the same tree (`dispatch-other-sha`), a bot's run (`dispatch-bot`), a person's run an app
  started (`dispatch-started-by-bot`), a starter with read access, both people being asked
  (`dispatch-read`), and a person GitHub knows as no collaborator (`dispatch-no-collaborator`);
- GitHub's errors and every refused input.

standard-test.yml's `tree-proof` job runs the whole action against this repository, with the token
the job holds. This repository uploads no proof, so its own head must come back `proved=false`, with
its tree in `proved-tree` and `{}` in `proof-jobs`. A branch name given as the sha must be refused,
with `proved-tree` empty. `other-tree` passes as `tag-sha` this repository's first commit on main,
whose tree is not the head's, so GitHub is asked for both commits.
