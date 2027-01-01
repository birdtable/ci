#!/usr/bin/env bash
# own-ci: a repository's workflows are thin callers of birdtable/ci. Its page: docs/own-ci.md.
#
# Every job of every file in .github/workflows is a call (a job-level uses: of
# birdtable/ci/.github/workflows/) or one of the standard's two jobs, whose steps are each a uses: of
# birdtable/ci/actions/verdict or actions/nightly-report. Anything with steps of its own is red. So
# is a permission to write, but for a call of go-release.yml (contents alone, or the three contents,
# id-token and attestations, in a file that never runs on a pull_request), a call of tag-push.yml (contents, pull-requests), which never runs on a
# pull_request, a call of sticky-comment.yml (pull-requests), whose file at the ref called is read and is red when a job of it that writes checks
# out, runs a script or asks more, a call of npm-release.yml (id-token), and the nightly's report job
# (issues, actions). Every call and action of birdtable/ci is at main, exactly as written, or at a
# 40-hex commit of main; any other ref is red (SPEC section 9 says what protects main). The two
# jobs hold no other key (an env: would reach the action's shell), a file has no env: or defaults:,
# states its permissions, and has the standard concurrency block of concurrency.yml, named for the file.
# No expression reads a secret, but those a call's secrets: may pass, each held to its value.
# A test caller (a call of go-lib.yml or content.yml) has the on: and if:s of test-caller.yml, but in a file of content.yml calls run by
# dispatch alone, and in a private repository (PRIVATE=true): there, one that runs on a pull request or in the merge queue has no if: on its
# call and always() alone on its verdict job, and any other is not read. A long run starts on a schedule or by dispatch
# alone. An on: that still has labeled is taken too, and a verdict step's other-label: is red on every
# caller. Red too on anything it cannot read.
# A call that turns the secrets scan off or names it another rules file is not red: a warning and the
# job's summary name the file, the job, the setting and its value. A second file that reports a required
# check is red, and so are a job whose name: is an expression, which could be one, and a job verdict that a
# workflow_dispatch can start, but in a private repository's file that no pull request and no merge queue starts.
# In (environment): WORKFLOWS_DIR, a folder of workflow files to read; when unset they are read from
# the REPO (GITHUB_REPOSITORY) at REF (GITHUB_SHA; empty: its default branch) with gh api, which
# needs GH_TOKEN with contents: read. NONE_OK=true (the sweep) makes a repository with no workflow
# folder green. Needs yq (mikefarah, v4) and jq. Out: one line per broken rule, and exit 1 on any.
set -euo pipefail
shopt -s nullglob

red() {
  echo "::error title=own-ci::$*"
  exit 1
}

command -v yq >/dev/null || red "yq is not on PATH: run the verdict job on ubuntu-latest"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

dir=${WORKFLOWS_DIR:-}
if [ -z "$dir" ]; then
  repo=${REPO:-${GITHUB_REPOSITORY:-}}
  ref=${REF-${GITHUB_SHA:-}}
  [[ $repo =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || red "no repository to read"
  query=${ref:+?ref=$ref}
  dir=$tmp/workflows
  mkdir "$dir"
  if ! entries=$(gh api "repos/$repo/contents/.github/workflows$query" --jq '.[] | "\(.type) \(.name)"' 2>"$tmp/err"); then
    # The sweep meets repositories with no workflow at all; a verdict job runs from one.
    if [ "${NONE_OK:-}" = true ] && grep -q 'HTTP 404' "$tmp/err"; then
      echo "own-ci: green: no workflow"
      exit 0
    fi
    red "cannot read the workflows of $repo: the job needs contents: read"
  fi
  while read -r type name; do
    case $name in *.yml | *.yaml) ;; *) continue ;; esac
    [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || red "a workflow's file name holds a character this check does not read: rename it"
    [ "$type" = file ] || red "$name is not a plain file"
    gh api -H 'Accept: application/vnd.github.raw' "repos/$repo/contents/.github/workflows/$name$query" >"$dir/$name" ||
      red "cannot read $name of $repo"
  done <<<"$entries"
fi

files=("$dir"/*.yml "$dir"/*.yaml)
[ "${#files[@]}" -gt 0 ] || red "no workflow file to read"

# An alias is followed, so a job built from one is judged as GitHub runs it. A merge key (<<) is red in any
# spelling, before the aliases are followed: what it merges is not in the file as this check reads it. So is an
# alias in a key's place, which can spell one.
: >"$tmp/all"
for f in "${files[@]}"; do
  name=${f##*/}
  [[ $name =~ ^[A-Za-z0-9._-]+$ ]] || red "a workflow's file name holds a character this check does not read: rename it"
  merged=$(yq '[... | select(is_key and (kind == "alias" or . == "<<")) | line] | .[]' "$f" 2>/dev/null) || red "$name: not YAML this check can read"
  [ -z "$merged" ] || red "$name: line ${merged%%$'\n'*}: a merge key (<<), or an alias for a key: write the keys out"
  doc=$(yq -o=json 'explode(.)' "$f" 2>/dev/null) || red "$name: not YAML this check can read"
  jq -e -s 'length == 1 and (.[0].jobs | type == "object" and all(.[];
      type == "object" and ((.steps // []) | type == "array" and all(.[]; type == "object"))))' \
    >/dev/null 2>&1 <<<"$doc" || red "$name: not one workflow with jobs"
  jq -e '.jobs | keys | all(.[]; test("^[A-Za-z_][A-Za-z0-9_-]*\\z"))' >/dev/null <<<"$doc" ||
    red "$name: a job id is not [A-Za-z_][A-Za-z0-9_-]*"
  jq -c --arg file "$name" '{file: $file, keys: keys, on: .on, permissions: .permissions, concurrency: .concurrency, jobs: .jobs, doc: .}' <<<"$doc" >>"$tmp/all"
done

# The standard concurrency block: concurrency.yml, beside this script, holds the one value a
# caller's top-level concurrency: may have, with @FILE@ read as the caller's file name without .yml or
# .yaml, so no two files of a repository share a group. It is compared as parsed, so a caller may fold
# or quote it as it likes. tools/callers writes it from the same file.
stdfile=${CONCURRENCY_FILE:-${BASH_SOURCE[0]%/*}/concurrency.yml}
std=$(yq -o=json -I=0 '.concurrency' "$stdfile" 2>/dev/null) || red "cannot read the standard concurrency block, $stdfile"
jq -e 'type == "object" and (.group | type == "string" and contains("@FILE@"))' >/dev/null 2>&1 <<<"$std" ||
  red "the standard concurrency block, $stdfile, has no group named for its file"

# The test caller's shape: test-caller.yml, beside this script. A file that calls go-lib.yml or
# content.yml has its on: (on-tags: when it has a job named tag), its call's if: and its verdict job's
# if:. The on: with labeled (on-old, on-tags-old) is taken too, under the same if:. Both if:s
# run nothing in a private repository, so with PRIVATE=true (the verdict action passes the repository's own
# visibility) a test caller is not held to this shape but to private_shape's, below.
tcfile=${TEST_CALLER_FILE:-${BASH_SOURCE[0]%/*}/test-caller.yml}
tc=$(yq -o=json -I=0 '.' "$tcfile" 2>/dev/null) || red "cannot read the test caller's shape, $tcfile"
jq -e 'type == "object" and all(.["on", "on-tags", "on-old", "on-tags-old"]; type == "object")
    and all(.["ci-if", "verdict-if"]; type == "string")' >/dev/null 2>&1 <<<"$tc" ||
  red "the test caller's shape, $tcfile, lacks one of its keys"
case ${PRIVATE:-false} in
true | false) ;;
*) red "PRIVATE is '${PRIVATE}', not true or false" ;;
esac

# The workflows deferred for now: own-ci-exceptions.txt, beside this script, names each by repository,
# file and the sha256 of its bytes, "<owner>/<repository> <file> <sha256>", one a line. A caller has no
# input for it: the list is this repository's. An excepted file is not judged as a caller, but it is
# still read as YAML, and red on pull_request_target or workflow_run. The pin is to its content: a
# deferred file that changed is judged as a caller, which is red, and says its entry needs a change
# here. The repository is GITHUB_REPOSITORY, which no job can set, never REPO.
self=${GITHUB_REPOSITORY:-}
exfile=${EXCEPTIONS_FILE:-${BASH_SOURCE[0]%/*}/own-ci-exceptions.txt}
excepted='[]'
changed=''
if [ -n "$self" ] && [ -r "$exfile" ]; then
  self_lc=$(tr '[:upper:]' '[:lower:]' <<<"$self")
  while read -r f; do
    name=${f##*/}
    want=$(awk -v r="$self_lc" -v n="$name" 'NF == 3 && $1 !~ /^#/ && tolower($1) == r && $2 == n { print $3; exit }' "$exfile")
    [ -n "$want" ] || continue
    have=$(shasum -a 256 "$f" | cut -d' ' -f1)
    if [ "$have" = "$want" ]; then
      excepted=$(jq -c --arg n "$name" '. + [$n]' <<<"$excepted")
      echo "own-ci: $name is a deferred workflow of $self, as pinned, and is not read as a caller"
    else
      changed+="${changed:+$'\n'}$name: a deferred workflow of $self that is not the file its entry pins: it is judged as a caller, and its entry in own-ci-exceptions.txt changes only by a change to birdtable/ci"
    fi
  done < <(printf '%s\n' "${files[@]}")
fi

report=$(jq -r --argjson exc "$excepted" --argjson std "$std" --argjson tc "$tc" --arg private "${PRIVATE:-false}" '
  # The path is read in lower case, the ref as written: GitHub'\''s refs are case-sensitive.
  def uses: (.uses // "") | tostring | (index("@")) as $i
    | if $i == null then ascii_downcase else (.[:$i] | ascii_downcase) + .[$i:] end;
  # The one ref test: main as written, or a 40-hex commit. A branch, a tag, Main, an upper-case or a
  # short sha is neither.
  def at: "@(main|[0-9a-f]{40})\\z";
  # The events a workflow runs on, whether `on:` is a name, a list or a map.
  def events: (.on // empty) | if type == "string" then [.] elif type == "array" then . elif type == "object" then keys else [] end;
  # A key or scope is printed only when it is a name GitHub could give.
  def named: if test("^[a-z-]+\\z") then . else "?" end;
  # The scopes a permissions: asks to write, [] when none.
  def writes:
    .permissions as $p
    | if $p == null or $p == "read-all" then []
      elif ($p | type) != "object" then ["all"]
      else [$p | to_entries[] | select(.value != "read" and .value != "none") | .key | named]
      end;
  def steps_all(re): (.steps // []) as $s
    | (has("uses") | not) and ($s | length) > 0 and all($s[]; (has("run") | not) and (uses | test(re)));
  def standard: steps_all("^birdtable/ci/actions/(verdict|nightly-report)" + at);
  # What the standard'\''s own two jobs may hold. An env:, a container: or a shell setting would run the
  # repository'\''s own code inside the action'\''s bash, so every key not listed here is red.
  def more:
    ((keys - ["if", "name", "needs", "permissions", "runs-on", "steps", "timeout-minutes"]) +
      ([.steps[] | keys[]] | unique - ["id", "if", "name", "uses", "with"])) | map(named);
  # A call holds no more either. A shared workflow runs with GITHUB_TOKEN alone, but for go-release.yml,
  # which reads private modules with an app'\''s id and key, passed by those two names and no other.
  def call_more: (keys - ["concurrency", "if", "name", "needs", "permissions", "secrets", "strategy", "uses", "with"]) | map(named);
  def release: uses | test("^birdtable/ci/\\.github/workflows/go-release\\.yml" + at);
  def tagpush: uses | test("^birdtable/ci/\\.github/workflows/tag-push\\.yml" + at);
  # sticky-comment.yml posts one comment to a pull request: it may ask pull-requests: write and
  # nothing more, and the file it names is read at the ref called below.
  # Its path as written: GitHub runs a path case and all, and the file judged below is this one.
  def sticky: (.uses // "") | tostring | test("^birdtable/ci/\\.github/workflows/sticky-comment\\.yml" + at);
  # npm-release.yml publishes to npm by the run'\''s own identity: it may ask id-token: write and nothing
  # more that writes. Its path as written too, since GitHub runs a path case and all.
  def npmrelease: (.uses // "") | tostring | test("^birdtable/ci/\\.github/workflows/npm-release\\.yml" + at);
  # A call of go-release.yml may ask for a second set, contents, id-token and attestations, all three and
  # nothing more: its job sign attests a release'\''s files by the run'\''s own identity. Its path as written too.
  def attested: (.uses // "") | tostring | test("^birdtable/ci/\\.github/workflows/go-release\\.yml" + at);
  # go-lib.yml takes them too, for its private-modules, as go-release.yml does.
  def lib: uses | test("^birdtable/ci/\\.github/workflows/go-lib\\.yml" + at);
  # Each is held to its value, from one app'\''s pair: birdtable'\''s own, or the one docs/private-callers.md
  # names for a repository of another organization. A key of one with the id of the other is no app.
  def module_pairs: ("MODULES", "BIRDTABLE")
    | {"modules-app-id": "${{ secrets.\(.)_APP_ID }}", "modules-app-key": "${{ secrets.\(.)_APP_KEY }}"};
  def module_secrets: (release or lib) and (.secrets | type == "object"
    and (. as $s | any(module_pairs; . as $p | all($s | to_entries[]; .key as $k | ($p | has($k)) and .value == $p[$k]))));
  # public-text.yml takes the one secret it reads, the private names list: names, from
  # secrets.PUBLIC_TEXT_NAMES, and nothing else.
  def ptext: uses | test("^birdtable/ci/\\.github/workflows/public-text\\.yml" + at);
  def names_secret: ptext and (.secrets | type == "object"
    and keys == ["names"] and .names == "${{ secrets.PUBLIC_TEXT_NAMES }}");
  # An expression of a string: what each ${{ opens, up to the first }} outside a quoted string, or to the end.
  def bodies: match("\\$\\{\\{((?:[^\u0027}]+|\u0027[^\u0027]*(?:\u0027|\\z)|\\}(?!\\}))*)"; "g").captures[0].string;
  # An expression reads a secret when it names the secrets context in any case: by a name, by an index or
  # whole. The word in a quoted string, or as a property of another context (it has a dot before it), is none.
  def reads_secret: any(match("\u0027[^\u0027]*\u0027|\\.?\\s*[A-Za-z_][A-Za-z0-9_-]*"; "g").string; test("^\\s*secrets\\z"; "i"));
  # Every value and every key of the file is read, and an if: whole too, since GitHub reads one without
  # braces as an expression. A call'\''s secrets: is left out: why holds it to its keys and their values.
  def secret_reads:
    .doc | paths as $p
    | select(($p | length) < 3 or $p[0] != "jobs" or $p[2] != "secrets")
    | (getpath($p) | strings) as $v
    | select(any($v | bodies; reads_secret) or ($p[-1] == "if" and ($v | reads_secret)))
    | $p;
  def secret_keys:
    .doc | paths as $p | select($p[-1] | strings | any(bodies; reads_secret)) | $p;
  # Where, with a name of the file'\''s own printed only when it can carry no command.
  def place: map(if type == "number" then "[\(.)]" elif test("^[A-Za-z0-9_-]+\\z") then ".\(.)" else ".?" end) | add | ltrimstr(".");
  def why:
    if has("uses") then
      if uses | startswith("birdtable/ci/.github/workflows/") | not then
        "calls a workflow that is not birdtable/ci'\''s"
      elif (uses | startswith("birdtable/ci/.github/workflows/go-release.yml@")) and (release | not) then
        "calls go-release.yml at a ref that is neither main nor a 40-hex commit"
      elif (uses | startswith("birdtable/ci/.github/workflows/tag-push.yml@")) and (tagpush | not) then
        "calls tag-push.yml at a ref that is neither main nor a 40-hex commit"
      elif (uses | startswith("birdtable/ci/.github/workflows/sticky-comment.yml@")) and (sticky | not) then
        "calls sticky-comment.yml at a ref that is neither main nor a 40-hex commit, or by a path not spelled birdtable/ci/.github/workflows/sticky-comment.yml"
      elif (uses | startswith("birdtable/ci/.github/workflows/npm-release.yml@")) and (npmrelease | not) then
        "calls npm-release.yml at a ref that is neither main nor a 40-hex commit, or by a path not spelled birdtable/ci/.github/workflows/npm-release.yml"
      # GitHub reads a ref case and all: main is read as written, not lowercased as the path is.
      elif uses | test("^[^@]+" + at) | not then
        "calls birdtable/ci at a ref that is neither main nor a 40-hex commit"
      else
        (select(has("secrets") and (module_secrets | not) and (names_secret | not)) |
          "passes secrets:, and only go-release.yml and go-lib.yml take them: modules-app-id and modules-app-key, from secrets.MODULES_APP_ID and secrets.MODULES_APP_KEY or from secrets.BIRDTABLE_APP_ID and secrets.BIRDTABLE_APP_KEY, and public-text.yml takes names from secrets.PUBLIC_TEXT_NAMES"),
        # concurrency: stays in call_more, so this line alone names it: a job-level group would cancel a
        # call whatever the standard block of the file says, a run on main, a drain-* batch or a tag among them.
        (select(has("concurrency")) | "sets a job-level concurrency:, which can cancel a run on main, a drain-* batch or a tag: the file'\''s top-level standard block is its only one"),
        (call_more | select(. != []) | "sets \(join(", ")), which a call does not take")
      end
    elif standard then
      (more | select(. != []) | "sets \(join(", ")), which the standard'\''s own job does not take"),
      (select(.["runs-on"] != "ubuntu-latest") | "runs on something other than ubuntu-latest"),
      (select(any(.steps[]; has("with") | not)) | "has a step with no with:")
    elif steps_all("^birdtable/ci/actions/(verdict|nightly-report)@") then
      "names an action of birdtable/ci at a ref that is neither main nor a 40-hex commit"
    else "has steps of its own (\([.steps[]? | select(has("run"))] | length) run:); a job is a call of birdtable/ci"
    end;
  def write_why:
    writes as $w
    | if $w == [] then empty
      elif release and $w == ["contents"] then empty
      elif attested and ($w | sort) == ["attestations", "contents", "id-token"] then empty
      elif tagpush and ($w - ["contents", "pull-requests"]) == [] then empty
      elif sticky and $w == ["pull-requests"] then empty
      elif npmrelease and $w == ["id-token"] then empty
      elif steps_all("^birdtable/ci/actions/nightly-report" + at) and ($w - ["issues", "actions"]) == [] then empty
      else "asks to write: \($w | join(", "))"
      end;
  def test_call: uses | test("^birdtable/ci/\\.github/workflows/(go-lib|content)\\.yml@");
  def verdict_job: (has("uses") | not) and any(.steps[]?; uses | startswith("birdtable/ci/actions/verdict@"));
  # A file run by hand alone, for a release'\''s artifact (docs/content.md): workflow_dispatch with no
  # inputs, and every job a call of content.yml or proof-join.yml with no if: and no name:, none with the id verdict. A
  # dispatch on a pull request'\''s branch reports its jobs at that head, and a skipped call under its own
  # name, as a pass: a call named verdict could stand for the required check with nothing tested. A file
  # that is not all of this is read as a test caller.
  def by_hand: events == ["workflow_dispatch"]
    and (.on | type != "object" or .workflow_dispatch == null)
    and all(.jobs[]; uses | test("^birdtable/ci/\\.github/workflows/(content|proof-join)\\.yml" + at))
    and all(.jobs[]; has("if") or has("name") | not)
    and all(.jobs | keys[]; ascii_downcase != "verdict");
  # The test caller'\''s shape, read only where a job calls go-lib.yml or content.yml.
  def shape:
    select($private != "true" and any(.jobs[]; test_call) and (by_hand | not))
    | (if .jobs | has("tag") then "on-tags" else "on" end) as $which
    | (select(.on != $tc[$which] and .on != $tc[$which + "-old"]) |"\(.file): its on: is not birdtable/ci'\''s test caller'\''s (actions/verdict/test-caller.yml, \($which)): write that block in its place"),
      (.file as $f | .jobs | to_entries[] | .key as $id
        | (.value | select(test_call and .if != $tc["ci-if"]) | "\($f): \($id): its if: is not the test caller'\''s ci-if (actions/verdict/test-caller.yml), so it would run where skein'\''s does not, or not run where it does"),
          (.value | select(verdict_job and .if != $tc["verdict-if"]) | "\($f): \($id): its if: is not the test caller'\''s verdict-if (actions/verdict/test-caller.yml)"));
  # A private repository'\''s test caller that runs on a pull request or in the merge queue: its call has no if:,
  # and its verdict job has always() alone. The public if:s skip both jobs there, and GitHub takes a skipped
  # required check for a pass. A file that runs on none of the three events is not read, nor is the on: of one
  # that does. A verdict skipped in every run never gets here, since this check runs inside it.
  def merges: events | any(IN("pull_request", "pull_request_target", "merge_group"));
  def always_alone: tostring | test("^\\s*(always\\(\\)|\\$\\{\\{\\s*always\\(\\)\\s*\\}\\})\\s*\\z");
  def private_shape:
    select($private == "true" and merges and any(.jobs[]; test_call))
    | .file as $f | .jobs | to_entries[] | .key as $id
    | (.value | select(test_call and has("if")) | "\($f): \($id): has an if:, so a pull request could pass with this call skipped and nothing tested: in a private repository the call of a test caller that runs on a pull request or in the merge queue has no if:, so take it away"),
      (.value | select(verdict_job and (.if | always_alone | not)) | "\($f): \($id): its if: is not always() alone, so it can be skipped, and GitHub takes a skipped required check for a pass: in a private repository the verdict job of a test caller that runs on a pull request or in the merge queue has if: ${{ always() }}, so write that");
  # The verdict action has no input other-label: a verdict step that passes it was written to let a label
  # pass with nothing run. Read in every file, a private repository'\''s too, and in any case of letters,
  # as GitHub reads an input'\''s name.
  def other_label: any(.steps[]? | select(uses | startswith("birdtable/ci/actions/verdict@"))
      | (.with // {}) | objects | keys[]; ascii_downcase == "other-label");
  # A long run (go-nightly.yml, go-flake-hunt.yml) starts on its schedule or by hand, never on a pull
  # request, a label or a push.
  def long_call: uses | test("^birdtable/ci/\\.github/workflows/(go-nightly|go-flake-hunt)\\.yml@");
  def long_runs:
    select(any(.jobs[]; long_call))
    | ([events[] | select(. != "schedule" and . != "workflow_dispatch")] | map(if test("^[a-z_]+\\z") then . else "?" end)) as $other
    | select($other != []) | "\(.file): calls a long run and runs on \($other | join(", ")): a long run starts on its schedule or by workflow_dispatch alone";
  # tag-push.yml pushes tags and opens a pull request with the token its caller grants: it starts on a push,
  # a dispatch, a schedule or a release, never on a pull request.
  def tag_call: uses | test("^birdtable/ci/\\.github/workflows/tag-push\\.yml@");
  def tag_runs:
    select(any(.jobs[]; tag_call)) | select(events | any(. == "pull_request"))
    | "\(.file): calls tag-push.yml and runs on pull_request: a call that pushes tags starts on a push, a dispatch, a schedule or a release, never on a pull request";
  # A call of go-release.yml with the set that signs starts on a push, a dispatch or a schedule alone, so no
  # event of a pull request, and none GitHub adds, asks for the identity a release is signed by.
  def signs: attested and (writes | sort) == ["attestations", "contents", "id-token"];
  def sign_runs:
    select(any(.jobs[]; signs))
    | ([events[] | select(IN("push", "schedule", "workflow_dispatch") | not)] | map(if test("^[a-z_]+\\z") then . else "?" end)) as $other
    | select($other != []) | "\(.file): calls go-release.yml with id-token: write and attestations: write and runs on \($other | join(", ")): a call that can sign a release starts on a push, a schedule or by workflow_dispatch alone";
  .file as $file
  | ($file | sub("\\.ya?ml\\z"; "")) as $stem
  | ($std | .group |= (split("@FILE@") | join($stem))) as $want
  | if ($exc | index($file)) != null then
      (select(events | any(. == "workflow_run" or . == "pull_request_target")) | "\($file): a deferred workflow runs on pull_request_target or workflow_run, which would run a fork'\''s change with the repository'\''s token")
    else
  (.keys - ["concurrency", "jobs", "name", "on", "permissions", "run-name"] | map(named) | select(. != [])
      | "\($file): sets \(join(", ")) at the top, which a caller does not take"),
    (select(.permissions == null) | "\($file): has no top-level permissions:, so its token has the repository'\''s default"),
    (select(.concurrency == null) | "\($file): has no concurrency:, so a superseded run is never cancelled: write birdtable/ci'\''s standard block (actions/verdict/concurrency.yml)"),
    (select(.concurrency != null and .concurrency != $want) | "\($file): its concurrency: is not birdtable/ci'\''s standard block (actions/verdict/concurrency.yml) with @FILE@ read as \($stem): write that block in its place"),
    shape,
    private_shape,
    long_runs,
    tag_runs,
    sign_runs,
    (select(events | any(. == "pull_request_target" or . == "workflow_run")) |
      "\($file): runs on pull_request_target or workflow_run, which would run a fork'\''s change with the repository'\''s token"),
    ([secret_reads, secret_keys] | unique[] | "\($file): \(place): an expression reads a secret, and a caller reads one only in the secrets: of a call that takes it"),
    (select(writes != []) | "\($file): the top-level permissions ask to write: \(writes | join(", "))"),
    (.jobs | to_entries[] | .key as $id | .value | select(other_label)
      | "\($file): \($id): passes other-label:, which the verdict action does not take: remove it, and labeled from on: (actions/verdict/test-caller.yml)"),
    (.jobs | to_entries[] | .key as $id | .value | (why, write_why) |"\($file): \($id): \(.)")
    end' "$tmp/all") ||
  red "a workflow could not be judged"

# A pin of birdtable/ci is a commit of its main. GitHub resolves a sha that exists only in a fork of the
# repository as if it were the repository's own, so each one is compared with main, as <sha>...main: main is ahead of a commit it holds, or the two are identical.
pins=$(jq -r '.jobs[] | (.uses?, (.steps[]?.uses?)) | strings | select(test("^birdtable/ci/.+@[0-9a-f]{40}\\z"; "i"))
    | split("@")[1] | ascii_downcase' "$tmp/all" | sort -u)
while IFS= read -r sha; do
  [ -n "$sha" ] || continue
  status=$(gh api "repos/birdtable/ci/compare/$sha...main" --jq .status 2>/dev/null) || status=unreadable
  case $status in
  ahead | identical) ;;
  *)
    # What compare said is printed as a-z alone, 12 characters at most, so it cannot carry a command.
    status=${status//[^a-z]/?}
    report+="${report:+$'\n'}birdtable/ci@$sha is not a commit of birdtable/ci's main (compare says ${status:0:12}): a pin names a commit of main"
    ;;
  esac
done <<<"$pins"

# sticky-comment.yml, at each ref a caller names (main's own file for a call at main), as GitHub would
# run it: the call grants pull-requests: write, so each job of that file that writes holds pull-requests alone, checks nothing
# out, runs no script and no local action, calls no workflow, and names every action at a 40-hex commit.
# A comment job like that reads no pull request's code: the body it posts is text, never run.
sticky_refs=$(jq -r '.jobs[] | .uses? | strings | index("@") as $i | select($i != null)
    | select(.[:$i] == "birdtable/ci/.github/workflows/sticky-comment.yml")
    | .[$i + 1:] | select(test("^(main|[0-9a-f]{40})\\z"))' "$tmp/all" | sort -u)
while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  called=$tmp/sticky-$ref.yml
  said=''
  if ! gh api -H 'Accept: application/vnd.github.raw' \
    "repos/birdtable/ci/contents/.github/workflows/sticky-comment.yml?ref=$ref" >"$called" 2>/dev/null; then
    said="cannot read it"
  elif ! doc=$(yq -o=json 'explode(.)' "$called" 2>/dev/null) ||
    ! jq -e '.jobs | type == "object" and all(.[]; type == "object" and ((.steps // []) | type == "array"))' >/dev/null 2>&1 <<<"$doc"; then
    said="not one workflow with jobs"
  else
    said=$(jq -r '
      def named: if test("^[a-z-]+\\z") then . else "?" end;
      # A permissions: left out is not no write: a job without one takes the top level of the file, and a
      # file without one takes what the call grants, pull-requests: write.
      def grants($p): if $p == "read-all" then []
          elif ($p | type) != "object" then ["all"]
          else [$p | to_entries[] | select(.value != "read" and .value != "none") | .key | named]
          end;
      def top: if has("permissions") then grants(.permissions) else ["pull-requests"] end;
      def act: (.uses // "") | tostring;
      top as $top
      | (select(has("permissions") and $top != []) | "its top-level permissions ask to write: \($top | join(", "))"),
      (.jobs | to_entries[] | .key as $id | .value
        | (if has("permissions") then grants(.permissions) else $top end) as $w
        | select($w != [])
        | (select(($w - ["pull-requests"]) != []) | "\($id): asks to write \($w | join(", ")), more than pull-requests"),
          (select(has("uses")) | "\($id): writes and calls a workflow"),
          (select(any(.steps[]?; act | ascii_downcase | startswith("actions/checkout@"))) | "\($id): writes and has a checkout step"),
          (select(any(.steps[]?; has("run"))) | "\($id): writes and has a run: step"),
          (select(any(.steps[]?; act | startswith("./") or startswith("docker://"))) | "\($id): writes and runs a local action or a container"),
          (select(any(.steps[]?; has("uses") and (act | test("^[^./][^@]*@[0-9a-f]{40}\\z") | not) and (act | startswith("./") | not) and (act | startswith("docker://") | not)))
            | "\($id): writes and names an action at a ref that is not a 40-hex commit"))' <<<"$doc") ||
      said="could not be judged"
  fi
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    report+="${report:+$'\n'}birdtable/ci@$ref: sticky-comment.yml: $line: a job that writes pull-requests checks nothing out and runs no script"
  done <<<"$said"
done <<<"$sticky_refs"

report+="${changed:+${report:+$'\n'}$changed}"

# The settings of the secrets scan in each call that has one, a deferred workflow's too: secrets-range, which
# turns it off, and secrets-config (leaks-config in make-lib.yml), the file its rules come from. One that is
# not the default is named on every run, red or green, here and not in the scan's own job, which may not run.
# GitHub reads an input's name in any case. A value is printed only when it can carry no command.
settings=$(jq -r '
  .file as $file | .jobs | to_entries[] | .key as $id | .value
  | ((.uses // "") | tostring | ascii_downcase
      | capture("^birdtable/ci/\\.github/workflows/(?<name>go-lib|content|make-lib|tag-push)\\.yml@").name) as $called
  | (.with // {}) | objects | to_entries[]
  | (.key | ascii_downcase) as $key | (.value | tostring) as $value
  | if $key == "secrets-range" and ($called == "go-lib" or $called == "content") then
      if $value == "true" then empty
      elif $value == "false" then "secrets-range: false turns the secrets scan off"
      else "secrets-range is not written as true or false, so whether the secrets scan runs cannot be read here"
      end
    elif $key == (if $called == "make-lib" then "leaks-config" else "secrets-config" end) then
      if .value == null or $value == "" or $value == ".gitleaks.toml" then empty
      elif $value | test("^[A-Za-z0-9._/-]+\\z") then "\($key): \($value) is the rules file of the secrets scan, in place of .gitleaks.toml"
      else "\($key) is not written as a path, so which rules file the secrets scan reads cannot be read here"
      end
    else empty
    end
  | "\($file): \($id): \(.)"' "$tmp/all") || red "the settings of the secrets scan could not be read"
if [ -n "$settings" ]; then
  while IFS= read -r line; do
    echo "::warning title=secrets settings::$line"
  done <<<"$settings"
  {
    printf '### Secrets scan settings\n\nThis check does not hold these settings: a change of one needs a reviewer'\''s verdict that names it.\n\n'
    printf '%s\n' "$settings" | sed 's/^/    /'
    printf '\n'
  } >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
fi

# One file reports each required check, verdict and public-text / public-text. GitHub knows a check by its
# name on a commit, whatever file it came from, and a skipped job is a pass: a second file's job of that name
# could stand for the pull request's own with nothing tested. The file meant is the one that runs on
# pull_request; where none does, or more than one, none can be told apart and each is named. A file run by
# workflow_call alone reports under its caller's job, so it is left out. A call reports its own name, bare,
# when it is skipped. Names are compared in lower case, and one that is an expression cannot be read. Which
# name GitHub gives a job whose name: is empty or has spaces around it is not known here, so the first counts
# as the job's id and the second as the name without them: the forms that could be a required check's. A
# deferred workflow reports its checks too, so it is read here.
# A file that reports verdict is red too when a workflow_dispatch can start it, the file meant among them: a
# run by hand at a pull request's head reports verdict there, beside the pull request's own. In a private
# repository (PRIVATE=true) a file that runs on none of pull_request, pull_request_target and merge_group is left
# out: its run by hand is its test run, and stands for no other.
checks=$(jq -rs --arg private "${PRIVATE:-false}" '
  def events: (.on // empty) | if type == "string" then [.] elif type == "array" then . elif type == "object" then keys else [] end;
  def names: ((.name // "" | tostring | gsub("^\\s+|\\s+$"; "")) as $own | (if $own == "" then .id else $own end) | ascii_downcase) as $n
    | $n, (select((.uses // "") | tostring | ascii_downcase | startswith("birdtable/ci/.github/workflows/public-text.yml@")) | $n + " / public-text");
  [.[] | select(events != ["workflow_call"]) | .file as $file | (events | any(. == "pull_request")) as $pr
    | (events | any(. == "workflow_dispatch")) as $hand
    | (events | any(IN("pull_request", "pull_request_target", "merge_group"))) as $merge
    | .jobs | to_entries[] | {file: $file, pr: $pr, hand: $hand, merge: $merge, id: .key, job: (.value + {id: .key})}] as $jobs
  | ($jobs[] | select(.job.name | strings | contains("${{"))
      | "\(.file): \(.id): its name: is an expression, so whether it reports a required check cannot be read here"),
    (("verdict", "public-text / public-text") as $check
      | [$jobs[] | select(any(.job | names; . == $check))] as $by
      | ($by | map(.file) | unique) as $files
      | (($files | length) > 1) as $several
      | ($by | map(select(.pr) | .file) | unique) as $meant
      | $by[] | .file as $f
      | if $several and ($meant | length) == 1 and $f != $meant[0] then
          "\(.file): \(.id): reports the required check \($check), which is \($meant[0])\u0027s, the file that runs on pull_request: give this job a name of its own"
        elif $several and ($meant | length) != 1 then
          "\(.file): \(.id): reports the required check \($check), and so does \($files - [$f] | join(", ")): \(if $meant == [] then "none" else "more than one" end) of them runs on pull_request, so the one meant cannot be told: one file reports it"
        elif $check == "verdict" and .hand and (.merge or $private != "true") then
          "\(.file): \(.id): reports the required check verdict, and a workflow_dispatch can start it: a run by hand at a pull request\u0027s head could stand for the pull request\u0027s own: take workflow_dispatch away, or give this job a name of its own"
        else empty
        end)' "$tmp/all") || red "the required checks could not be read"
report+="${checks:+${report:+$'\n'}$checks}"

if [ -n "$report" ]; then
  while IFS= read -r line; do
    echo "::error title=own-ci::$line"
  done <<<"$report"
  echo "own-ci: red: a workflow is a call of birdtable/ci, with: and nothing of its own (docs/own-ci.md)"
  exit 1
fi
echo "own-ci: green"
