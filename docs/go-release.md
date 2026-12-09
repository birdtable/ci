# go-release.yml: the release build of a Go program

`.github/workflows/go-release.yml` builds a Go program's release from a tag: the archives and
packages, built twice to the same bytes, run on each system named, with the version's notes. A
program's own `release.yml` calls it with the tag, and publishes what it hands back in a job of its
own. The tag is released on proof, not on a new test run of the whole tree:

1. `guard` refuses a tag that is not a release: not `vX.Y.Z` or `vX.Y.Z-rc.N` (a test tag adds
   `-ci-test` or `-ci-test.N`), lightweight, off main ([validate-sha](validate-sha.md)), with no
   `<notes-dir>/<version>.md`, or not the latest version there.
2. `verdict` asks [tree-proof](tree-proof.md) for the green whole-tree run of the tag's tree among
   the caller's own runs. No test runs here.
3. `engine` builds what the caller names on each system's own runner, once for each build.
4. `build` and `rebuild` each build the release on a runner of their own; `build` checks what it
   made.
5. `install` runs what `build` made on each runner named; `os` runs the caller's tests on each
   runner named, the systems the whole-tree proof left out.
6. `check` holds the two builds to the same bytes, and uploads the assets and the notes as one
   artifact.

Nothing here writes: no cache, no release, no tag, no secret. The caller's `publish` job is the one
job with `contents: write`: it needs the call, takes the artifact and publishes it.

```
  v* tag ──► caller's release.yml ──► go-release.yml (contents: read, actions: read)
     guard:   settings ─► the tag (annotated) ─► validate-sha (on main) ─► notes ─► guard-command
     verdict: validate-sha ─► tree-proof (the tag's tree)
                │ red: a refused setting or tag, a commit not on main, no notes, no proof
                ▼ green
     engine <pass> <target>   (each target twice: build, rebuild)
                ▼
     build ─► install <os>          rebuild          os <os>
                ▼ all green (install and os: or not asked for)
     check: the two checksums files the same ─► artifact release-<tag>: assets/, notes.md
                ▼
  caller's publish job (contents: write): sha, asset count, gh release create, read back
```

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [The commands](#the-commands)
- [Outputs](#outputs)
- [Jobs](#jobs)
- [Failure messages](#failure-messages)
- [The workflow's own rules](#the-workflows-own-rules)
- [Tests](#tests)

## A caller

A program's `release.yml`, with its `publish` job as it is to be copied: the call's artifact,
checked against the commit the call proved and the number of assets it staged, published, then
read back. A release workflow pins the call by commit (`go-release.yml@<40-hex sha>`); `@main` is
shown here.

```yaml caller=tests/docs/callers/go-release.yml
# .github/workflows/release.yml: a Go program's release, built by birdtable/ci and published here.
# What each job does and every setting: birdtable/ci docs/go-release.md
name: release
on:
  push:
    tags: ['v*']
permissions:
  contents: read
  actions: read
jobs:
  release:
    uses: birdtable/ci/.github/workflows/go-release.yml@main
    with:
      tag: ${{ github.ref_name }}
      workflow-paths: '[".github/workflows/test.yml"]'
      proof-sources: batch,merge_group
      batch-branch: drain-*
      engine-targets: >-
        [{"target": "linux_amd64", "os": "ubuntu-latest"}, {"target": "linux_arm64", "os": "ubuntu-24.04-arm"},
        {"target": "darwin_amd64", "os": "macos-15"}, {"target": "darwin_arm64", "os": "macos-15"}]
      engine-command: task release-engine TARGET="$TARGET"
      node-version: '24'
      prebuild-command: task release-page goreleaser-bin
      build-command: SKEIN_PAGE_BUILT=1 .tools/bin/goreleaser release --clean --skip=publish
      check-command: task release-carries
      install: >-
        [{"os": "ubuntu-latest", "archive": "skein_linux_amd64.tar.gz"},
        {"os": "macos-latest", "archive": "skein_darwin_arm64.tar.gz"}]
      install-command: SKEIN_SMOKE_ARCHIVE="$DIST/$ARCHIVE" go test -count=1 -run '^TestTheReleaseArchiveRunsInAFreshHome$' ./internal/smoke
      os: '["macos-latest"]'
      os-command: go mod tidy -diff && go test -count=1 -timeout 45m ./...

  # The one job that writes: the call's artifact, at the commit the call proved, published as is.
  publish:
    needs: release
    runs-on: ubuntu-latest
    timeout-minutes: 10
    permissions:
      contents: write
    env:
      TAG: ${{ github.ref_name }}
      SHA: ${{ needs.release.outputs.sha }}
      COUNT: ${{ needs.release.outputs.asset-count }}
      MODE: ${{ needs.release.outputs.mode }}
      PRERELEASE: ${{ needs.release.outputs.prerelease }}
      GH_TOKEN: ${{ github.token }}
    steps:
      - uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
        with:
          name: ${{ needs.release.outputs.artifact }}
          path: release
      - name: the tag's commit and the assets, as the call proved them
        run: |
          set -euo pipefail
          now=$(gh api "repos/$GITHUB_REPOSITORY/commits/refs/tags/$TAG" --jq .sha)
          [ "$now" = "$SHA" ] || { echo "::error::$TAG is at $now, not $SHA, the commit the call proved"; exit 1; }
          got=$(find release/assets -type f | wc -l | tr -d ' ')
          [ "$got" = "$COUNT" ] || { echo "::error::$got assets downloaded, not the $COUNT the call staged"; exit 1; }
          (cd release/assets && sha256sum --ignore-missing -c checksums.txt)
      - name: publish
        run: |
          set -euo pipefail
          flags=(--verify-tag --title "$TAG" --notes-file release/notes.md)
          [ "$MODE" != test ] || flags+=(--draft)
          [ "$PRERELEASE" != true ] || flags+=(--prerelease)
          gh release create "$TAG" --repo "$GITHUB_REPOSITORY" "${flags[@]}" release/assets/*
      - name: read the release back
        run: |
          set -euo pipefail
          draft=false
          [ "$MODE" != test ] || draft=true
          gh release view "$TAG" --repo "$GITHUB_REPOSITORY" --json isDraft,isPrerelease,assets |
            jq -e --argjson d "$draft" --argjson p "$PRERELEASE" --argjson n "$COUNT" \
              '.isDraft == $d and .isPrerelease == $p and (.assets | length) == $n'
```

A test tag (`v1.4.0-ci-test`) runs the whole release and is published as a draft, which the
caller deletes; `-rc.N` is published as a pre-release.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `tag` | string | required | The tag to release: `vX.Y.Z` or `vX.Y.Z-rc.N`, with `-ci-test` or `-ci-test.N` for a test tag. |
| `workflow-paths` | JSON list | required | The caller's files whose runs can prove a tree ([tree-proof.md](tree-proof.md#inputs)). |
| `proof-sources` | string | `batch,push,nightly,merge_group` | As tree-proof's. |
| `batch-branch` | string | empty | As tree-proof's. |
| `pages` | string | `10` | As tree-proof's. |
| `notes-dir` | folder | `.changes` | Holds `<version>.md`, the version's notes under a `## ` heading. |
| `guard-command` | command | empty | More checks of the tag, at its commit, before anything is built. |
| `go-version-file` | file | `go.mod` | setup-go's. |
| `node-version` | string | empty | Sets up Node for `build` and `rebuild`, with no cache; empty sets up none. |
| `engine-targets` | JSON list | `[]` | `{"target": "<os>_<arch>", "os": "<runner>"}` for each part built on its own system; `[]` runs no `engine`. |
| `engine-command` | command | empty | Builds one target into `engine-path`. |
| `engine-path` | folder | `.tools/engine` | What `engine` uploads, and where `build` and `rebuild` put their pass's engines. |
| `prebuild-command` | command | empty | Runs before `build-command`. |
| `build-command` | command | required | Builds the release into `dist`, with `checksums` among the files. |
| `check-command` | command | empty | Checks what `build` made, before it is uploaded. |
| `dist` | folder | `dist` | Where `build-command` writes. |
| `assets` | globs, one a line | `*.tar.gz`, `*.zip`, `*.deb`, `*.rpm` | The files of `dist` that are released; each must be named in `checksums`. |
| `checksums` | file name | `checksums.txt` | The checksums file in `dist`, `<sha256>  <file>` a line; released with the assets. |
| `install` | JSON list | `[]` | `{"os": "<runner>", "archive": "<file>"}` for each system the archive is run on; `[]` runs no `install`. |
| `install-command` | command | empty | Runs the archive. |
| `os` | JSON list | `[]` | Runners `os-command` runs on; `[]` runs no `os`. |
| `os-command` | command | `go test -count=1 -timeout 45m ./...` | The tests for each runner of `os`. |
| `os-timeout-minutes` | number | `60` | The `os` job's timeout. |

## The commands

Each `*-command` is a bash script, run with `bash -euo pipefail -c` at the tag's commit. It
reaches its step through `env:` alone, never as `${{ }}` in the script, so the runner never reads
an input as code. These are the settings, and the names each one's script is given:

| Setting | Job | Its environment |
|---|---|---|
| `guard-command` | `guard` | `TAG`, `VERSION`, `MODE`; the script as `GUARD_COMMAND` |
| `engine-command` | `engine` | `TAG`, `VERSION`, `TARGET`; the script as `ENGINE_COMMAND` |
| `prebuild-command` | `build`, `rebuild` | `TAG`, `VERSION`; the script as `PREBUILD_COMMAND` |
| `build-command` | `build`, `rebuild` | `TAG`, `VERSION`, `GORELEASER_CURRENT_TAG` (the tag); the script as `BUILD_COMMAND` |
| `check-command` | `build` | `TAG`, `VERSION`, `DIST`; the script as `CHECK_COMMAND` |
| `install-command` | `install` | `TAG`, `VERSION`, `DIST` (build's files), `ARCHIVE`; the script as `INSTALL_COMMAND` |
| `os-command` | `os` | `TAG`, `VERSION`; the script as `OS_COMMAND` |

`GORELEASER_CURRENT_TAG` names the tag the run builds: without it GoReleaser asks git which tag is
on the commit, and a test tag and its release on one commit take each other's name.

## Outputs

| Output | Value |
|---|---|
| `sha` | The tag's 40-hex commit, checked on main and proved. |
| `version` | `vX.Y.Z` or `vX.Y.Z-rc.N`; a test tag's, without `-ci-test`. |
| `mode` | `release`, or `test` for a test tag, which the caller publishes as a draft. |
| `prerelease` | `true` for `vX.Y.Z-rc.N`, else `false`. |
| `proved-tree` | The tag's tree, which a green whole-tree run proved. |
| `proof-run` | The proving run's page. |
| `artifact` | `release-<tag>`, holding `assets/` and `notes.md`; empty unless `check` uploaded it. |
| `asset-count` | The number of files under the artifact's `assets/`, the checksums file with them. |
| `assets` | A JSON list of those files' names. |
| `ci-sha` | The commit of birdtable/ci the run used. |

## Jobs

Every job checks birdtable/ci out at `job.workflow_sha`, refusing a commit it cannot name, and the
caller's code only through validate-sha at the tag's commit, with `on-main: true`.

| Job | Runs when | What it does |
|---|---|---|
| `guard` | always | `go-lib/release-settings.sh` (the settings, and the plan), `go-lib/release-guard.sh tag` (from GitHub, so a private repository needs no credential in git), validate-sha with every commit and tag, `go-lib/release-guard.sh notes`, then `guard-command`. |
| `verdict` | `guard` is green | validate-sha, then tree-proof with `sha` and `tag-sha` the tag's commit. |
| `engine <pass> <target>` | `verdict` is green and `engine-targets` is not empty | setup-go with no cache, `engine-command`, and uploads `engine-path` as `engine-<pass>-<target>`. |
| `build` | `verdict` and every `engine` are green | validate-sha with every commit and tag, setup-go (and setup-node) with no cache, the `engine-build-*` artifacts into `engine-path`, `prebuild-command`, `build-command`, `check-command`; uploads the assets and the checksums file as `release-build`. |
| `rebuild` | as `build` | the same on a runner of its own, with the `engine-rebuild-*` artifacts and no `check-command`; uploads the checksums file as `release-rebuild`. |
| `install <os>` | `build` is green and `install` is not empty | `release-build` into `dist`, then `install-command` with the matrix's `ARCHIVE`. |
| `os <os>` | `verdict` is green and `os` is not empty | setup-go with no cache, then `os-command`, within `os-timeout-minutes`. |
| `check` | `build` and `rebuild` are green, and `install` and `os` are green or not asked for | `go-lib/release-check.sh`: the two checksums files the same, build's files held to it, each asset named in it; then `assets/` and `notes.md` (the notes without their heading) uploaded as `release-<tag>`. |

There is no gate: a red job is red on its own, and the caller's `publish` job needs the call.

## Failure messages

`guard` and `verdict` also give validate-sha's ([validate-sha.md](validate-sha.md#failure-messages))
and tree-proof's ([tree-proof.md](tree-proof.md#failure-messages)).

| Message | Why | What to do |
|---|---|---|
| `go-release: refused: <setting> ...` | a setting it cannot use: the message names it and what it takes | Fix the caller's `with:`. |
| `go-release: guard: refused: <tag> is not vX.Y.Z or vX.Y.Z-rc.N` | the tag's name | Tag `vX.Y.Z` or `vX.Y.Z-rc.N`, either with `-ci-test` for a test. |
| `go-release: guard: refused: <tag> is a lightweight tag` | `git tag` without `-a` | Delete it, and tag again with `git tag -a`. |
| `go-release: guard: refused: GitHub has no tag <tag> in <repo>` | the tag was deleted, or never pushed | Push the tag. |
| `go-release: guard: refused: no change notes for <version>` | no `<notes-dir>/<version>.md` at the tag's commit | Land the notes, then tag the commit that has them. |
| `go-release: guard: refused: <file> holds no notes under its heading` | the notes file is a heading alone | As above. |
| `go-release: guard: refused: <v> is later than <version> in <notes-dir>` | a later version's notes are already at the commit | Release the latest version, or tag an earlier commit. |
| `go-release: check: the two builds of <tag> differ` | the release does not build to the same bytes; the diff of the two checksums files is printed | Find what differs (a time, a path, an order) and make the build reproducible. |
| `go-release: check: build made no <checksums>` · `rebuild made no <checksums>` | `build-command` wrote no checksums file | Set `checksums`, or have the build write one. |
| `go-release: check: <file> does not hold to <checksums>` | a file changed after its sum was taken | Take the sums last. |
| `go-release: check: <file> is not named in <checksums>` | an asset the checksums file leaves out | Sum every asset, or narrow `assets`. |
| `go-release: check: build made no asset that assets names` | `assets` matches nothing | Fix `assets`. |

## The workflow's own rules

`go-lib/rules.sh` reads go-release.yml by go-lib.yml's rules
([go-lib.md](go-lib.md#the-workflows-own-rules)), with these differences:

- `permissions` holds `contents: read` and `actions: read`, once, at the top, and no job sets its
  own: nothing writes, and no secret is read;
- nothing runs `gh release`: publishing is the caller's job;
- `verdict` runs validate-sha before tree-proof, and no job checks out the caller's code but
  through validate-sha (go-lib's own checkout at `job.workflow_sha` aside);
- no job runs `test.sh`;
- each setup-go is given `cache: false` and each setup-node `package-manager-cache: false`;
- a `run:` script reads no `${{ }}`: every input, and every `*-command`, reaches it through `env:`;
- each job that runs `build-command` sets `GORELEASER_CURRENT_TAG` to `inputs.tag`;
- the jobs are `guard`, `verdict`, `engine`, `build`, `rebuild`, `install`, `os` and `check`, and
  their needs are: `verdict` needs `guard`; `engine` `[guard, verdict]`; `build` and `rebuild`
  `[guard, verdict, engine]`; `install` `[guard, build]`; `os` `[guard, verdict]`; `check`
  `[guard, build, rebuild, install, os]`;
- there is no `gate`;
- the file's first lines point to this page.

## Tests

`tests/release` holds `settings` (skein's settings give each engine target twice and the install
and os matrices; each bad setting is refused), `guard` (GitHub's answers recorded: an annotated
tag, a test tag and a candidate pass; a lightweight tag, a missing tag and a bad name are refused;
the latest notes pass, by version order), `check` (two same builds stage their assets and notes;
builds that differ, a changed file and an unnamed asset are red) and `rules` (the file keeps its
rules, and each broken copy is red, naming the rule), each green on the repository and red under
its planted break: `bash tests/run.sh release`. The canary calls the workflow on a tag this
repository never has, so GitHub reads the whole file and guard refuses the tag
([canary.md](canary.md)).
