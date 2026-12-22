# nightly-report

`actions/nightly-report` reports the nightly and keeps its schedule alive (SPEC.md, section 3:
"A red night is reported on one standing issue"). It writes, so it runs as a step of the caller's
own `report` job, with the caller's token, and never inside a shared workflow. It does two things:

- **The report.** A red night adds a comment to the repository's one standing issue, opening it, or
  reopening it when closed. A green night closes it. A green night over an unmoved main ran the
  vulnerability scan alone and proves nothing of the tree a red night named, so it writes nothing on
  the issue: the issue stays open until a night tests a moved main.
- **The keeper.** GitHub switches a schedule off after 60 days with no activity in the repository.
  When main's last commit is `keep-days` old (45 by default), the keeper enables the nightly's
  workflow again before that happens.

```
  caller's report job (issues: write, actions: write)
    1 · loaded-ref.sh   loaded at main or a 40-hex commit?           ── no ──► red, nothing written
    2 · report.sh       red night  ──► comment on the standing issue (open or reopen it)
                        green night ─► comment, close it
                        green, main unmoved ─► nothing
                        skipped    ──► nothing
                        keeper     ──► main's last commit ≥ keep-days old? enable the workflow
```

## Use

```yaml
  report:
    if: always()
    needs: nightly
    runs-on: ubuntu-latest
    permissions:
      issues: write
      actions: write
    steps:
      - uses: birdtable/ci/actions/nightly-report@main
        with:
          result: ${{ needs.nightly.result }}
          moved: ${{ needs.nightly.outputs.moved }}
          unused-skips: ${{ needs.nightly.outputs.unused-skips }}
          vuln: ${{ needs.nightly.outputs.vuln }}
```

The whole caller is in [go-nightly.md](go-nightly.md#a-caller).

## Called at main

A shared action that writes is called at `@main`, or at a full commit (SPEC.md, section 9). It reads that ref
itself, so nothing repeats it: the old `ref` input is deprecated, accepted and ignored, and a step
that still passes it gets a `::notice`. Its first step, `loaded-ref.sh`, reads the ref it was loaded at from
`github.action_path`: the runner unpacks an action into `_actions/<owner>/<repo>/<ref>/`. The step
takes the one segment after `_actions/<owner>/<repo>/`, never the path's last, which for this
action is its folder, `nightly-report`. It stops when any of these holds:

- that segment is empty, or neither `main` nor 40 hex: another branch, a tag, `Main`, a short sha;
- at `main`, the rest of the path is not this action's own folder, as for a branch named `main/x`;
- it differs from `github.action_ref`, where GitHub fills that in;
- the action was called by a local path (`./actions/...`).

So the action never runs at a ref that no review of main stands behind.

## Inputs

| Input | Default | Notes |
|---|---|---|
| `ref` | empty | Deprecated, accepted and ignored, with a `::notice`; removed in a later release. The commit is the one the action was loaded at. Drop it. |
| `result` | required | The nightly call's result: `success` (green), `failure` or `cancelled` (red), `skipped` (nothing). |
| `moved` | empty | The nightly's `moved` output. `false` with `success` writes nothing on the issue. Needed when `result` is `success`; empty is allowed on a red or skipped night, when the call stopped before it. |
| `vuln` | empty | The nightly's `vuln` output; `failure` is named in the comment. |
| `unused-skips` | empty | The nightly's `unused-skips` output. Each entry is a warning, a line of the job summary and a line of the comment, when one is written; none opens the issue. |
| `sha` | `github.sha` | The commit the night tested. |
| `mode` | `issue` | `issue` comments on the standing issue; `summary` writes the job summary alone; `off` neither. |
| `keeper` | `true` | `false` turns the keeper off. |
| `keep-days` | `45` | The age of main's last commit, in whole days under 60, from which the keeper enables the workflow. |
| `workflow` | the calling workflow's file | The nightly's file name under `.github/workflows`. |
| `token` | `github.token` | The caller's token. |

## Outputs

| Output | Value |
|---|---|
| `issue` | The standing issue's number, or empty when nothing was written. |

## The standing issue

The standing issue is the oldest issue that matches both of these:

- it was opened by `github-actions[bot]`;
- its body holds the marker `<!-- birdtable-ci nightly-report -->`.

Every other issue, and every pull request, is left alone. The first red night opens it, titled
`nightly: red`. Each comment names the night's commit and its run.

## What it needs from the caller

- `issues: write` for the report, and `actions: write` for the keeper, on the report job alone.
  With `mode: off` and `keeper: false` it needs neither.
- No secret.

## Failure messages

Each is an `::error` line.

| Message | Why | What to do |
|---|---|---|
| `nightly-report: refused: it was loaded at '<segment>', neither main nor a 40-hex commit: …` | the step's `uses:` line names another branch, a tag or a short sha | Call it at `@main`. |
| `nightly-report: refused: its path is not main's own actions/nightly-report: …` | the `uses:` line names a branch such as `main/x` | Call it at `@main`. |
| `nightly-report: refused: its path names no ref after _actions/<owner>/<repo>/: …` | the path is not the runner's usual | Report it. |
| `nightly-report: refused: it was loaded at <ref> but github.action_ref is '<ref>'` | GitHub disagrees with the path | Report it. |
| `nightly-report: refused: it was not loaded from a uses: line: …` | a local path | Call it as `birdtable/ci/actions/nightly-report@main`. |
| `nightly-report: refused: mode is not one of issue summary off` · `keeper is not true or false` · `result is '<r>', …` · `moved …` · `keep-days …` · `sha …` | an input | Pass a value the table above allows. |
| `nightly-report: GitHub did not list the repository's issues: …` · `… open the standing issue: …` · `… reopen issue #<n>: …` · `… comment on issue #<n>: …` · `… close issue #<n>: …` | the API refused, often a token without `issues: write` | Grant `issues: write` to the report job. |
| `nightly-report: GitHub did not name main's last commit: …` · `… enable <file> again: …` | the API refused, often a token without `actions: write` | Grant `actions: write`, or pass `keeper: false`. |

## Tests

`tests/actions` (`bash tests/run.sh actions`), each case green on the repository and red under its
planted break:

- `loaded-ref` (SPEC's `tests/actions/loaded-ref`) uses recorded `action_path` values:
  - another branch, a tag, an empty segment and a ref `github.action_ref` does not name each stop, with
    the reason;
  - `@main` and a full commit pass, Windows' backslashes included.
- `report` runs report.sh against a `gh` that records each call:
  - opening, reopening and closing the standing issue;
  - an issue without the marker, and a pull request, left alone;
  - `summary` and `off`;
  - the keeper at 45 days and at 44;
  - GitHub's refusal.
- `unmoved` runs report.sh on a night over an unmoved main: green, it writes nothing on an open
  standing issue; red, it comments; a green night with no `moved`, or a `moved` that is not `true`
  or `false`, is refused.
