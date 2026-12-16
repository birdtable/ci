# Presets

A preset is a reusable workflow whose defaults are right for one kind of project. A repository picks its
preset by the workflow it calls, and writes down only what differs.

> **Status: design.** `go-lib` is built first. `content` is built: `content.yml`, whose settings and jobs are
> [content.md](content.md); its `deps` row is not built yet. `make-lib.yml` is built, for a repository built with make,
> whatever its language: [make-lib.md](make-lib.md). The other presets follow, each when its first repository
> moves onto it; until then their columns are the plan.

## The defaults of each preset

| Setting | `go-lib` | `go-tool` | `go-service` | `swift-app` | `content` | `meta` |
|---|---|---|---|---|---|---|
| For | a Go library | a Go program that ships binaries | a private Go service | a Swift macOS app | rules, configuration, documents | this repository |
| Workflow called | `go-lib.yml` | `go-tool.yml` | none on a pull request | `swift-app.yml` | `content.yml` | its own `standard-test.yml` |
| `select` | `auto` | `auto` | local only | `paths` | `paths` | `paths` |
| `draft` | `public-text` | `public-text` | nothing | `public-text` | `public-text` | `public-text` |
| A pull request that reaches no code | `public-text` only | `public-text` only | nothing | `public-text` only | `public-text` only | `public-text` only |
| `cancel-in-progress` (in the caller) | `true` | `true` | not used | `true` | `true` | `true` |
| `os-pr` | ubuntu, windows | ubuntu, windows | none | macos-26, ubuntu | ubuntu | ubuntu |
| `macos` | `always` | `label` | `never` | `always` | `never` | `auto` |
| `race` | `linux` | `linux` | local | Thread Sanitizer | `off` | `off` |
| `lint-scope` | `changed` | `changed` | local | `changed` | not used | `all` |
| `deps` | on change, and nightly | on change, and nightly | local hook | on change | on change | not used |
| `api` | `true` | `false` | `false` | `false` | `false` | `false` |
| `build-targets` | empty | linux, darwin, windows × amd64, arm64 | release only | not used | not used | not used |
| `landing` | `single` | `single` | `single` | `single` | `single` | `single` |
| `test-timeout` | `10m` | `10m` | local | not used | not used | not used |
| `deadline-scale` | `1` | `1` | not used | not used | not used | not used |
| Nightly | `go-nightly.yml` | `go-nightly.yml` | dispatch only | none | none | weekly canary |
| Flake hunt | [`go-flake-hunt.yml`](go-flake-hunt.md), by schedule or hand | `go-flake-hunt.yml` | none | none | none | weekly canary |
| Goldens | [`go-golden-update.yml`](go-golden-update.md), by hand | [`go-golden-update.yml`](go-golden-update.md), by hand | none | none | none | none |
| Tag | release proof | `go-release.yml`, then the repository's own `publish` job | dispatch-only release | package and verify | none | none: callers use main |
| Module live (after a tag) | [`go-module-live.yml`](go-module-live.md), on the tag | `go-module-live.yml`, after `publish` | none: private | none | none | none |
| Tags made by tasks | [`tag-push.yml`](tag-push.md), where a repository's tasks make tags | `tag-push.yml`, then nothing of its own | dispatch or tag push only, never a pull request | none | none | none: callers use main |
| A test against its base | [`ref-against-base.yml`](ref-against-base.md), then [`sticky-comment.yml`](sticky-comment.md), by label or by hand | the same | the same | none | none | none |
| `os-proof` (at the tag) | `report` | `report` | not used | not used | not used | not used |
| Required checks | `verdict`, `public-text / public-text` | `verdict`, `public-text / public-text` | none on GitHub | `verdict`, `public-text / public-text` | `verdict`, `public-text / public-text` | `verdict`, `public-text / public-text` |

The `os-pr` and `macos` rows are defaults, not floors: a caller may narrow them, and nothing refuses it.
The platform's OS-abstraction libraries (the go-* libraries and hatch) keep all three systems, held there
by their own required checks and by the weekly sweep. `os-proof` is `report` unless a repository sets
`require`: the other systems' nightly results are printed at a tag, never a condition of it.

Three rows do most of the saving: `select`, `draft` and `cancel-in-progress`. One absence does the rest: no
preset tests on a push to main, because the tree was proven before it merged. A repository that lands single
pull requests and wants its push to main as a release's proof adds `push` to its own caller's `on:`: that
run tests everything and uploads `proved-tree-<tree>` when green ([SPEC §8](../SPEC.md#8-batch-landing-and-the-release-proof)).

**No preset assumes a repository already selects.** `select: auto` uses the built-in selector (the import
graph). A repository that has a selector of its own, one that knows something the graph cannot see, brings
it with `select-command` ([its contract](selection.md#a-selector-of-your-own)); a tool with no such command
gets the built-in one, and a repository whose pull requests run no selection today gets it on its first run
through its preset.

A library and a system library are both `go-lib`, with every system by default. A system library is one that
adds a domains file, a `prepare` script and `live-paths`; that is not a separate preset.

## How to override

**1. A setting.** Write it in the `with:` block of the call. Only what differs:

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@main
    with:
      modules: '[".", "tools/gate"]'
```

A list of globs adds to the preset's list; it never removes an entry. The lists of systems (`os-pr`,
`macos`) are the exception: a caller may narrow them. A value a setting does not allow (`macos: sometimes`,
say) is refused with a message that names it. Every setting, its type and its
allowed values: [go-lib.md](go-lib.md#inputs) and [selection.md](selection.md#inputs).

**2. A prepare script.** Set-up a shared job needs before the tests (root accounts, a sysctl, a mounted
volume) is a script in the repository, named by `prepare`.

In the `content` preset, `prepare` is also how a repository installs a tool its `validate` task runs:
`content.yml` runs the script before `validate`, on the same runner. A pinned release, checked against its
checksum before it is used:

```sh
#!/bin/sh
# .github/ci/prepare.sh: install a pinned checker before validate runs.
set -eu
version=v1.2.3
sum=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef   # the archive's sha256
url="https://github.com/<owner>/<tool>/releases/download/$version/<tool>_linux_amd64.tar.gz"
curl -fsSL -o "$RUNNER_TEMP/tool.tgz" "$url"
printf '%s  %s\n' "$sum" "$RUNNER_TEMP/tool.tgz" >"$RUNNER_TEMP/tool.sum"
sha256sum -c "$RUNNER_TEMP/tool.sum"
tar -xzf "$RUNNER_TEMP/tool.tgz" -C "$RUNNER_TEMP" <tool>
printf '%s\n' "$RUNNER_TEMP" >>"$GITHUB_PATH"
```

The version and the checksum are in the repository, so moving the pin is a reviewed pull request, and the
script is under `.github/`, so changing it runs everything.

**3. An extra job.** Anything else is an ordinary job in the caller beside the `ci` call, joined at the
caller's required job. It may read the call's outputs (`needs.ci.outputs.test`, `needs.ci.outputs.pkgs`), so it
is selected like any shared job. In a run that proves a tree it gates the proof as well: the required job
uploads `proved-tree-<tree>` only when every job it needs is green, the extra job among them.

Two rules keep the third from becoming a copy of the standard. A repository does not paste a shared
workflow into itself. An extra job that turns up in three repositories is proposed for the standard, as a
setting with a default that keeps behaviour.

### A caller pinned by commit

`@main` is the default for the reusable workflows. An action is never called at a branch: a caller
pins each `birdtable/ci/actions/<name>` at a full commit of main with the comment `# main`, as every
example caller on these pages does, and the repository's Dependabot (`github-actions`) moves the commit
on. A repository that requires full-sha actions refuses an action at `@main`, so the one form works in
every repository. The docs check holds every page to it (`tests/docs/examples.sh`).

A repository may instead pin every workflow call by commit for good, and move the pin in its
own pull requests; a repository whose workflow linter asks for pinned `uses:` lines does so as a matter of
course. The same caller as above, pinned:

```yaml
jobs:
  ci:
    uses: birdtable/ci/.github/workflows/go-lib.yml@0123456789abcdef0123456789abcdef01234567 # main, 2026-12-09
    with:
      modules: '[".", "tools/gate"]'
  verdict:
    if: always()
    needs: [ci]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: birdtable/ci/actions/verdict@0123456789abcdef0123456789abcdef01234567 # main, 2026-12-09
        with:
          needs: ${{ toJSON(needs) }}
```

Every feature works the same pinned. A shared workflow at any ref is read-only and takes no secret, so a
pin changes which version runs, never what it may do. Pin the workflow and the actions it is used with to
the same commit; the comment after the commit says which line of `CHANGELOG.md` it was taken at. The cost
is the repository's own bump pull requests.

**To hold still.** A repository on `main` writes a commit in place of `main` in the `uses:` line while a
break is fixed. That is for holding still, not for staying behind.
