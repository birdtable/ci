# Changelog

Callers use `@main`, so each entry is in effect from the commit that merges it.

## Unreleased

- public-text lets Dependabot's sign-off trailer through, as its exact whole line alone (the bot's name and GitHub's public bot address together); the address anywhere else stays red. A class's new `allowLine` holds such lines. Callers change nothing, and Dependabot's pull requests are no longer red on their sign-off.
- `actions/verdict` no longer lets a module in the caller's checkout run in place of alls-green's: alls-green's `python -m` runs with `PYTHONSAFEPATH=1`, and a step before it is red on a Python older than 3.11, which would ignore that. Callers on `ubuntu-latest` change nothing.
- The canary runs go-run's tests with the race detector on Ubuntu, as go-run's own test job does.
- New: `.github/workflows/canary.yml`, on every pull request here. It runs the pull request’s public-text and setup-go-lib against go-run’s main, and its one `canary` check, judged by `actions/verdict`, is red unless all of them are green. Callers change nothing. Docs: `docs/canary.md`.
- public-text and setup-go-lib have doc pages, `docs/public-text.md` and `docs/setup-go-lib.md`, and their file headers point at them. Callers change nothing.
- This repository’s own public-text check calls main’s copy, as every caller does, and no longer its own tree’s, so a pull request that edits public-text cannot make its own required check pass. Callers change nothing.
- standard-test’s shellcheck job fetches yq 4.54.3, checked against its sha256, in place of the runner image’s copy. Callers change nothing.
- New: `actions/verdict`, one red or green for a run from its `needs`, with `may-skip`, the changes job’s `skip` and a hunt rule around re-actors/alls-green v1.3.0. A caller calls it from its own job named `verdict`, so the required check keeps its name. Docs: `docs/verdict.md`.
- public-text is now red on the ci team’s agent names, as it is on the other teams’.
- public-text (`.github/workflows/public-text.yml` and `public-text/`) and setup-go-lib (`actions/setup-go-lib/`) move here from birdtable/.github, with the same behaviour. public-text now checks out birdtable/ci at the commit its workflow file was loaded from, and its log names that commit first. Their tests are jobs of `standard-test.yml`, beside actionlint, shellcheck and zizmor over every file and a `verdict` job. The copies in birdtable/.github stay until no caller names them.
