# go-module-live.yml: a public Go module's tag, as a stranger meets it

`.github/workflows/go-module-live.yml` checks a published tag of a public Go module the way someone
who has never seen the repository meets it: through the public proxy, with no token and no
`GOPRIVATE`. Every public module owes this after a tag. The module's own workflow calls it, either on
its own on a tag push or after a release's publish job. It runs three jobs:

- `settings` holds the inputs to their shapes;
- `install`, on each runner of `runners`, runs `go install <package>@<tag>` for each package of
  `packages` from an empty home, with an empty `GOPATH` and `GOMODCACHE` and `GOPROXY` the public
  proxy alone, and is red unless each program is there;
- `fetch` downloads the module at the tag through the public proxy, held to the checksum database,
  then requests the module's page at the tag of pkg.go.dev, which is what makes pkg.go.dev list it.

It only reads: the token reads contents and nothing else, no secret is asked for, nothing of the
caller's is checked out or run, and nothing is uploaded or written. In a private repository every job
is skipped before it takes a runner, and the call is green: the proxy could not read the module.

```
  caller's module-live.yml (tag push) or release.yml (after publish) ──► go-module-live.yml
     settings ──┬─ packages named:  install × runners
                └─ always:          fetch
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [Failure messages](#failure-messages)
- [Tests](#tests)

## A caller

A module that publishes on its tag push calls it from a workflow of its own:

```yaml caller=tests/docs/callers/go-module-live.yml
# .github/workflows/module-live.yml: a public Go module's tag, as a stranger meets it, checked by
# birdtable/ci. What each job does and every setting: birdtable/ci docs/go-module-live.md
name: module-live
on:
  push:
    tags: ['v*']
# birdtable/ci's standard concurrency block: a pull request or a dispatch cancels this file's older run
# on the same ref, and no other run is ever cancelled. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ (github.event_name == 'pull_request' || github.event_name == 'workflow_dispatch')
    && github.ref != 'refs/heads/main' && !startsWith(github.ref, 'refs/heads/drain-')
    && !startsWith(github.head_ref, 'drain-') && !startsWith(github.ref, 'refs/tags/')
    && !(github.event.action == 'synchronize' && github.event.pull_request.draft)
    && github.workflow_ref || github.run_id }}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  live:
    uses: birdtable/ci/.github/workflows/go-module-live.yml@main
    with:
      module: github.com/birdtable/skein
      tag: ${{ github.ref_name }}
      packages: '["github.com/birdtable/skein/cmd/skein"]'
```

A library with no program leaves `packages` out: `install` is skipped, and `fetch` runs. A release
calls it as a job that needs its publish job, with the same inputs. The proxy and the checksum
database keep what they first see of a version for good, so call it only for a tag that is meant to
be public, never before the tag is pushed.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `module` | module path | required | The module, as its `go.mod` names it, such as `github.com/birdtable/skein`. |
| `tag` | release tag | required | `vX.Y.Z` or `vX.Y.Z-rc.N`. Any other tag is refused. |
| `packages` | JSON list | `[]` | The packages to install: the module or packages below it, each one package (no `...`, no `@`), each once. Empty: no `install` job. |
| `runners` | JSON list | `["ubuntu-latest", "macos-latest"]` | The runners `install` runs on, one or more, each once. |
| `version-args` | words | empty | Arguments (words, one space apart) to run each installed program with, such as `version --json`. Its output must name the tag. Empty runs nothing. |

## Outputs

None. The call is green or red.

## Jobs

| Job | Runs when | What it does |
|---|---|---|
| `settings` | the repository is public | Checks birdtable/ci out at its own commit and holds the inputs to their shapes. 5 minutes. |
| `install (<runner>)` | `settings` is green and `packages` names one or more | Go (stable, no cache), then each package `go install`ed at the tag from an empty home. Of the runner's environment only `PATH` is kept, with `GOTOOLCHAIN=auto`, `GOPROXY=https://proxy.golang.org` and `GOSUMDB=sum.golang.org`, and no `GOPRIVATE`, `GONOPROXY`, `GONOSUMDB`, token or git credentials. The program is named by the package's last element, or by the one before it when the last is a major version such as `v2`. 20 minutes. |
| `fetch` | `settings` is green | `go mod download -json <module>@<tag>` from an empty folder, with the same environment; red unless it gives the tag's version and zip. Then `curl` of `https://pkg.go.dev/<module>@<tag>`, retried 10 times 30 seconds apart while pkg.go.dev fetches the version. 20 minutes. |

Each job checks this repository out at `job.workflow_sha` and runs `go-lib/module-live.sh`; every
input reaches it through `env:`.

## Failure messages

| Message | Why | What to do |
|---|---|---|
| `module: '<m>' is not a module path such as github.com/birdtable/skein` · `tag: '<t>' is not a release tag, vX.Y.Z or vX.Y.Z-rc.N` | the setting | Pass the module's path, and the tag's name. |
| `packages: … is not a JSON list of package paths` · `'<p>' is not <module> or a package below it` · `'<p>' is not one package path (no '...', no '@', no empty element)` · `a package is listed twice` | the packages | Name each program's package once, in full. |
| `runners: … is not a JSON list of runner labels, one or more` · `'<r>' is not a runner label` · `a runner is listed twice` | the runners | Name each runner once. |
| `version-args: '…' is not words` · `install: <program> <args> failed` · `says '…', which does not name <tag>` | the program | Give plain words; make the program print the tag it was installed at. |
| `install: go install <p>@<tag> from an empty home through https://proxy.golang.org failed` | a stranger cannot install the tag: a private dependency, a `replace`, a missing tag, or the proxy cannot reach the repository | Read the step's log above. A tag is fixed by a new tag, never by moving it. |
| `install: go install <p>@<tag> left no program <name>` | the package is not a `main` package | Name a program's package. |
| `fetch: go mod download <module>@<tag> through https://proxy.golang.org: <error>` · `said nothing` · `gave <module> at '<v>', not <tag>` · `gave no zip` | the proxy does not serve the tag | Check that the tag is pushed and public, and that the module path is the one `go.mod` names. |
| `fetch: https://pkg.go.dev/<module>@<tag> did not answer after 10 retries` | pkg.go.dev has not fetched the version yet, or refused it | Run the job again later. |

## Tests

`bash tests/run.sh module-live`, in standard-test's go-preset-scripts job:

- **settings:** the inputs' shapes, and each refused setting;
- **install:** with the runner's own go, offline, from a folder laid out as the proxy: two programs, one under a major version element, installed from an empty home, and a tag the proxy lacks red;
- **fetch:** with the runner's own go, offline: the tag downloaded and the page read, then a tag the proxy lacks and a page that does not answer, each red.
