# public-text

`.github/workflows/public-text.yml` is a check every public Birdtable repository runs on each pull
request. It reads the text the pull request would publish and is red when any of it holds text
that must stay private: a home folder path, a personal email address, a decision id, a plan,
milestone or bare decision id, a session link, an agent name, a private tracker's issue or a private
repository's url, or a secret that gitleaks finds.

```
  caller's pull request ──► caller's public-text.yml ──► birdtable/ci public-text.yml@main
                                                              │
     1 · name the check's own commit (job.workflow_sha) ◄─────┤
     2 · refuse any event but pull_request                    │
     3 · check out public-text/ at that commit                │
     4 · clone the pull request, no credential                │
     5 · fetch gitleaks, checked by sha256                    │
     6 · check.mjs: patterns.json + gitleaks over ────────────┘
           added lines, paths, branch name, title, body and their earlier revisions,
           each commit's message, identities and own patch
                     │
                     ▼
         red: one line per hit, its place and class, never the text;
              the names list's result is one line
```

What it reads, from the merge base to the head:

- the lines the diff adds, and the paths of the files it adds, changes or renames;
- the pull request's branch name (the event's `head.ref`);
- the title and the body, and every earlier title and body revision GitHub keeps;
- each commit's message, author and committer, and the commit's own patch, so a line a later
  commit removes is still read where it stays public. A merge's patch is its own lines alone.

The patterns are `public-text/patterns.json`, read at the commit the workflow was loaded from, so
the workflow and the files it reads are always one commit. The log names that commit first.

## Use

A caller calls it from a workflow file of its own, so an edit to the title or body runs this check
again and nothing else. It reads every push, a draft's too: it takes seconds, and the push hook's read of a push is not
the required check's:

```yaml caller=tests/docs/callers/public-text.yml
name: public-text
on:
  pull_request:
    types: [opened, edited, synchronize, reopened, ready_for_review]
# birdtable/ci's standard concurrency block, skein's: a newer run of a drain's ready pull request, or of
# a pull request labelled ci:full, cancels the older one; no other run is ever cancelled, and each
# group starts with this file's name. What it reads: birdtable/ci docs/own-ci.md
concurrency:
  group: >-
    ${{ github.event_name != 'pull_request' && github.ref_type == 'tag' && format('public-text-release-{0}', github.ref_name)
    || github.event_name != 'pull_request' && format('public-text-{0}', github.run_id)
    || github.event.action == 'labeled' && !contains(fromJSON('["ci:full","ci:os","ci:race-all"]'), github.event.label.name) && format('public-text-label-{0}', github.run_id)
    || github.event.action == 'edited' && !github.event.changes.title && !github.event.changes.body && format('public-text-unread-{0}', github.run_id)
    || startsWith(github.head_ref, 'drain-') && (github.event.pull_request.draft != true && github.event.action != 'synchronize' || contains(github.event.pull_request.labels.*.name, 'ci:full')) && format('public-text-{0}', github.ref)
    || !startsWith(github.head_ref, 'drain-') && contains(github.event.pull_request.labels.*.name, 'ci:full') && format('public-text-ci-full-{0}', github.ref)
    || format('public-text-{0}', github.run_id) }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' && (startsWith(github.head_ref, 'drain-') || contains(github.event.pull_request.labels.*.name, 'ci:full')) }}
permissions:
  contents: read
jobs:
  public-text:
    uses: birdtable/ci/.github/workflows/public-text.yml@main
```

The required check is then `public-text / public-text`. A caller whose tests start on other events,
such as a label, adds them to `types` so the check reads the head again when they come.

**No `if` on the event, at the caller's job or at this workflow's.** A caller's job skipped by its `if` never calls this workflow. Its check is named `public-text`, so the required `public-text / public-text` is missing at that head, and a re-run of an older run could stand for it. A job skipped inside this workflow would report `public-text / public-text` as skipped, and a ruleset takes a skipped required check as passed: an unread head could merge. A skip that passes without reading is fail-open, and one that fails is noise, so every push is read, a draft's too. Every run then reports the same name with a real result, and none can race another.

This repository calls it the same way, at `@main` and not from its own tree
(`.github/workflows/public-text-pr.yml`). A pull request here that edits `public-text.yml` or
`public-text/` is checked by main's copy, the check it would replace, so it cannot make its own
required check pass. The edited copy is proved by standard-test.yml's `public-text-test` job, which
runs `check.test.mjs`, and by the canary, which runs the edited workflow on the pull request
(`docs/canary.md`). It passes the names list to main's copy and to no other, and leaves
`names-required` off, since Dependabot's pull requests here get no secret: such a run says in its log
that it read no names, and reads the rest.

## Inputs

| Input | Type | Default | Meaning |
|---|---|---|---|
| `names-required` | boolean | `false` | A caller that holds the private names list turns it on, and a run with no list is then red, never a silent pass. Off, a run with no list says in its log that it read no names, and reads the rest, so a caller that doesn't pass the list is unchanged. |

## The names secret

| Secret | Required | Meaning |
|---|---|---|
| `names` | no | The private names list, **plain** (one regular expression a line, `#` comments and blanks ignored, matched without case: the file the fleet's names helper and `hatch leak --names-list-env` read), as **one line of base64**. In an entry a `^` is read as "no word character before here" and a `$` as "none after here", a word character being one of `A-Z`, `a-z`, `0-9` and `_`: `^quill$` is found in `a quill, b` and not in `quills` ("How an entry is read", below). A caller passes the organisation secret `PUBLIC_TEXT_NAMES`: `secrets: { names: ${{ secrets.PUBLIC_TEXT_NAMES }} }`. The operator sets it with `base64 < list \| tr -d '\n'`. |

A pull request from a fork or from Dependabot gets no secrets: with `names-required` its run is red with one line saying so.

**The names read.** With the list, the check reads every tracked file of the pull request's head whole and to its end, binaries included (no size cap, no skipped type, no chunks), every path, the branch name, the title, the body, each earlier revision, and each commit's message, author and committer, against every entry. Main's check read a pull request's added lines (`git diff --text`, `check.mjs` `diffFlags`), which has no list; and a patch of a binary is `Binary files differ` unless it is forced to text, so the names read does not rely on a patch: it reads the files at the head, which is also where a name must not be. It takes each file's bytes from git's objects and nothing is checked out, so no `.gitattributes` and no filter changes what is read. A link is read as its target, and a submodule holds no file. A name that an earlier commit added and a later one removed in a file is therefore not read (a squash merge publishes the same); the commit messages and identities are.

**The codes read.** A line of a text file, a path, a link's target, and a line of the branch name, the title, the body, a revision, and a commit's message and identities are read as they stand, and once more with their codes decoded. A line that holds a repeated mark is read a third time. A binary file is read as it stands. `hatch leak` decodes by the same rule: both tests hold one table of rows, `public-text/testdata/names-codes.json`. The codes are:

- a byte: `%HH`, `\xHH`, or `\` and one to three octal digits up to `\377`. Bytes side by side, in any of the three, are read together as UTF-8, and a byte that is part of no character there is the character of its number.
- a character: `\uHHHH`, two of them for a surrogate pair, `\u{H...}`, `\UHHHHHHHH`, `&#D...;`, `&#xH...;` or `&#XH...;`, up to 10FFFF, and `&sol;`, a slash.

A line is decoded once, from left to right: `%2578` is read as `%78`. A decoded line end is read as a space. Then every backslash directly before a slash is taken away, so `\/` is read as `/`.

The third reading is the same pass with each repeated mark read as one, however often it is repeated: `%2578` is read as `x`. A repeated mark is:

- a run of two backslashes or more before a code, the second half of a surrogate pair among them: `\\u0078`, `\\x78`;
- `%` with `25` once or more before two hex digits: `%2578`, `%252578`;
- `&` with `amp;` once or more before a numbered entity or `sol;`: `&amp;#120;`, `&amp;sol;`.

A name found in any of the readings is found. The classes of `patterns.json` read each line as it stands.

**A short match in a binary file.** In the content of a binary file, one with a NUL in its first 8000 bytes, a match of 5 characters or more counts wherever it stands. A shorter one counts when one of these holds: it stands in a run of text of 12 characters or more, its own among them; its run holds `tEXt` or `ustar` before it, whatever the run's length; or it fills a field, with two NULs or an end of the file on each side of it, where one NUL that is the file's first or last byte is enough. A run is printable ASCII, tabs and line ends, so it goes on over the end of a line; the match's own characters belong to it whatever they are. One NUL between two characters of a run joins them and is not counted, and two end the run. The check reads the first 8000 bytes itself, so no `.gitattributes` changes which files this is for. A match that does not count is no match, and the log says nothing of it. In a text file, a path, a link's target, the branch name, the title, the body, a revision, and a commit's message and identities, every match counts.

**The reader is this check's own,** not `hatch leak`'s: that reads a push's patches and refuses (exit 2) a commit that adds a large binary, which would make a pull request that adds a wasm file unreadable. It uses the same format.

**How an entry is read.** As a JavaScript regular expression, without case, against one line, path or name at a time, with the two anchors read as the `names` row says. An escaped `\^` or `\$`, and one in a set (`[^a]`, `[$]`), is the character or the set's own sign. `hatch leak` reads the list the same way: both tests hold one table of rows, `public-text/testdata/names-rows.json`. An entry is refused, exit 2, when it is no JavaScript expression, when it matches the empty text as it is read (`^$`), or when it holds one of these:

- a letter's escape other than `\b \B \d \D \s \S \w \W \t \n \r \f \v`, `\x` with two hex digits and `\u` with four, `\uD800` to `\uDFFF` aside: `\p{L}quill`, `\k<n>`, `\Aquill`;
- a group that sets a flag, on or off: `(?i)quill`, `(?-i:quill)`;
- a `[` in a set, which is written `\[`: `[[:space:]]quill`;
- a `]` that comes first in a set, which is written `\]`: `[]x]quill`, `[^]x]quill`;
- a set with `\w` and a character outside ASCII (`[\wé]`), with `\W` and a letter (`[\Wq]`), with `\w` and `\W`, or with `\-` at an end of a range (`[+-\-]`). The character or letter is one the set itself holds or spells as an escape, so `[\w\s-]`, `[\w.-]` and `[\W_]` are read;
- a `^` or `$` in a negative lookaround, at any depth: `quill(?!$)`;
- a `^` or `$` and a back reference in one entry: `(^quill)\1`.

In Actions the message says that a line of the list is refused, and neither which nor why. Anywhere else it gives the line's number and why, and nothing of its text. To see them, run the check from a clone of birdtable/ci on your own machine, with the plain list in a file outside every repository: `node public-text/check.mjs --patterns public-text/patterns.json --repo . --names-list <file>`. The list is read first, so a refused line is told whatever the clone holds.

**The list never reaches the log.** The secret is one line of base64, so the runner registers one mask for it and not one for each name: with a plain multi-line secret, a bare name would become a mask on every log line, and a pull request could test a guess by a file named after it (the `***` in a hit's path). A secret of more than one line is refused. One step, `check`, runs `public-text/run.sh`, which holds the secret in its own env (the runner prints a step's env in its header, so that one line's masking is relied on), decodes it to a file of mode 600 in `RUNNER_TEMP`, runs the check, and deletes the list in its own EXIT trap, red, green or killed; the list reaches no other step's env, no output, artifact or summary, and no shell tracing is on. The names list's result is one line, the `public-text names::` row of the Failure messages below, and exit 1. Another class's hit and the exception notice print a path as it stands, and `names read: <n> files, list present` says that the read ran. Every error is a fixed line: a file that cannot be read is named by no path. A list that cannot be read, is a hashed list, has a line that is refused, or holds no entry is exit 2 with one line that holds none of it. The check's `--exceptions` file applies to its own classes only, never to a name.

**What the read leaves out, and what it leaves open.** A name stored as UTF-16 or Latin-1 in a binary is not matched (each line is read as UTF-8). A red run tells a writer whether a guess is on the list, so only a branch of the repository itself can probe it: a fork's or Dependabot's pull request gets no secret and reads no names. Never run this on `pull_request_target`, and never pass the secret to a fork. The list's expressions run against text the pull request writes, so a backtracking entry can run until the job's timeout: that is red, not a leak.

## Outputs

None. The result is the job's own conclusion. The log and the job summary end with one line:
`public-text: no hits over ...` or `public-text: <n> hits (<class> <n>, ...) over ...`, which are the
hits of the patterns and gitleaks. The names list's result is one line of its own, above it.

## Jobs and when

One job, `public-text`, on `ubuntu-latest`, on every `pull_request` event the caller's file names,
in under a minute. It runs on `pull_request` only, never `pull_request_target`.

One run at a time for each caller's workflow and ref. The workflow sets its own `concurrency`, with the group `public-text-<calling repository>-<calling workflow's name>-<ref>` and `cancel-in-progress: true`. A later push or edit cancels the run still in progress, so a caller needs no group of its own for this check; one it keeps does no harm, as its group is never this one.

## What it needs from the caller

- `permissions: contents: read`, and nothing more. The job's own token reads the pull request's
  earlier titles and body revisions from GitHub's GraphQL API, which needs no other permission.
- No secret, unless it holds the private names list: then `names` (above) and `names-required: true`.
  A run that cannot read the earlier revisions is red, never read as clean.
- A public repository: the pull request is cloned without a credential, so a private caller's run
  is red. A private or internal repository does not call it: its text is not published, and the job
  keeps no `if`, as a required check reads a skip as passed. A repository made public after it was
  private was never checked while private: read its history, branch names and pull requests before
  the visibility changes.

It runs nothing from the pull request: git reads the clone, and check.mjs and gitleaks read text.
The title and body reach the check through the event's file, never through an expression in a
script and never through env, which the runner prints.

## Patterns

| Class | Red on | Who changes it |
|---|---|---|
| `home` | a home folder path | this repository, by pull request, with a test in `check.test.mjs` |
| `email` | an email address that is neither a no-reply one nor a reserved name | the same |
| `decision` | a decision id | the same |
| `session` | a session link or id | the same |
| `agent` | an agent name | the same |
| `private` | a private tracker's issue or a private repository's url | the same |
| `plan` | a plan id, `g<n>.<n>` | the same |
| `milestone` | a milestone id, `G<n>`, but not a gosec rule id (`G` and 100 to 799); a gosec group, `G` and one digit, is red | the same |
| `bare-decision` | a bare decision id, `D<n>`, but not a code point (`U+` right before it) | the same |
| `secret` | what gitleaks 8.30.1 finds | the gitleaks pin, in `public-text.yml` and standard-test.yml together |

gitleaks reads each file of a diff on its own, so a rule's keyword in one file never arms it on
another. Before it reads any text, the commit of a pin is masked: the 40 hex digits after the `@` of a
line that is `uses: owner/repo@<sha>`, with or without a path or a list dash, and nothing else on
that line. A pin with any other ref, and 40 hex digits anywhere else, are read as they are.

gitleaks is started once for each of its three configs, not once for each text: a start costs far more
than the reading, and a pull request of many commits has thousands of texts (a file's added lines, in
the diff and in each commit's patch, and each message). Each text is a file named by a number, in a new
folder outside the clone that is removed when the step ends and is never uploaded. A text of 100,000
bytes or less, with the two lines below, is one file, which gitleaks reads uncut. A longer one is
several overlapping files of that size or less, each with the two lines. A piece starts and ends where a
line does when a line starts near enough, and otherwise inside a line, never inside a character. What two
pieces both find is one hit, at the text's own line, and the output says `<text> is long, so gitleaks
read it in <n> overlapping pieces`.

gitleaks is given every text between two fixed lines of the check's own: a first line, `public-text: the
input begins on the next line`, and a last one, `public-text canary, the last line of every input`.
Each of the three configs holds the rule `public-text-canary`, which finds that last line. Its finding
on the last line is the proof that gitleaks read the text to its end, and each piece of a long text has
to show its own, so a text without it is never read as clean: the check fails closed, naming it. Line numbers are the text's own, and the canary's
findings are never hits, wherever its line is.

`decision` lets by a `CMD` id with `GM-` or `OC-` right before it: those are a public linter's rule ids.
A bare one, one after any other prefix, and any other decision id after those two are hits.

A class has a `pattern`, its `flags`, and an optional `allow` pattern for the matches it lets by.
`home` finds a path under `/Users/`, `/home/`, `\Users\` or a drive's `Users`, JSON's escaped slashes
included, also one that ends at the account name. After `/users/` or another spelling of the two folders
with slashes alone, a separator must follow the name, so a route such as a list of users is let by.
It also finds five forms that start before the folder: `/c/Users/<name>`, `/mnt/c/Users/<name>`, `/cygdrive/c/Users/<name>`,
`\\server\Users\<name>` and `..\..\Users\<name>`. In these `Users` has a capital `U`, and a file in a source folder
named `Users` that a relative Windows path reaches, `..\Users\` and the file's name, is a hit too.
It lets by the account names an example may use: `someone`, `me`, `test`, `x`, `user`, `you`, `<user>`,
`<name>`, a shell variable and dots alone. Each is let by as a whole name, with any closing punctuation
behind it. It also lets
by the temp folder, `AppData\Local\Temp`, of the account `runneradmin` or its short form `RUNNER~1`, and
any path in it. Each folder is read by its whole name, which ends at a slash, a space, a quote, a
backtick, a colon or the line's end. Any other path is a hit, a one-letter account's too: write
`<user>` for the account, `runner` among them.
A class may also have `allowLine`: whole lines, anchored by `^` and `$` and matched with case, on
which the class finds nothing. `email` has one: Dependabot's sign-off trailer, as one whole
line, `Signed-off-by: dependabot[bot] <...>` with GitHub's public support address between the
brackets (the exact line is in `patterns.json`), so a Dependabot pull request is not red on it.
That address anywhere else, under another name, or with anything more on the line, stays a hit.
A class may also have `binaryLine`, written as `allowLine` is, which applies only to the lines a
diff adds to a file whose new content git calls binary, in the head diff and in each commit's patch: a
NUL in its first 8000 bytes, at the head or at that commit. `git diff --numstat` names the files, read with the empty
tree's attributes, so a pull request's own `.gitattributes` cannot call a text file binary; it names a
file when either side is binary, so the check then reads the new side from git's objects. A text file that takes
the place of a binary one is read as a text file by every class, and so is one that cannot be read or whose path holds U+FFFD.
When a commit adds a line to a text file and a later one makes that file a binary one that keeps the line, the
line is read in the first commit's patch as a text file's, so a class that also reads it in the binary file names it twice.
The other way round, a line added while the file was binary is not read again when the file becomes text.
`binaryLine` never applies to a text file's line, a path, the branch name, the title, the body, a
revision, a commit's message or identities, or a `--texts` entry. `plan`, `milestone`,
`bare-decision`, `agent` and `decision` have one. `milestone`'s lets by every such line, so a milestone id
in a binary file's content is no hit, in its real text too: any file with a NUL in its first 8000 bytes. The other four let by only a line that holds a byte text never has, a C0
control other than tab and the line breaks, DEL, or U+FFFD, which is how the diff's `--text` reads a binary file such as a PNG.
The same bytes anywhere else let nothing by: a body line with a milestone id and a U+FFFD is a hit.
`milestone` and `bare-decision` also have an `allowLine`: a Go checksum line, a module, a
version, an optional `/go.mod` and an `h1:` hash, with nothing more on the line, where the base64
of a hash can hold one.
Compressed bytes hold an id of three or four bytes by chance, a longer one hardly ever, and a
compiled file holds real text. So `agent` lets by only `W-<n>` on a line with such a byte, and `decision` only an
id of one digit: a line that also holds any other agent name, or a decision id of two digits or
more, has all its hits of that class. `home`, `email`, `session` and `private` read a binary file's
line as any other. The private names list has a rule of its own for a short match in a binary file
("The names secret").
Each new allow entry is asked for and ruled before it lands.
A new pattern lands with a test that it is red on what it is for and green on a near miss. A lookahead or
lookbehind in it holds no group: `hatch leak` reads the same file, and skips a line fast only when it can cut those out.
A pattern's time grows with a line's length, never with its square: a test reads one unbroken run of 1 MB through
every class. So `email` reads at most 8 characters before the `@`. An allow entry that gives a name of 8
characters or more whole needs that number raised above its length, or it never matches.

## Texts mode

`check.mjs --patterns <patterns.json> --texts <texts.json>` checks texts that are not a pull
request's: a JSON list of one or more entries, `[{"place": "...", "text": "..."}]`. Each text is read
line by line by the classes of `patterns.json`, gitleaks aside, with each class's `allow` and
`allowLine`. A hit prints one line, `<place>, line <n>: <class>, <what>`, and never the text it
matched. A place that itself holds a hit is printed as `entry <n>'s place`.

| Exit | When |
|---|---|
| 0 | no entry holds a hit, and nothing is printed |
| 1 | an entry holds a hit |
| 2 | a usage, parse or patterns error: no `--patterns`; `--repo`, `--gitleaks`, `--exceptions` or `--names-list` beside `--texts`; a file that is not JSON; an empty list or no list; an entry that is not an object, has no place or no text, or whose place holds a line break or a control character, starts with `::` or holds `##[` anywhere; a patterns file that is not JSON or not patterns |

An error is one fixed line that ends `so nothing was checked` and quotes none of either file, so a
texts or patterns file that cannot be parsed is never echoed. `--texts` reads no names list: it is
refused, not read, beside it. In Actions it reads no event and no token, so it answers the same on
any event. A place is printed as it is given, and neither gitleaks nor the names list reads it, so
the caller builds places that hold nothing private: a commit's sha, a file's path in the
repository, a fixed word.

## Exceptions

A file whose bytes the patterns read wrongly (a compiled program's string table that holds three
adjacent strings that read as an address) is recorded in `public-text/exceptions.json`, in this
repository, by pull request: never in the caller, and never as a pattern that skips a kind of file.
An exception holds the repository (as `GITHUB_REPOSITORY` names it), the path, the sha256 of the
file's bytes and a reason, and is read for all of them together: the file's added lines are not read
where the file is that repository's, at that path, with exactly those bytes, as it is at the commit
that adds the lines (the head, and each commit of the pull request in turn). A change of one byte is a
different sha256, so it voids the exception and every line of the file is read again, as is the same
file in another repository or at another path. The file's path is still read. The log names each
exception it applied, with its reason, as a notice. A new one lands with the sha256 taken from the file
at the commit and, where a manifest pins the file's digest, checked against it. One other case is
recorded the same way: published licence texts, held word for word as their publishers wrote them,
whose addresses are read rightly and are meant to be public. Each address is checked against the
package it comes from before the entry lands.

## Failure messages

A hit is printed as `public-text <class>::<place>: <what>`: its place is a file and line, the
branch name, the title, a line of the body, an earlier revision, or a commit and line. The text it matched is never
printed, so the log does not publish it a second time.

| Message | Why | What to do |
|---|---|---|
| `public-text <class>::<place>: <what>` | the place holds text of that class | Remove it from the place: a new commit for a file, an edit for the title or body, a new branch (and pull request) for the branch name. A hit in a commit's message or patch, or in an earlier revision, stays public: rewrite the branch's history only if the repository allows it, else close the pull request and open a new one. |
| ``public-text names::the private names list refuses this pull request; run `hatch leak` on your own machine to see where`` | the names list's result is one line, and it is this one | Run `hatch leak` on your own machine, which shows where, and change that place as in the row above. |
| `a line of the private names list is refused, so nothing was checked; run public-text/check.mjs with --names-list on your own machine to see which` | an entry of the list is one this check does not read ("How an entry is read", above) | Whoever holds the list runs the command given there, which names the line by its number, and writes the entry another way. |
| `the check cannot name its own commit: ...` | the workflow was not loaded from birdtable/ci at a full sha | Call it as `birdtable/ci/.github/workflows/public-text.yml@<ref>`, never from a copy. |
| `public-text runs on pull_request only, and this run is <event>` | the caller's file runs it on another event | Run it on `pull_request` alone. |
| `the check could not run, so nothing was checked: <reason>` | git, gitleaks or GitHub's API failed | Re-run the job; if it stays red, read the reason. Nothing was checked, so it is never passed. |
| `the check could not run, so nothing was checked: the pull request's earlier revisions were not read` | the GraphQL read failed | Re-run the job. |
| `the check could not run, so nothing was checked: gitleaks did not read <text> to its end, so it was not checked` | gitleaks gave no canary finding on the last line of that text, or of a piece of it: a file by its number in the diff or a commit's patch, the title, the body, the branch name or a message | Nothing was checked, so it is never passed. Tell the owners of birdtable/ci, with the run's url. |
| `the pull request's <base or head> is not a full commit sha` | the event's file is not a pull request's | Run it on `pull_request` alone. |

## Tests

`public-text/check.test.mjs` runs `check.mjs` against small repositories built for each test, with
gitleaks when `GITLEAKS` names it. standard-test.yml runs it as `public-text-test`, with the
gitleaks public-text.yml fetches; a test holds the two pins the same. The workflow itself runs on
every pull request here twice: main's copy as the required check, and this head's copy in the
canary.

`.github/workflows/public-text-cancel.yml` proves GitHub honours that group in a called workflow. It calls this head's copy on each push and each edit of a pull request here, and sets no concurrency of its own. Its job is `public-text-cancel` and never `public-text`, the required check's name, which `public-text-pr.yml` alone reports, from main's copy. When two runs fall on one pull request's ref, the first run's job is cancelled, and GitHub names the group as the reason.
