#!/usr/bin/env bash
# canary.yml's table job: its two calls of ref-against-base.yml as they should be. Its page:
# docs/canary.md.
#
# In (environment): GREEN and RED, toJSON(needs.<call>) of table-head-main and table-red-command;
# HEAD_SHA, the pull request's head; green/comment.md and red/comment.md, each call's comment artifact.
# Out: one line per broken expectation, and exit 1 on any.
set -euo pipefail

bad=0
want() {
  echo "::error title=canary::$*"
  bad=$((bad + 1))
}
out() { jq -r --arg k "$2" '.outputs[$k] // ""' <<<"$1"; }

echo "canary: table-head-main $(jq -c . <<<"$GREEN")"
echo "canary: table-red-command $(jq -c . <<<"$RED")"

# The head against main: green, the head and main named, the two tables differ.
[ "$(jq -r .result <<<"$GREEN")" = success ] || want "table-head-main: want success"
[ "$(out "$GREEN" ref-sha)" = "$HEAD_SHA" ] || want "table-head-main: ref-sha is not the pull request's head"
base=$(out "$GREEN" base-sha)
[[ $base =~ ^[0-9a-f]{40}$ ]] && [ "$base" != "$HEAD_SHA" ] || want "table-head-main: base-sha '$base' is not main's commit"
[ "$(out "$GREEN" ref-status)" = 0 ] || want "table-head-main: ref-status want 0"
[ "$(out "$GREEN" changed)" = true ] || want "table-head-main: changed want true (the commit line differs)"
[ "$(out "$GREEN" ref-saved)" = true ] || want "table-head-main: ref-saved want true under a key of this run alone"
[ "$(out "$GREEN" comment-artifact)" = canary-table-comment ] || want "table-head-main: comment-artifact want canary-table-comment"
if [ -f green/comment.md ]; then
  grep -qx "commit $HEAD_SHA" green/comment.md || want "table-head-main: the table has no line naming the head's commit"
  grep -qE '^files [0-9]+$' green/comment.md || want "table-head-main: the table has no 'files' line, its indent taken off"
  grep -q '^```diff$' green/comment.md || want "table-head-main: the comment has no diff"
  ! grep -q 'after the end' green/comment.md || want "table-head-main: a line after the end is in the table"
else
  want "table-head-main: no comment.md in its artifact"
fi

# The red command: red, its status kept, its table kept in a fence its four backticks cannot close, and
# its fixtures saved all the same.
[ "$(jq -r .result <<<"$RED")" = failure ] || want "table-red-command: want failure"
[ "$(out "$RED" ref-status)" = 3 ] || want "table-red-command: ref-status want 3"
[ "$(out "$RED" changed)" = false ] || want "table-red-command: changed want false (one commit on both sides)"
[ "$(out "$RED" ref-saved)" = true ] || want "table-red-command: ref-saved want true: a red command still saves its fixtures"
if [ -f red/comment.md ]; then
  grep -q 'exit 3, red' red/comment.md || want "table-red-command: the comment does not say exit 3"
  grep -qx '`````' red/comment.md || want "table-red-command: the table is not in a five-backtick fence"
else
  want "table-red-command: no comment.md in its artifact"
fi

if [ "$bad" -gt 0 ]; then
  echo "canary: table: $bad expectation(s) broken"
  exit 1
fi
echo "canary: table: both calls as they should be"
