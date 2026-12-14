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
  `secrets:` is refused on `@main`. Pin a commit that holds every input the caller sets
  (`system-packages` in go-lib.yml, `js` in content.yml).
- No `secrets: inherit`, and no key, token or app of birdtable's.

A pull request from a fork has no secrets, so `modules` is red there; keep the repository's "Send
secrets to workflows from fork pull requests" setting off.

## What runs, and what does not

| Workflow or job | In a private repository |
|---|---|
| `go-lib.yml`, `content.yml`, `make-lib.yml` | Runs. |
| `public-text`, `go-module-live` | Public-only: they read what would go public, or a module a public proxy serves. A private repository does not call them. |
| `go-release.yml` | Runs when the repository is private and sets `private-modules` ([go-release.md](go-release.md#private-modules)). |

The secrets scan (gitleaks over the commits the run brings) runs in `content.yml` whatever the
caller sets: leave `secrets-range` at its default.

## Who pays

Actions minutes of a private repository are the caller's organization's, at its plan's rate
(Linux standard runners; a macOS or Windows minute costs more). birdtable pays for none of it. So a
private caller keeps to `ubuntu-latest`: `os-pr: '["ubuntu-latest"]'` and `macos: never`, sets a
`timeout` on every leg, and runs only what the change reaches.

## When it runs

A push to `ci/**` (a builder asking for a run), a push to main (the full run), and
`workflow_dispatch`: never an ordinary branch push. `content.yml` takes `pull_request`, `push` and
`workflow_dispatch`; on a dispatch `changes` runs everything and the secrets scan reads the commit
dispatched.

`concurrency` is per ref, and a newer push to a `ci/**` branch cancels the older run of it. A push to
main is never cancelled (its group is the run's own): its run scans that push's commits for secrets, and a
cancelled run would leave them unscanned, the next run reading from the later push alone.

The secrets scan of a push reads the commits from the push's earlier commit to its tip. A push that creates a
`ci/**` branch has no earlier commit, so the scan reads the tip alone: the branch's earlier commits are
scanned when they reach main. Push a `ci/` branch from main, one commit at a time, to scan each.

## What is selected

`changes` reads the diff, and each leg runs only when it reaches the change ([selection.md](selection.md)).
A change of non-code files alone ends the run at once, with no leg.

| Leg | Runs when | Where |
|---|---|---|
| Go packages and their reverse dependencies, with `-race` | a Go package or its dependency changed | go-lib.yml |
| vitest, whole | a file under `dir` (`frontend/`) changed | content.yml `js` |
| Storybook through `@storybook/addon-vitest` (Playwright headless shell, axe) | a story, a shared part or the styles changed: the `paths` of the setting | content.yml `js` |
| `node --test` | a file under the named directory (the tools, the endpoint) changed | content.yml `js` |
| Biome, tsc, knip, npm audit, a licence check | a file under `dir` changed | content.yml `js` `static` |
| gofmt, vet, golangci-lint reading the caller's `.golangci.yml`, govulncheck | a Go file changed | go-lib.yml |
| the caller's own seam, domains and styling scripts | always | a job of the caller, which runs its own commands |

Each leg is its own job, so a red one names itself. A command of a `static` entry or of Storybook
is the caller's own, run with `bash -c` on its checkout, as `validate` is.

## The cache

A pull request or a branch reads the caches and never writes them: they are written on a push to the
default branch alone. go-lib.yml's module and build caches are `cache: read`; the `js` legs save the
npm cache (`~/.npm`) and the Playwright browsers (`~/.cache/ms-playwright`) on a push to the default
branch only, so a branch cannot fill the repository's cache budget or plant an entry another branch
reads.

## What a run reports

Each `js` leg writes the minutes it took, passed or failed, to its job summary; go-lib.yml does the
same for its jobs, and the example's own-scripts job prints its own. A failed `js` leg uploads its
output as an artifact kept three days (`retention-days: 3`).

## JavaScript and TypeScript

`content.yml`'s `js` input turns on the legs ([content.md](content.md#js)): `npm ci` from the lockfile
with the npm cache, vitest (related files, or whole), Storybook with or without the Playwright
shell, `node --test` for named directories, and the caller's static commands. All are off by default.

## What stays on the Mac

Actions runs what a Linux standard runner can run. These stay with the person's own machine:

- goldens (a screenshot or output compared with a recorded one, SF fonts),
- end-to-end runs that need a system Chrome,
- packaging, signing and notarization,
- the darwin selftests.

A Wails app's Linux build needs system packages (the GTK and WebKitGTK headers): go-lib.yml's
`system-packages` input installs them with apt on each Linux leg, and the example sets it.

## The example

```yaml caller=examples/seller-insights.yml
# .github/workflows/ci.yml of a private repository of another organization: Go and a JS app, Linux only.
# What each setting does: birdtable/ci docs/private-callers.md, docs/go-lib.md and docs/content.md
# The workflow pins below name a commit of main that predates go-lib.yml's system-packages and content.yml's
# js input. Pull requests 135 and 133 add them: once both are on main, replace both pins with a commit of
# main that holds them (docs/private-callers.md).
name: ci
on:
  # A builder asks for a run by pushing a ci/ branch; main gets the full run; a person can dispatch one.
  # Never an ordinary branch push.
  push:
    branches: [main, 'ci/**']
  workflow_dispatch:
# A newer push to a ci/ branch cancels the older run of it. A push to main is never cancelled: its run
# scans that push's commits for secrets, and a cancelled run would leave them unscanned.
concurrency:
  group: ci-${{ github.ref == 'refs/heads/main' && github.run_id || github.ref }}
  cancel-in-progress: ${{ github.ref != 'refs/heads/main' }}
permissions:
  contents: read
jobs:
  go:
    uses: birdtable/ci/.github/workflows/go-lib.yml@077c7642edae75468549a600da9e600842b5730e # main
    with:
      modules: '["."]'
      os-pr: '["ubuntu-latest"]'
      macos: never
      race: linux
      test-timeout: 8m
      private-modules: '["seller-core"]'
      # The Wails Linux system packages, installed with apt before Go is set up; pin each as name=version.
      system-packages: libgtk-3-dev libwebkit2gtk-4.1-dev
    secrets:
      modules-app-id: ${{ secrets.MODULES_APP_ID }}
      modules-app-key: ${{ secrets.MODULES_APP_KEY }}
  js:
    uses: birdtable/ci/.github/workflows/content.yml@077c7642edae75468549a600da9e600842b5730e # main
    with:
      validate: 'true'
      links: false
      js: >-
        {"node-version-file": ".node-version", "dir": "frontend", "timeout": 10,
        "vitest": "whole",
        "storybook": {"command": "npx vitest run --project storybook", "playwright": true,
        "paths": ["frontend/src/**/*.stories.*", "frontend/src/shared/**", "frontend/**/*.css"]},
        "node-test": ["tools", "endpoint"],
        "static": {"biome": "npx biome ci .", "tsc": "npx tsc --noEmit", "knip": "npx knip",
        "audit": "npm audit --audit-level=high", "licenses": "npx license-checker --production --failOnUnknown"}}
  # The repository's own seam, domains and styling scripts: its commands, run on its checkout, with no
  # ci input. Each prints the minutes it took in the job summary.
  own-scripts:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-node@949feb2413d6458794dcd2491c4babbbce0c15c1 # v7.1.0
        with:
          node-version-file: .node-version
      - name: seam, domains and styling
        run: |
          start=$SECONDS
          bash scripts/check-seams.sh
          bash scripts/check-domains.sh
          bash scripts/check-styling.sh
          echo "own-scripts: $((SECONDS - start)) s of runner time" >>"$GITHUB_STEP_SUMMARY"
  verdict:
    if: ${{ always() }}
    needs: [go, js, own-scripts]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@077c7642edae75468549a600da9e600842b5730e # main
        with:
          needs: ${{ toJSON(needs) }}
```
