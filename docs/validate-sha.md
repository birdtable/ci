# validate-sha

`actions/validate-sha` checks out a commit that a run's input names: a release tier's dispatch, or
a canary's. It refuses the input before anything is fetched unless the input is a full commit sha.
By default it also refuses a commit that is not on main. After the checkout it proves that HEAD is
that sha.

```
  sha input ──► 1 · run.sh before ──► 2 · actions/checkout ──► 3 · run.sh after ──► green
                 │  40 lower-case hex digits?   at the sha        HEAD is the sha?
                 │  on main? (refs/heads/main's
                 │  commit, then GitHub's compare
                 │  API, <main's head>...sha)
                 └─ red, with nothing fetched
```

A branch, a tag or a short hash can move, or name another commit than the one that was reviewed.
A full sha cannot. A commit that is not on main has not been through main's checks, so a job that
proves main's code must not run on it.

Main is read by its branch ref, `git/ref/heads/main`, and never by its name: GitHub resolves the name
`main` to a tag named `main` when the repository has one, and whoever pushes that tag chooses its
commit. The compare names main's head by its sha, so a tag named `main` changes nothing here.

It is red on:

- an empty input, a short hash, upper-case hex, a branch or tag name, or any other text;
- `on-main` set to anything but `true` or `false`;
- with `on-main: true`, a commit that is not main's head or behind it (ahead of main, or on another
  line), a sha the repository does not have, and any error from GitHub's API: a refused question is
  red, never green;
- a checkout whose HEAD is not the sha.

## Use

```yaml caller=tests/docs/callers/validate-sha.yml
on:
  workflow_dispatch:
    inputs:
      sha:
        description: the full sha of the commit on main to release
        required: true
        type: string

permissions:
  contents: read

jobs:
  release-tier:
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      # A commit of birdtable/ci's main, which Dependabot moves on.
      - uses: birdtable/ci/actions/validate-sha@077c7642edae75468549a600da9e600842b5730e # main
        with:
          sha: ${{ inputs.sha }}
          fetch-depth: 0
      # ... the tier's checks, at the sha ...
```

It takes the place of the job's own `actions/checkout`. The input reaches the scripts by `env:`
alone, never inside a `run:` block.

## Inputs

| Input | Type | Default | Allowed values | Who changes it | Example |
|---|---|---|---|---|---|
| `sha` | string, required | none | 40 lower-case hex digits, as git prints a commit sha | nobody: it is the dispatch's input | `${{ inputs.sha }}` |
| `on-main` | string | `true` | `true` or `false` | the repository, only for a job that must run on a commit not yet on main, such as a canary at a pull request's head | `false` |
| `fetch-depth` | number | `1` | as actions/checkout takes it: `1` is the sha alone, `0` is every commit and tag | the repository, when the job reads history or tags (a release's version) | `0` |

## Outputs

None. The log names the sha and, with `on-main: true`, where it is on main:
`validate-sha: <sha> is main's head` or `validate-sha: <sha> is on main, N commits behind its head`.
Its last line is `validate-sha: checked out at <sha>`.

## Jobs and when

It is the first steps of a job whose commit comes from an input. It runs on Linux, macOS and Windows
runners with bash, jq and the GitHub CLI, as GitHub's hosted images have them. The compare call
takes about a second.

## What it needs from the caller

- The job's token, which it uses by itself. To ask whether the sha is on main it needs
  `contents: read`, and nothing more. With `on-main: false` it asks GitHub nothing.
- With `on-main: false`, only the sha's form is checked, and the checkout fetches whatever GitHub
  serves for that sha, which can be a commit pushed only to a fork of the repository. That is
  what a pull request's head needs. Never pass `on-main: false` for an input of a job that
  releases or publishes.
- No secret. The checkout keeps no credentials (`persist-credentials: false`).
- The workspace: the checkout is at its root, as a job's own checkout would be.

## Failure messages

Each message is an `::error title=validate-sha::` line. The input is echoed only once it is known
to be 40 hex digits.

| Message | Why | What to do |
|---|---|---|
| `sha is empty: pass the full 40-hex commit sha` | no input | Pass the sha, e.g. from `git rev-parse <ref>`. |
| `sha is a short hash (N digits): pass the full 40-hex commit sha` | a short hash | Pass all 40 digits. |
| `sha has upper-case hex digits: pass it as git prints it, in lower case` | upper-case hex | Pass it in lower case, as git prints it. |
| `sha is not a commit sha (a branch, a tag or other text): pass the full 40-hex commit sha` | anything else, a second line included | Pass the commit's sha, not a ref. |
| `on-main is neither true nor false` | `on-main` is another value | Pass `true` or `false`. |
| `the repository is not owner/name` | `github.repository` is not owner/name | Nothing a caller passes: report it. |
| `<repo> has no branch main` | GitHub answered 404 for `refs/heads/main` | The repository's default line must be a branch named main. |
| `could not ask GitHub for main's head: <gh's error, cut and made printable as below>` | the API refused or failed | Fix the cause gh names and re-run. |
| `GitHub's answer for refs/heads/main names no commit` | the ref's object is not a commit, or the answer changed | Report it. |
| `<repo> has no commit <sha>` | GitHub answered 404 for the compare | Check the sha is this repository's, and pushed. |
| `<sha> is not on main (ahead): this job proves a commit on main alone` | the commit is on main's head plus commits main does not have, such as an open pull request | Land it first, then dispatch at the merged commit. |
| `<sha> is not on main (diverged): this job proves a commit on main alone` | the commit is on another line than main | Dispatch at a commit on main. |
| `could not ask GitHub whether <sha> is on main: <gh's error, its first 300 bytes, each control character a space>` | the API refused or failed: a rate limit, a token without `contents: read`, an outage | Fix the cause gh names and re-run. It is never passed over. |
| `GitHub's compare answer has no status this action knows: '<status>'` | GitHub's answer changed | Report it: the action needs to learn the new status. |
| `the checkout is at <head>, not <sha>` | the checkout ended at another commit | Report it: actions/checkout did not do what it was asked. |

## Tests

`tests/validate-sha/<name>.json` holds one case per rule: the input, `on-main`, and GitHub's answer
to the compare call, and to the `refs/heads/main` call when it is not go-proc's head (`tag-main`:
a tag named main whose compare by name would say `identical`; `no-main`, `main-refused`,
`main-not-commit`). The answers were recorded from birdtable/go-proc: its head, a commit 5 behind,
an open pull request's head (ahead), an older pull request's head (diverged), a sha it does not
have (404), and a rate-limit refusal with its user and request ids replaced. One answer is made:
an error holding escapes, a bell, a CR and a line of its own, each of which must reach the log
as a space.
`bash tests/run.sh validate-sha` (`tests/validate-sha/lib.sh`) runs `run.sh before` on each, with
a `gh` on PATH that gives the recorded answer. It checks the exit, the line, and that GitHub was
asked for main's ref and then the compare with the right paths, or not at all when the input is refused or `on-main` is
false. It also runs `run.sh after` in a scratch repository, at its HEAD
and at another sha.

standard-test.yml's `validate-sha` job runs the whole action against this repository in three
cases. `on-main` is this repository's first merged commit with `fetch-depth: 0`: green, with its
history. `off-main` is the pull request's head with `on-main: false`: green, with the sha alone.
`not-on-main` is the pull request's head with `on-main: true`: red, with nothing checked out. On
a push or dispatch, where the head is on main, `not-on-main` uses a sha the repository does not
have.
