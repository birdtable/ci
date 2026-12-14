# setup-node-npm

`actions/setup-node-npm` sets up Node at the release the caller names and restores npm's download
cache. It is the one Node setup of birdtable/ci's workflows: content.yml's js legs, and every job of
go-lib.yml, go-nightly.yml and go-release-proof.yml that runs `prepare`, when the caller sets
`node-version` or `node-version-file`. With neither set, those workflows run no Node setup at all, as
before.

```
  version.sh: node-version, or node-version-file's first word ──► a release (24, 24.11, 24.11.1)
     node-version-file: a regular file git tracks, inside the repository
  actions/setup-node (that release; no package-manager cache of its own)
  key: npm-<system>-<hash of the lockfiles, node_modules left out> · path: npm config get cache
  actions/cache/restore (the exact key, else the newest of the same system)   ── cache: off skips it
  hit: exact · partial · miss · off
```

It writes no cache. The workflow saves npm's cache itself, in a step of its own after the job's
npm install, from this action's `path` and `key`, and only on a push of the caller's default
branch, when `hit` is not `exact`. A composite action has no post step, so the save cannot live
here; and a save in the workflow's own file is one go-lib/rules.sh reads: go-lib.yml's npm save is
the one cache save that workflow makes, and its rule refuses it on any other run, with any other
path or key. So a pull request reads npm's cache and never writes it.

## Use

Inside birdtable/ci's workflows, from go-lib's own checkout at `job.workflow_sha`:

```yaml
      - name: set up Node and read npm's cache
        id: node
        uses: ./../../_temp/birdtable-ci/actions/setup-node-npm
        with:
          node-version-file: .nvmrc
      - run: npm ci
      - name: save npm's cache, on a push to the default branch alone
        if: steps.node.outputs.hit != 'exact' && github.event_name == 'push' && github.ref == format('refs/heads/{0}', github.event.repository.default_branch)
        uses: actions/cache/save@55cc8345863c7cc4c66a329aec7e433d2d1c52a9 # v6.1.0
        with:
          path: ${{ steps.node.outputs.path }}
          key: ${{ steps.node.outputs.key }}
```

A Go library's caller names its Node on go-lib.yml (`node-version-file: .nvmrc`), and its
`prepare` script runs `npm ci` and the build its tests read. See [go-lib.yml](go-lib.md).

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `node-version` | string | empty | a release, `24`, `24.11` or `24.11.1`, with no `v`: never a range (`24.x`, `>=24`), an alias (`lts/*`, `latest`) or a word. Not with `node-version-file`; one of the two is required | the caller, through the workflow's own `node-version` | `24` |
| `node-version-file` | path | empty | a regular file git tracks, written from the repository's root (no leading `/`, no `..`, no `\`), a link or a folder refused, whose first word is such a release, a `v` allowed (`.nvmrc`, `.node-version`). Not with `node-version` | the caller, through the workflow's own `node-version-file` | `.nvmrc` |
| `cache` | string | `read` | `read` (restore npm's cache), `off` (restore nothing). Neither writes | the workflow, which passes its own `cache` | `off` |
| `lockfiles` | glob | `**/package-lock.json` | the `hashFiles` pattern of the lockfiles npm installs from; `node_modules` is left out, so the key read before the install is the key the save writes after it | content.yml, one leg's `<dir>/package-lock.json` | `web/package-lock.json` |

## Outputs

| Output | Type | Values | Example |
|---|---|---|---|
| `node-version` | string | the release set up, without `v` | `24.11.1` |
| `key` | string | npm's cache key, `npm-<runner.os>-<hash>` | `npm-Linux-3f1c…` |
| `path` | path | npm's cache folder on this runner, as `npm config get cache` prints it | `~/.npm` on Linux and macOS, expanded |
| `hit` | string | `exact`, `partial` (a restore-key's entry), `miss`, or `off` when `cache` is `off` | `partial` |

## Failures

| Message | Cause | Fix |
|---|---|---|
| `setup-node-npm: neither node-version nor node-version-file is set` | the step ran with no Node named | set one; a workflow runs this step only when its caller sets one |
| `setup-node-npm: node-version and node-version-file are both set: set one` | both set | keep one. go-lib.yml, go-nightly.yml and go-release-proof.yml refuse this in their settings first |
| `setup-node-npm: node-version is '<v>', which is not a release such as 24 or 24.11.1` | a range, an alias, a `v` or a word | name the release |
| `setup-node-npm: node-version-file, <f>, is not a path inside the repository` | an absolute path, a `..` or a `\` | write it from the repository's root |
| `setup-node-npm: node-version-file, <f>, is not a regular file git tracks in the repository` | untracked, a link, a folder or missing | commit the file itself |
| `setup-node-npm: node-version-file, <f>, is not a regular file in the checkout` | the checkout's file is a link or is gone, though the index holds a file | check out the commit as it is |
| `setup-node-npm: node-version-file, <f>, holds no release such as 24 or 24.11.1 on its first line` | an alias (`lts/iron`), a range or an empty file | write the release |
| `setup-node-npm: cache is <c>, not read or off` | another `cache` value | `read` or `off` |
