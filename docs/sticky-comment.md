# sticky-comment.yml: one comment on a pull request, kept up to date

A reusable workflow that posts one comment to a pull request and edits that same comment on each
later call with the same header. It wraps
[marocchino/sticky-pull-request-comment](https://github.com/marocchino/sticky-pull-request-comment)
(MIT), pinned at v4.0.2's commit, `c3e6139e1aa911ef0265c0fbefdcf036f68acdfe`.

## Contents

- [A caller](#a-caller)
- [Inputs](#inputs)
- [What may write, and what it reads](#what-may-write-and-what-it-reads)
- [Refusals](#refusals)
- [Tests](#tests)

## A caller

[ref-against-base.md](ref-against-base.md#a-caller) has a whole caller: its `comment` job posts the
table that `ref-against-base.yml` uploads. The call is this:

```yaml
  comment:
    if: ${{ always() && github.event_name == 'pull_request' && needs.table.outputs.comment-artifact != '' }}
    needs: table
    uses: birdtable/ci/.github/workflows/sticky-comment.yml@383e7cf74137130f9ed07e93df96f70a707f09b2 # main
    permissions:
      pull-requests: write
    with:
      header: budget
      body-artifact: ${{ needs.table.outputs.comment-artifact }}
```

The grant is the call's: the file's top-level permissions are `{}`. [own-ci.md](own-ci.md) allows
`pull-requests: write` on a call of `sticky-comment.yml` at a full commit, and nothing more. It reads
the file at that commit and holds it to the rules below. Pin a commit of main, never `@main` in a
real file.

## Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `header` | string | required | The comment's key: the action writes it in a hidden line of the comment, and edits the comment that holds it. 1 to 64 of `A-Za-z0-9._-`. |
| `body` | string | empty | The comment's text. Give it or `body-artifact`, not both. |
| `body-artifact` | string | empty | An artifact of this run holding the comment's text as a file: 1 to 128 of `A-Za-z0-9._-`. |
| `body-file` | string | `comment.md` | The file in `body-artifact`: a plain name with no folder. |
| `pr` | string | empty | The pull request's number. Empty: the run's pull request. A push or a dispatch names one here. |

## What may write, and what it reads

- `check` holds no permission. It reads the header, the number, the artifact's and the file's names,
  and whether a body was given, never the body itself, and is red before anything is posted.
- `comment` is the one job that may write the pull request, and holds `pull-requests: write` and
  nothing else. It has no checkout step and no `run:` step: it downloads the artifact when one is
  named, and runs the action, both pinned by commit. No code of the pull request's runs with that
  token. The body, which a pull request's own code may have written, is a string the action posts,
  never run.
- The action finds its comment by the hidden line holding the header, and by an author equal to the
  token's own account. It never edits a comment anyone else wrote, though a pull request's text holds
  that line.
- On a fork's pull request GitHub gives the token no write, so the comment job fails there.

own-ci reads this file at the commit a caller pins, and is red when a job of it that writes asks for
more than `pull-requests`, has a checkout step, a `run:` step, a local action or a container, calls a
workflow, or names an action at anything but a full commit.

## Refusals

Each is one `::error title=sticky-comment::` line from `check`, before anything is posted.

| Message | Why |
|---|---|
| `header is not 1 to 64 of [A-Za-z0-9._-]` | a header the hidden line cannot hold as given |
| `body and body-artifact are both given: give one` · `neither body nor body-artifact is given: give one` | one body, from one place |
| `body-artifact is not an artifact name of [A-Za-z0-9._-]` · `body-file is not a file name of [A-Za-z0-9._-], with no folder` | a name it does not read |
| `no pull request: the run is not for one and pr is '<pr>'` | no number, or one that is not a number, printed with `?` for each other character |

## Tests

`canary-release.yml` calls the workflow on each push to birdtable/ci's main and by dispatch, as
[canary.md](canary.md) says. It cannot run on a pull request, since no workflow a pull request starts
in birdtable/ci may write. The own-ci suite (`bash tests/run.sh own-ci`, the `sticky-*` cases) judges
this file as it is and copies of it with a checkout, a `run:`, a local action, a called workflow, an
action at a tag, or a wider grant.
