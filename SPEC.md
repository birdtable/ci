# The CI standard

This file will be the specification of birdtable's shared CI. It is a stub until the first preset lands. It will hold:

- **Stages:** draft, pull request, merge, nightly and tag. For each, what may run, what is required and its time budget.
- **Job types:** test, race, lint, contract, golden, fuzz, verdict and the rest. For each, what it runs, its inputs and what makes it red.
- **Selection:** how the `changes` job reads a diff and names the jobs that run and the packages each tests, and the rule that any doubt runs everything.
- **Presets:** each project type's defaults (Go library, Go tool, Go app, Swift app, content, meta) and the settings a caller may change.
- **Callers:** the thin caller every repository keeps, how a repository pins a commit, and how a change that would break a caller ships behind a setting.
- **How the standard tests itself:** the jobs of `standard-test.yml`, the fixtures, and the canary runs of a public and a private caller that gate every merge to main.

## What is here today

- `.github/workflows/public-text.yml`: a called workflow that reads the text a pull request would publish and is red on a home folder path, a personal email address, an internal id, a private repository's link or a secret. Its patterns are `public-text/patterns.json`. Its page: `docs/public-text.md`.
- `actions/setup-go-lib/`: Go, a cache read on every run and written only from main, and tools pinned by sha256. Its page: `docs/setup-go-lib.md`.
- `actions/verdict/`: the run’s one red or green, from its `needs`. Its page: `docs/verdict.md`.
- `actions/test-counts/`: one red or green for a `go test -json` file, red on a failed or skipped test, a build failure, a test or package that never ended, or no test passed. Its page: `docs/test-counts.md`.
- `actions/validate-sha/`: checks out a full commit sha an input names, refusing anything else, and by default a commit not on main, before anything is fetched. Its page: `docs/validate-sha.md`.
- `actions/tree-proof/`: finds the green whole-tree run that proves a commit's tree among the repository's own runs (a batch, a push to main or the nightly, holding `proved-tree-<tree>`), and answers in named outputs. Its page: `docs/tree-proof.md`.
- `.github/workflows/standard-test.yml`: this repository's own tests and lint, and its `verdict`.
- `.github/workflows/canary.yml`: this repository's shared units, as a pull request leaves them, run against the public callers at their main. Its page: `docs/canary.md`.
