# Presets

A preset is a reusable workflow whose defaults are right for one kind of project. A repository picks its
preset by the workflow it calls, and writes down only what differs.

> **Status: design.** `go-lib` is built first. The other presets follow, each when its first repository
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
| Tag | release proof | release proof, then the repository's own release build | dispatch-only release | package and verify | none | none: callers use main |
| Required checks | `verdict`, `public-text / public-text` | `verdict`, `public-text / public-text` | none on GitHub | `verdict`, `public-text / public-text` | `verdict`, `public-text / public-text` | `verdict` |

Three rows do most of the saving: `select`, `draft` and `cancel-in-progress`. One absence does the rest: no
preset tests on a push to main, because the tree was proven before it merged.

**No preset assumes a repository already selects.** `select: auto` uses the built-in selector (the import
graph). A repository that has a selector of its own, one that knows something the graph cannot see, brings
it with `select-command` ([its contract](selection.md#a-selector-of-your-own)); a tool with no such command
gets the built-in one, and a repository whose pull requests run no selection today gets it on its first run
through its preset.

A library and a system library are both `go-lib`, with every system required. A system library is one that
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

A list setting adds to the preset's list; it never removes an entry. A setting a preset does not allow
(`macos: never` in `go-lib`, say) is refused with a message that names it. Every setting, its type and its
allowed values: [go-lib.md](go-lib.md#settings) and [selection.md](selection.md#inputs).

**2. A prepare script.** Set-up a shared job needs before the tests (root accounts, a sysctl, a mounted
volume) is a script in the repository, named by `prepare`.

**3. An extra job.** Anything else is an ordinary job in the caller beside the `ci` call, joined at the
caller's `verdict`. It may read the call's outputs (`needs.ci.outputs.test`, `needs.ci.outputs.pkgs`), so it
is selected like any shared job.

Two rules keep the third from becoming a copy of the standard. A repository does not paste a shared
workflow into itself. An extra job that turns up in three repositories is proposed for the standard, as a
setting with a default that keeps behaviour.

**To hold still.** Write a commit of this repository in place of `main` in the `uses:` line:

```yaml
    uses: birdtable/ci/.github/workflows/go-lib.yml@<40-hex commit>
```

That is for holding still while a break is fixed, not for staying behind. A repository may also pin every
call by commit for good and move the pin in its own pull requests; that is its choice, and the cost is its
own bump pull requests.
