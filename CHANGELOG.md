# Changelog

Callers use `@main`, so each entry is in effect from the commit that merges it.

## Unreleased

- public-text (`.github/workflows/public-text.yml` and `public-text/`) and setup-go-lib (`actions/setup-go-lib/`) move here from birdtable/.github, with the same behaviour. public-text now checks out birdtable/ci at the commit its workflow file was loaded from, and its log names that commit first. Their tests are jobs of `standard-test.yml`, beside actionlint, shellcheck and zizmor over every file and a `verdict` job. The copies in birdtable/.github stay until no caller names them.
