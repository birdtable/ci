# ci

birdtable's shared CI. Every birdtable repository calls the workflows and actions here, so a fix made once reaches every repository on its next run.

## How a repository uses it

A repository keeps a thin caller, picks a preset for its project type and sets only what differs:

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
    with:
      # only the settings this repository changes
```

Callers use `@main`. A change merged here is in effect for every repository on its next run, with no pull request to each caller. So:

- Nothing merges to main without this repository's own tests, its fixtures and a canary run of a public and a private caller.
- A change that would break a caller ships behind a setting, with the old behaviour as the default. The default flips once the callers have moved.
- A repository may pin a commit to freeze for a while, through its `ref` setting.
- Rollback is a revert commit, in effect everywhere on the next run.

## What it defines

- **Stages:** draft, pull request, merge, nightly and tag. Each says what may run, what is required and its time budget.
- **Job types:** test, race, lint, contract, golden, fuzz, verdict and the rest, implemented once.
- **Selection:** the `changes` job reads the diff and names the jobs that run and the packages each one tests. Any doubt means everything runs.
- **Presets:** each project type's defaults (Go library, Go tool, Go app, Swift app, content, meta).

The full specification is [SPEC.md](SPEC.md), added with the first workflows.
