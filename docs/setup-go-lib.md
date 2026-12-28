# setup-go-lib

`actions/setup-go-lib` is one setup step for a Go library's CI job. It sets up Go, restores the
module cache, the build cache and the tools built from source, and puts each tool the library's
`tools.lock` pins on PATH. `actions/setup-go-lib/save`, the job's last step, writes the cache, and
only from main's own commit: on a schedule or a dispatch the Go cache and the shared tools' entry, and on a
push the shared tools' entry alone ([go-tools.yml](go-tools.md)).

```
  setup-go-lib                                         setup-go-lib/save (last step)
  ────────────                                         ─────────────────────────────
  actions/setup-go (Go from go.mod, no cache of its own)  gate.sh: main? schedule or
  paths + key: scope · OS · arch · (packages) · Go ·      dispatch? checkout is the
               hash of every *.sum and tools.lock         run's own commit? not an
  actions/cache/restore (exact key, else newest of        exact hit already?
               the same parts before the hash)                │ yes        │ no
  tools.sh: each tools.lock line ──► BIN on PATH              ▼            ▼
     release binary: sha256 checked before it is opened  actions/cache/save  nothing,
     build: go install pkg@version, kept in the cache                       and why
  the setup's seconds ──► log and job summary
```

On main's push the gate says yes to the shared tools' entry alone, after a miss, and never to the Go cache. Every
other event, a push to another branch and a tag read the cache and never write it, so no branch's run can put
what main's runs then read.

## Use

```yaml
jobs:
  test:
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: birdtable/ci/actions/setup-go-lib@main
      - run: go test ./...
      - uses: birdtable/ci/actions/setup-go-lib/save@main
```

`tools.lock`, in the library's folder:

```
# <tool> <goos> <goarch> <sha256> <https url>, or <tool> build <package>@<version>
golangci-lint linux amd64 9b7fe6a6...ebcea https://github.com/golangci/golangci-lint/releases/download/...
govulncheck build golang.org/x/vuln/cmd/govulncheck@v1.9.0
```

A release line names a binary, or an archive (`.tar.gz`, `.tgz`, `.zip`) holding one file named
for the tool. A blank line, or one whose first word starts with `#`, says nothing. A tool with
release lines needs one for every system and architecture it runs on. A build line names a fixed
version, `vX.Y.Z` or a pre-release or pseudo-version: `latest`, `v1`, a branch or a bare commit is red,
since the cache would keep the first build of it. The cache keeps each built tool under its name, its
version and a hash of its package, so a line that builds it from another package builds it anew.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `working-directory` | path | `.` | the folder that holds the library's `go.mod` | the caller, when the library is not at the workspace's root | `go-run` |
| `go-version-file` | path | `go.mod` | a file actions/setup-go reads, in `working-directory`; with the default and no `go.mod` there, `go.work` is read | the caller, rarely | `go.mod` |
| `tools-lock` | path | `tools.lock` | a lock file in `working-directory`; a missing file is no tools | the caller, when its lock has another name | `tools.lock` |
| `scope` | string | empty (the job's id) | letters, digits, dot, dash, underscore | the caller, when two jobs should share an entry | `test` |
| `cache` | string | `read` | `read` (restore the cache), `off` (restore nothing: a cold build). Neither writes; only `setup-go-lib/save` does | the caller; go-lib.yml passes its own `cache` input | `off` |
| `cgo` | string | `false` | `true` (set `CGO_ENABLED=1` for the job's later steps; on Windows with no gcc on PATH, use the MinGW the image keeps or install MinGW 14.2.0 with choco, and put it on PATH; red on a Windows arm64 runner, which has no MinGW here), `false` (nothing) | the caller; go-lib.yml passes its own `cgo` input | `true` |
| `system-packages` | string | empty: none | Debian package names, one a line or separated by spaces, each `name` or `name=version`: on a Linux runner, `apt-get update` then `apt-get install --no-install-recommends` of exactly these, through sudo, before Go is set up, both from the system's own apt sources alone (`sources.list`, and `sources.list.d/ubuntu.sources` or `debian.sources`: a third-party list the runner comes with, such as `packages.microsoft.com`'s, is not read, so its outage is not red); two tries, each cut after 100 s ([go-lib's "System packages"](go-lib.md#system-packages)); red on a name that is not a Debian package name (before apt runs), a failed install, or two tries the clock cut. On macOS and Windows nothing is installed, and the step says so | the caller, which pins its own list; go-lib.yml passes its own `system-packages` input | `libgtk-3-dev libwebkit2gtk-4.1-dev` |
| `shared-tools` | path | empty: none | a folder inside `working-directory`, no `..`, no drive letter | a caller whose tasks look for their tools in the repository (go-lib.yml passes its `tools-bin`) | `.tools/bin` |
| `shared-tools-key-files` | list of paths | empty: `tools-lock` alone | plain files of `working-directory`, one per line or separated by spaces: no pattern, no `..`, no drive letter; a file that is not there is red | a caller whose lock holds release binaries that other files vouch for, such as a pin file or a module's sums (go-lib.yml passes its `tools-key-files`) | `tools.yaml tools/go.sum` |

`scope` keeps each job's builds apart: without it, a library's jobs on one system would share one
entry, and whichever saved first would leave the others its builds alone.

With `system-packages`, on Linux, the key also holds a hash of the installed versions of the packages named
there and of every installed `-dev` package, the runner image's own among them. Go's build cache does not see
a changed system header or pkg-config file, and would serve the build made with the old one. So the first run
after such a package changes starts cold, until main's next run that writes the cache; the step `paths` logs
how many packages went in, their versions and the hash. Without `system-packages` the key holds none of this.
A library with `cgo` and no `system-packages` builds against the image's own headers (libc's), and a change
to those is not seen: set `cache: off` for a run that must not reuse such a build.

setup-go-lib/save has no inputs.

## Outputs

| Output | Type | Values | Example |
|---|---|---|---|
| `go-version` | string | what `go env GOVERSION` prints | `go1.26.4` |
| `cache-hit` | string | `exact`, `partial` (a restore-key's entry), `miss`, or `off` when `cache` is `off` | `partial` |
| `tools-dir` | path | the folder that holds each tool, on PATH | `$RUNNER_TEMP/setup-go-lib/bin`, expanded |
| `shared-tools-hit` | string | `exact` (the folder came whole from the cache), `miss` (the release binaries were installed), `off` (`shared-tools` is empty, or `cache` is `off`) | `exact` |
| `saved` (save) | boolean | `true` when the save wrote the Go cache; it says nothing of the shared tools' entry | `false` |

The setup also sets `SETUP_GO_LIB_KEY`, `SETUP_GO_LIB_HIT` and `SETUP_GO_LIB_PATHS` in the job's
env, for the save to read.

## Jobs and when

Steps in the caller's own job, on Linux, macOS or Windows (Git's bash), x64 or arm64. The setup
runs first, after the checkout; the save runs last, only in a job that runs on main by schedule or
by hand at its own commit, or in go-tools.yml's on main's push. A job that checks out another commit, as a release tier does, still
runs the save: its gate sees the checkout is not the run's commit and writes nothing. A library
checked out in a subfolder is not seen by the gate, so such a job does not end with the save.

## What it needs from the caller

A checkout of the library, and `contents: read`. No secret and no token: the cache is the runner's
own, and every download is public over https.

## Failure messages

Each is `setup-go-lib::<message>`, and fails the step.

| Message | Why | What to do |
|---|---|---|
| `the scope <s> is not letters, digits, dot, dash and underscore` | `scope` has another character | Rename the scope. |
| `cache is <c>, not read or off` | `cache` has another value | Set `read` or `off`. |
| `<lock>:<n>: <name> is no tool's name` | the line's first word is not a tool name | Fix the name. |
| `<lock>:<n>: <pkg> names no version` | a build line has no `@<version>` | Pin the version. |
| `<lock>:<n>: <pkg> has no fixed version: vX.Y.Z, or a pre-release or pseudo-version` | a build line's version is not a full one: `latest`, `v1`, a branch, a bare commit | Name the full version; for a commit, the pseudo-version `go list -m <module>@<commit>` prints. |
| `dpkg lists none of system-packages and no -dev package as installed, so the cache key can't hold their versions` | the install was green, and dpkg knows of none of it | Name the real packages, not a virtual one. |
| `<lock>:<n>: go install <pkg> made no <name>` | the package builds no binary of the tool's name | Name the tool as its binary is named. |
| `<lock>:<n>: a line is <tool> <goos> <goarch> <sha256> <url>, or <tool> build <package>@<version>` | the line has another shape | Write it in one of the two shapes. |
| `<lock>:<n>: <want> is no sha256` | the fourth word is not 64 hex digits | Copy the sha256 from the release's checksums file. |
| `<lock>:<n>: <url> is not https` | the url is not https | Use the https url. |
| `<lock>:<n>: <name> for <goos>/<goarch> is sha256 <have>, and the lock says <want>` | the download is not what the lock pinned | Never just copy `<have>`: check it against the release's own checksums first. A release asset that changed is a reason to stop. |
| `<lock>:<n>: the download holds <k> files named <name>, not one` | the archive has no file of the tool's name, or more than one | Fix the tool's name or the url. |
| `<lock>: <name> has no line for <goos>/<goarch>` | the tool has release lines, none for this system | Add the line, or a build line. |
| `setup-go-lib/save::no setup-go-lib step ran in this job` | the save ran without the setup | Run setup-go-lib first in the same job. |

The save's reason is a log line, never a failure: `setup-go-lib/save: <event> on <ref> reads the
cache only`, `... checked out <sha>, not its own <sha>, and saves nothing`, `the cache has <key>
already`, `main's <event> writes <key>`, or `main's push writes no Go cache`. With `shared-tools` it goes on:
`main's <event> writes the shared tools, <key>`, or `the shared tools are <hit> and are not written`.

## Tests

standard-test.yml: `go-proc` sets go-proc up on Linux, macOS and Windows with
`testdata/go-proc.tools.lock`, runs each tool, and checks the save wrote nothing on a pull request;
`wrong-sha` is the same lock with one sha256 digit changed, which must be red for that reason;
`other-sha` runs the save's gate on main's ref with another commit checked out, which must save
nothing; `shared-tools` makes a miss and then an exact hit, and on a push to main the entry it hits is the one the
save wrote. `tests/actions/shared-tools-gate*.sh` hold the gate by event, ref and commit. The canary runs it on
go-run's main (`docs/canary.md`).
