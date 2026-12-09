# tree-proof

`actions/tree-proof` finds the run that proves a commit's tree, so that a release can use that proof
instead of testing again. The run must be a green whole-tree run, from the repository's own runs of
the caller's workflow files: a batch, a push to main or the nightly. It answers in named outputs and
is red when no run proves the tree. It reads GitHub's API alone: nothing is checked out, and
nothing is written.

```
  sha ──► the commit's tree ──► the green runs of each workflow file, newest first, 100 a page
          (GitHub, git/commits)        │
                                       ▼  each run whose head commit has the tree:
               this repository's run, of its own code (no fork), of that file, completed and green?
               a batch, a push to main or a schedule on main, and in proof-sources?
               holds proved-tree-<tree>?            (GitHub, the run's artifacts)
               every job green or skipped?          (GitHub, the run's jobs)
                                       │
                 the first run that passes all ──► proved=true, green
                 none, after `pages` pages ──► proved=false, red, each refused run named
```

A run proves a tree only when it tested that whole tree and every one of its jobs was green. The
standard's `proof` job uploads the artifact `proved-tree-<tree>` only then: `changes` answered
everything, and each job of the run is green. Every whole-tree run the standard makes uploads it:
a batch, a push to main that runs the tests, and the nightly. So the artifact is the proof, and
tree-proof accepts no run without it. The event only narrows where tree-proof looks. A pull
request's run of a selection, a push that ran only the cache write, and a dispatch are never proof.

`<tree>` is the 40-hex tree id (`git rev-parse <sha>^{tree}`), so any commit with that tree is
proven, such as a batch's head and the main commit it became. A pull request's run tests the merge
with main, and its proof job names the tree of that merge. The artifact's name must be the sha's
own tree, so a batch that was behind main proves nothing about the sha.

It is red on:

- a `sha` that is not 40 lower-case hex digits, a `workflow` that is not a file under
  `.github/workflows/`, a `proof-sources` value other than `batch`, `push` and `nightly`, a
  `batch-branch` with characters a branch glob here does not take, and `pages` outside 1 to 10;
- a sha the repository does not have, a workflow file it does not have, and any error from GitHub's
  API: a refused question is red, never green;
- no run that proves the tree among the runs read. Each run of the tree that was not taken is named
  in the log, with the reason.

## Use

```yaml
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
          sha: ${{ github.sha }}
          batch-branch: drain-*
      # ... the release's own checks, reading steps.proof.outputs.proof-run ...
```

validate-sha refuses a commit that is not on main before tree-proof looks for its proof. A release
that wants a retest when there is no proof marks the step `continue-on-error: true` and reads
`proved`. The outputs are written on every path, so a refused or unproven tree reads
`proved=false`, never an empty value.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `sha` | string, required | none | 40 lower-case hex digits, as git prints a commit sha | nobody: it is the tag's or the dispatch's commit | `${{ github.sha }}` |
| `workflow` | string | `.github/workflows/test.yml` | one or more files under `.github/workflows/`, named from the repository's root and separated by spaces or lines | the repository, when its standard caller has another name or its nightly is a file of its own | `.github/workflows/test.yml .github/workflows/nightly.yml` |
| `proof-sources` | string | `batch,push,nightly` | any of `batch`, `push` and `nightly`, separated by commas, spaces or lines | the repository, to narrow where a release looks; e.g. one that lands only by batch | `batch` |
| `batch-branch` | string | empty | a branch glob of letters, digits, `.`, `_`, `/`, `-` and `*` (`*` matches any text) | the repository that lands by batch: the same glob its caller passes to go-lib.yml | `drain-*` |
| `pages` | number | `10` | `1` to `10`: pages of 100 green runs of each file, newest first. GitHub lists no more than 1,000. | the repository, to read less | `3` |

The sources are:

- `batch`: a pull request run whose branch matches `batch-branch`.
- `push`: a push to `main`. A tag's push is not a push to main.
- `nightly`: a schedule run on `main`.

## Outputs

| Output | Value |
|---|---|
| `proved` | `true` when a run proves the tree, else `false`. |
| `proved-tree` | The sha's 40-hex tree. Empty when the sha was refused, or GitHub has no such commit. |
| `proof-run` | The proving run's page, `https://github.com/<repo>/actions/runs/<id>`. Empty when not proved. |
| `proof-source` | `batch`, `push` or `nightly`. Empty when not proved. |
| `proof-jobs` | A JSON object of each job's name and conclusion in the run whose jobs were read last: the proving run, or the last run refused for a red job. `{}` when no run's jobs were read. When GitHub lists a name twice, the worse conclusion is kept. |

A caller reads these outputs, never a job name: inside a reusable workflow, job names become
`<caller job> / <job>`. The proof is also a line of the job's summary:
`tree-proof: proved: tree <tree> (<sha>'s) by <source> run <id>: <url>`.

## Jobs and when

It is a step of a release's job, after validate-sha. It runs on Linux, macOS and Windows runners
with bash, jq and the GitHub CLI, as GitHub's hosted images have them. It makes one call for the
tree and one for each page it reads, plus two for each run of the tree that gets as far as its
artifacts. Ten pages take a few seconds.

## What it needs from the caller

- The job's token, which it uses by itself, with `contents: read` (the commit's tree) and
  `actions: read` (runs, their artifacts and their jobs). It writes nothing.
- No secret, and no checkout.
- A standard caller that uploads `proved-tree-<tree>` on its whole-tree runs: go-lib.yml's `proof`
  job, and go-nightly.yml's.

## Failure messages

Each message is an `::error title=tree-proof::` line. An input is echoed only as printable ASCII,
cut to 100 characters, and the sha only once it is known to be 40 hex digits.

| Message | Why | What to do |
|---|---|---|
| `sha is empty: pass the full 40-hex commit sha` | no input | Pass the sha. |
| `sha is not a full 40-hex commit sha in lower case: pass it as git prints it` | a short hash, upper case, a ref, any other text | Pass the commit's full sha. |
| `the repository is not owner/name` | `github.repository` is not owner/name | Nothing a caller passes: report it. |
| `workflow is empty: name the caller's workflow file, as .github/workflows/test.yml` | an empty `workflow` | Name the file. |
| `workflow '<text>' is not a file in .github/workflows: name it from the repository's root` | a bare name, another folder, another extension | Pass `.github/workflows/<file>.yml`. |
| `proof-sources holds '<text>': it takes batch, push and nightly` | another source, such as `tag` | Pass only those three. |
| `proof-sources is empty: it takes batch, push and nightly` | no source | Leave the default, or name one. |
| `batch-branch '<text>' is not a branch glob: letters, digits, . _ / - and * alone` | a class, `?`, a space | Write the glob with `*` alone. |
| `pages is '<text>', not 1 to 10: GitHub lists no more than 1,000 green runs` | `pages` out of range | Pass 1 to 10. |
| `<repo> has no commit <sha>` | GitHub answered 404 | Check the sha is this repository's, and pushed. |
| `could not ask GitHub for <sha>'s tree: <gh's error>` | the API refused or failed | Fix what gh names and re-run. |
| `GitHub's answer for commit <sha> names no tree` | the answer is not that commit's | Report it. |
| `<repo> has no workflow file <file>` | GitHub answered 404 for the file's runs | Name the caller's file as it is in the repository. |
| `could not ask GitHub for page <n> of <file>'s green runs: <gh's error>` | the API refused or failed: a rate limit, a token without `actions: read`, an outage | Fix what gh names and re-run. It is never passed over. |
| `GitHub's answer for page <n> of <file>'s runs is not a list of runs` | GitHub's answer changed | Report it. |
| `could not ask GitHub for run <id>'s artifacts: <gh's error>` or `... jobs: ...` | as above | As above. |
| `no green whole-tree run proves the tree <tree> (<sha>'s): N green runs read, M of them of this tree and refused above` | no run passed | Read the lines above it: each run of the tree is named with the reason it was not taken. Run the whole tree on this commit (a batch, or a push to main that tests), or retest. |

The log line for each run of the tree that was not taken is
`tree-proof: run <id> <sha, 12 digits> (<event> on <branch>) is not proof: <reason>`. The reasons are:

| Reason | Why |
|---|---|
| `it is a run of <repo>, not <this repo>` | the listing's run belongs to another repository |
| `it ran the code of a fork, <repo>` | a pull request from a fork |
| `it is a run of <file>, not <file>` | another workflow file's run |
| `it is not green: <status>, <conclusion>` | not completed, or not a success |
| `its page is not one of <repo>'s runs` | the run's URL is not this repository's run |
| `a <event> run on <branch> is no proof source` | a dispatch, a tag's push, a pull request from a branch that does not match `batch-branch` |
| `it is a <source> run, and proof-sources leaves <source> out` | the source is narrowed out |
| `it holds no proved-tree-<tree>: its proof job did not find the whole tree green` | a selection, a push with only the cache write, or a red job when the proof job ran |
| `job <name> is <conclusion>, ...` | a job GitHub lists now is not green or skipped, as after a re-run |
| `it has N jobs, and tree-proof reads 100` / `it lists no job` | the jobs could not all be read |

## Tests

`tests/tree-proof/<name>.json` holds one case per rule: the inputs, GitHub's answer to each call by
its path, the exit, a line the log must hold, and every output. The answers are in
`tests/tree-proof/answers/`.

- `go-proc-*` are birdtable/go-proc's own answers, recorded on 9 December 2026 and cut to the fields
  tree-proof reads. They are three pages of 100 green runs of its test.yml, a commit, two runs' jobs,
  a run's artifacts and a 404.
- The others are edits of those, each named for the change. No repository uploaded
  `proved-tree-<tree>` when they were recorded, so the artifact listings that hold one are written
  in GitHub's shape.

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
- the jobs: a forged job name (`forged-name`), more than 100 jobs (`too-many-jobs`), no jobs
  (`no-jobs`), a name listed twice (`name-twice`);
- reading: the nightly (`nightly`) and a second workflow file (`second-file`), and a run met on two
  pages (`drift`);
- GitHub's errors and every refused input.

standard-test.yml's `tree-proof` job runs the whole action against this repository, with the token
the job holds. This repository uploads no proof, so its own head must come back `proved=false`, with
its tree in `proved-tree` and `{}` in `proof-jobs`. A branch name given as the sha must be refused,
with `proved-tree` empty.
