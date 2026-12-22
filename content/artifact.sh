#!/usr/bin/env bash
# content/artifact.sh: an extra-check entry's artifact, the folder its job uploads once its script ends
# green. The field is content.yml's alone, so it is read here and taken off the setting before go-lib's
# own reader (go-lib/lib.sh, extra_checks) sees it. Sourced by extra.sh and plan.sh. Its page:
# docs/content.md, "artifact".

# The artifact's name, from the task (or the run script's path) and the runner, each character an
# artifact's name may not hold written as "-".
# shellcheck disable=SC2016,SC2034 # jq's own variables; read by the scripts that source this
artifact_jq='def artifact_name($task; $runner): "extra-\($task)-\($runner)" | gsub("[^A-Za-z0-9._-]"; "-");'

# artifact_less prints the setting, $1, without the field; a setting that is not JSON as it is, for
# extra_checks_refusal to refuse.
artifact_less() {
  jq -c 'if type == "array" then map(if type == "object" then del(.artifact) else . end) else . end' <<<"$1" 2>/dev/null ||
    printf '%s\n' "$1"
}

# artifact_refusal checks the field over a setting extra_checks_refusal has passed, $1, and prints why
# not, returning 1, or prints nothing. It reads the text alone: the folder is made by the script, so
# where it really lies is artifact-check.sh's to read, after the script.
artifact_refusal() {
  local bad
  bad=$(jq -r 'first(.[] | objects | select(has("artifact")) | .artifact
    | select((type == "string" and test("\\A[A-Za-z0-9._/-]+\\z") and (startswith("/") or startswith("-") | not)
      and (split("/") | all(.[]; . != "" and . != "." and . != ".." and ascii_downcase != ".git"))) | not) | @json) // empty' <<<"$1")
  [ -z "$bad" ] || {
    echo "extra-checks holds an artifact, $bad, that is not a folder's path from the repository's root of [A-Za-z0-9._/-], with no ., .. or .git part"
    return 1
  }
  bad=$(jq -r "$artifact_jq"' [.[] | objects | select(has("artifact")) | (.task // .run) as $t | (.systems // ["ubuntu-latest"])[] | artifact_name($t; .)]
    | group_by(.) | first(.[] | select(length > 1) | .[0]) // empty' <<<"$1")
  [ -z "$bad" ] || {
    echo "extra-checks holds two entries whose artifact would have one name, $bad: rename a task or a script"
    return 1
  }
}
