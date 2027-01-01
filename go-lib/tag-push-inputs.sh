#!/usr/bin/env bash
# tag-push-inputs: tag-push.yml's inputs, refused before the caller's code is fetched. Its page:
# docs/tag-push.md.
#
#   tasks     one or more lines, each a task name: a letter or digit, then letters, digits and . _ : -
#   verify-tasks  none, or lines, each a task name as in tasks
#   task-vars none, or at most 16 lines NAME=value: NAME a capital letter, then capitals, digits and _, none
#             twice; value A-Z a-z 0-9 . _ / @ + , ~ - (no dash first), or empty; nothing else
#   records   lines, each a path inside the repository, written relative (no leading slash, no ..,
#             no .git, only A-Z a-z 0-9 . _ + @ = , ~ - and /), none twice
#   records-tag  none, or one line of at most 100 characters of A-Z a-z 0-9 . _ + / - * ? [ ]; a refusal
#             does not print it
#   source    SOURCE_INPUT, else DEFAULT_SOURCE (github.sha): a full lowercase commit sha
#   input-artifact, input-sha256  both or neither: a plain artifact name and 64 lowercase hex digits
#             (content/artifact.sh)
#   pr-title  with records: one line of at most 200 characters, with no control character
#
# In (environment): TASKS, VERIFY_TASKS, TASK_VARS, RECORDS, RECORDS_TAG,
# SOURCE_INPUT, DEFAULT_SOURCE, PR_TITLE, INPUT_ARTIFACT, INPUT_SHA256. Out: source,
# records-count.
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
# shellcheck source=content/artifact.sh
. "$(dirname "${BASH_SOURCE[0]}")/../content/artifact.sh"
JOB='make'

n=$(lines "${TASKS:-}" | wc -l | tr -d " ")
[ "$n" -gt 0 ] || refuse "tasks names no task"
check_task_names tasks "${TASKS:-}"
check_task_names verify-tasks "${VERIFY_TASKS:-}"
check_task_vars "${TASK_VARS:-}"

seen=$nl
count=0
while IFS= read -r r; do
  rel_ok "$r" || refuse "the records path '$r' is not a path inside the repository: write it relative, with no .., no .git and only A-Z a-z 0-9 . _ + @ = , ~ - and /"
  case $seen in *"$nl$r$nl"*) refuse "the records path '$r' is named twice" ;; esac
  seen+="$r$nl"
  count=$((count + 1))
done < <(lines "${RECORDS:-}")

tag_pattern='^[][A-Za-z0-9._+/*?-]{0,100}$'
(
  LC_ALL=C
  [[ ${RECORDS_TAG:-} =~ $tag_pattern ]]
) || refuse "records-tag is not one line of at most 100 characters of A-Z a-z 0-9 . _ + / - * ? [ ]"

why=$(input_refusal "${INPUT_ARTIFACT:-}" "${INPUT_SHA256:-}") || refuse "$why"

source=${SOURCE_INPUT:-${DEFAULT_SOURCE:-}}
[[ $source =~ ^[0-9a-f]{40}$ ]] || refuse "source is '$source', not a full commit sha (40 lowercase hex characters)"

if [ "$count" -gt 0 ]; then
  title=${PR_TITLE:-}
  [ -n "$title" ] || refuse "records names files and pr-title is empty: the pull request needs a title"
  [ "${#title}" -le 200 ] || refuse "pr-title is ${#title} characters, over 200"
  [[ $title != *[[:cntrl:]]* ]] || refuse "pr-title holds a control character or a line break"
fi

echo "tag-push: $n tasks, $count records, source $source"
out source "$source"
out records-count "$count"
