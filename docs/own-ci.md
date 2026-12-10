# own-ci

No repository owns CI: every workflow file of a repository is a thin caller of birdtable/ci.
`actions/verdict` checks it when the caller passes `caller-jobs`, and a weekly sweep checks every
public repository.

## What a thin caller is

Every job of every `.github/workflows/*.yml` and `*.yaml` is one of:

| The job | Why it is allowed |
|---|---|
| `uses: birdtable/ci/.github/workflows/<name>.yml@<ref>` | a call of the standard |
| steps that are each `uses: birdtable/ci/actions/<name>@<ref>` | the standard's own job: verdict, the nightly's report |
| a job whose id is in `caller-jobs` | the repository's own: it may hold anything, `run:` steps too |

Anything else is red: a `run:` step in a job that is not declared, a job with another action's step
(an `actions/checkout` too), and a call of any other reusable workflow, a local `./` one included.

A check is declared only when it is the product's own, one the standard has no input or workflow
for. Something two repositories need belongs in birdtable/ci. The pull request that declares a job
lists it in its table with why it is not generic.

## Use

On the verdict step of the test workflow, the one a ruleset requires:

```yaml
      - uses: birdtable/ci/actions/verdict@<sha> # main
        with:
          needs: ${{ toJSON(needs) }}
          caller-jobs: '["publish", "live"]'
```

One list covers the whole repository: it names the declared jobs of every workflow file, not only
the one the step is in, and an id covers the job of that id in each file. A repository with no job
of its own passes `'[]'`. Without the input nothing is checked. Other verdict steps, a nightly's,
leave it out.

The check reads the workflow files of the run's commit from GitHub, not from a checkout, so the job
needs `contents: read` and no checkout. It needs `yq` v4 and `jq`, which `ubuntu-latest` has.

## The weekly sweep

`.github/workflows/own-ci-sweep.yml` runs each Monday, and by hand. For every public, unarchived
repository of the organisation but `ci` and `.github`, it reads the default branch's workflows,
takes as declared the `caller-jobs` of the repository's own verdict steps, and applies the same
rules. Its summary has each repository, green or red, and each declared job, so the list stays in
view. A private repository is not read, since the run's token cannot and it holds no other; its own
verdict step checks it.

By hand, for one repository:

```sh
REPO=<owner>/<name> REF= bash actions/verdict/own-ci.sh
```

## Failure messages

| Message | Why | What to do |
|---|---|---|
| `<file>: <job>: has <n> run: step(s) and is not in caller-jobs` | the job has a script of its own | Move it to a birdtable/ci workflow's input, or declare it with why. |
| `<file>: <job>: has steps of its own and is not in caller-jobs` | a step is another action than birdtable/ci's | The same. |
| `<file>: <job>: calls a workflow that is not birdtable/ci's, and is not in caller-jobs` | a job-level `uses:` of another reusable workflow | Call birdtable/ci's, or declare the job. |
| `caller-jobs names a job no workflow has: <id>` | a declared job was renamed or removed | Fix the list. |
| `caller-jobs is not a JSON list of job ids, e.g. '["publish"]'` | the input is something else | Write it as a JSON list. |
| `a verdict step's caller-jobs is not a JSON list of job ids written in the file` (sweep) | the value is an expression | Write the list itself. |
| `cannot read the workflows of <repository>: the job needs contents: read` | the token cannot read the files | Give the verdict job `contents: read`. |
| `yq is not on PATH: run the verdict job on ubuntu-latest` | the runner has no `yq` | Run the verdict job on `ubuntu-latest`. |
| `<file>: not YAML this check can read` · `not one workflow with jobs` · `a job id is not …` · `a workflow's file name holds a character …` · `<file> is not a plain file` | the check cannot judge the file, so it is red | Fix the file. |

## Tests

`tests/own-ci/<case>/` holds one case per rule, each a folder of workflow files, most with a planted
break of `own-ci.sh`. `bash tests/run.sh own-ci` runs them; it needs `yq`. standard-test.yml's
`script-tests` job also reads this repository's own workflows from GitHub with it.
