# Changelog

Callers use `@main`, so each entry is in effect from the commit that merges it.

## Unreleased

- New: `actions/test-counts`, one red or green for the file `go test -json` wrote. It is red on a failed or skipped test, a build failure, a test or package that never ended, a package that failed with no failed test, or no test passed. The counts go to the log, the summary and four outputs, and each failed test's output is printed with workflow commands stopped. It takes the place of a repository's own "test counts" step. Docs: `docs/test-counts.md`.
- New: `actions/validate-sha`, the checkout for a job whose commit comes from an input. It refuses anything but a full lower-case sha and, unless `on-main: false`, a commit not on main (asked of GitHub's compare API, with `contents: read`), before anything is fetched. It then proves HEAD is the sha. It takes the place of a release tier's own sha checks and checkout. Docs: `docs/validate-sha.md`.
- New: `actions/tree-proof`, the lookup of a release's proof. It finds the green whole-tree run of the sha's tree among the repository's own runs of its workflow files (default `.github/workflows/test.yml`). It reads the newest 1,000 green runs at most (`pages`), and takes a batch, a push to main or the nightly (`proof-sources`, `batch-branch`). A run counts only when it is not a fork's, holds `proved-tree-<tree>`, and has every job green. It answers in `proved`, `proved-tree`, `proof-run`, `proof-source` and `proof-jobs`, and is red when no run proves the tree. The job needs `contents: read` and `actions: read`, and nothing is written. Docs: `docs/tree-proof.md`.

- New: `.github/workflows/canary.yml`, on every pull request here. It runs the pull request’s public-text and setup-go-lib against go-run’s main, and its one `canary` check, judged by `actions/verdict`, is red unless all of them are green. Callers change nothing. Docs: `docs/canary.md`.
- public-text and setup-go-lib have doc pages, `docs/public-text.md` and `docs/setup-go-lib.md`, and their file headers point at them. Callers change nothing.
- This repository’s own public-text check calls main’s copy, as every caller does, and no longer its own tree’s, so a pull request that edits public-text cannot make its own required check pass. Callers change nothing.
- standard-test’s shellcheck job fetches yq 4.54.3, checked against its sha256, in place of the runner image’s copy. Callers change nothing.
- New: `actions/verdict`, one red or green for a run from its `needs`, with `may-skip`, the changes job’s `skip` and a hunt rule around re-actors/alls-green v1.3.0. A caller calls it from its own job named `verdict`, so the required check keeps its name. Docs: `docs/verdict.md`.
- public-text is now red on the ci team’s agent names, as it is on the other teams’.
- public-text (`.github/workflows/public-text.yml` and `public-text/`) and setup-go-lib (`actions/setup-go-lib/`) move here from birdtable/.github, with the same behaviour. public-text now checks out birdtable/ci at the commit its workflow file was loaded from, and its log names that commit first. Their tests are jobs of `standard-test.yml`, beside actionlint, shellcheck and zizmor over every file and a `verdict` job. The copies in birdtable/.github stay until no caller names them.
