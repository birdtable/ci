# Private callers

A private repository of another organization calls birdtable/ci's reusable workflows as any
caller does ([presets.md](presets.md)). This page says what it passes, what it pays, and what stays
off Actions. [examples/seller-insights.yml](../examples/seller-insights.yml) is a caller to copy.

## What a private caller passes

Its own, and nothing of birdtable's:

- `private-modules`, the repositories of its own organization its `go.mod` requires, and a GitHub
  App of that organization, passed by name as `modules-app-id` and `modules-app-key` from its own
  secrets ([go-lib.md](go-lib.md#private-modules)). The app holds `contents: read` on those
  repositories alone.
- The workflow pinned at a full commit of birdtable/ci's main, with `# main`: a caller that sets
  `secrets:` is refused on `@main`.
- No `secrets: inherit`, and no key, token or app of birdtable's.

A pull request from a fork has no secrets, so `modules` is red there; keep the repository's "Send
secrets to workflows from fork pull requests" setting off.

## What runs, and what does not

| Workflow or job | In a private repository |
|---|---|
| `go-lib.yml`, `content.yml`, `make-lib.yml` | Runs. |
| `public-text`, `go-module-live` | Public-only: they read what would go public, or a module a public proxy serves. A private repository does not call them. |
| `go-release.yml` | Runs when the repository is private and sets `private-modules` ([go-release.md](go-release.md#private-modules)). |

## Who pays

Actions minutes of a private repository are the caller's organization's, at its plan's rate
(Linux standard runners; a macOS or Windows minute costs more). birdtable pays for none of it. So a
private caller keeps to `ubuntu-latest`: `os-pr: '["ubuntu-latest"]'` and `macos: never`, and sets
a `timeout` on every leg.

## When it runs

Never on every push. A pull request runs the jobs only when it carries a label (`ci:full`); a push
to the default branch runs them once. `content.yml` takes `pull_request` and `push` events and
refuses any other, so the trigger is the label, not a manual dispatch: the example lists `labeled`,
`synchronize` and `reopened`, and each job's `if` reads the label.

Concurrency is `cancel-in-progress` for a pull request: a newer push cancels the older run of the
same pull request. A push to the default branch is never cancelled, so its run is a whole record.

## The cache

A pull request reads the module, build and npm caches and never writes them. The cache is written
on the default branch alone (go-lib.yml's `cache: read`; the `js` legs save `~/.npm` on a push to
the default branch only), so a branch cannot fill the repository's cache budget or plant an
entry another branch reads.

## JavaScript and TypeScript

`content.yml`'s `js` input turns on legs, each selected by what changed ([content.md](content.md#js)):
`npm ci` from the lockfile with the npm cache, vitest limited to the related files, Storybook only when
a shared part changes, and `node --test` for a named package directory. All are off by default.

## What stays on the Mac

Actions runs what a Linux standard runner can run. These stay with the person's own machine:

- goldens (a screenshot or output compared with a recorded one),
- end-to-end runs that need a system Chrome,
- packaging, signing and notarization,
- the darwin selftests.

A Wails app's Linux build needs system packages (`libgtk-3-dev` and `libwebkit2gtk-4.1-dev`); they
are an input of go-lib.yml once the Wails packages change lands, and the example leaves a comment
where it goes.

## The example

```yaml caller=examples/seller-insights.yml
# .github/workflows/ci.yml of a private repository of another organization: Go and a JS app, Linux only.
# What each setting does: birdtable/ci docs/private-callers.md, docs/go-lib.md and docs/content.md
name: ci
on:
  pull_request:
    types: [labeled, synchronize, reopened]
  push:
    branches: [main]
# A newer run of the same pull request cancels the older one; a push to main is never cancelled.
concurrency:
  group: ci-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
permissions:
  contents: read
jobs:
  go:
    # Runs for the label ci:full on a pull request, and for a push to main: never for every push of a branch.
    if: ${{ github.event_name == 'push' || contains(github.event.pull_request.labels.*.name, 'ci:full') }}
    uses: birdtable/ci/.github/workflows/go-lib.yml@077c7642edae75468549a600da9e600842b5730e # main
    with:
      modules: '["."]'
      os-pr: '["ubuntu-latest"]'
      macos: never
      race: linux
      test-timeout: 8m
      private-modules: '["seller-core"]'
      # The Wails Linux system packages go here, through the input the Wails packages change adds
      # to go-lib.yml; it is not on main yet, so none is passed.
    secrets:
      modules-app-id: ${{ secrets.MODULES_APP_ID }}
      modules-app-key: ${{ secrets.MODULES_APP_KEY }}
  js:
    if: ${{ github.event_name == 'push' || contains(github.event.pull_request.labels.*.name, 'ci:full') }}
    uses: birdtable/ci/.github/workflows/content.yml@077c7642edae75468549a600da9e600842b5730e # main
    with:
      validate: 'true'
      links: false
      secrets-range: false
      js: >-
        {"node-version-file": ".node-version", "dir": "frontend", "vitest": true,
        "storybook": {"paths": ["frontend/src/shared/**"]},
        "node-test": ["lambda"], "timeout": 10}
  verdict:
    if: ${{ always() && github.event_name != 'push' }}
    needs: [go, js]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@077c7642edae75468549a600da9e600842b5730e # main
        with:
          needs: ${{ toJSON(needs) }}
```
