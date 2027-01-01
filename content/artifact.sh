#!/usr/bin/env bash
# content/artifact.sh: the settings that name an artifact, checked as text before a job runs. Two kinds:
# a folder handed out (an extra-check entry's artifact; content.yml's validate-artifact and
# validate-artifact-name) and one file taken from an artifact of the same run (an entry's, and
# tag-push.yml's, input-artifact and input-sha256). An entry's fields are content.yml's alone, so they are
# read here and taken off the setting before go-lib's own reader (go-lib/lib.sh, extra_checks) sees it.
# Sourced by extra.sh, plan.sh and go-lib/tag-push-inputs.sh. Its pages: docs/content.md, "artifact",
# and docs/tag-push.md.

# artifact_name is an entry's artifact's name, from the task (or the run script's path) and the runner,
# each character an artifact's name may not hold written as "-". folder_ok is a folder's path from the
# repository's root, plain_name a name an artifact is taken or handed out by, and digest a sha256.
# shellcheck disable=SC2016,SC2034 # jq's own variables; read by the scripts that source this
artifact_jq='def artifact_name($task; $runner): "extra-\($task)-\($runner)" | gsub("[^A-Za-z0-9._-]"; "-");
def folder_ok: type == "string" and test("\\A[A-Za-z0-9._/-]+\\z") and (startswith("/") or startswith("-") | not)
  and (split("/") | all(.[]; . != "" and . != "." and . != ".." and ascii_downcase != ".git"));
def plain_name: type == "string" and test("\\A[A-Za-z0-9_][A-Za-z0-9._-]{0,199}\\z");
def digest: type == "string" and test("\\A[0-9a-f]{64}\\z");'

# artifact_less prints the setting, $1, without the fields; a setting that is not JSON as it is, for
# extra_checks_refusal to refuse.
artifact_less() {
  jq -c 'if type == "array" then map(if type == "object" then del(.artifact, ."input-artifact", ."input-sha256") else . end) else . end' <<<"$1" 2>/dev/null ||
    printf '%s\n' "$1"
}

# artifact_unread is the refusal when jq itself fails: an empty answer of a check means "fine" only after jq
# has run to its end.
artifact_unread() {
  echo "the artifact settings could not be read"
  return 1
}

# input_refusal checks the pair input-artifact, $1, and input-sha256, $2, as a workflow's inputs: empty
# is unset. Both or neither. It prints why not, returning 1, or prints nothing; it prints no value.
input_refusal() {
  local why
  why=$(jq -rn --arg n "$1" --arg s "$2" "$artifact_jq"'
    if $n == "" and $s == "" then empty
    elif $n == "" or $s == "" then "input-artifact and input-sha256 are set together or not at all, and one is set alone"
    elif ($n | plain_name | not) then "input-artifact is not a plain artifact name: 1 to 200 of [A-Za-z0-9._-], not . or - first"
    elif ($s | digest | not) then "input-sha256 is not a sha256: 64 lowercase hex digits"
    else empty end') || { artifact_unread; return 1; }
  [ -z "$why" ] || {
    echo "$why"
    return 1
  }
}

# validate_artifact_refusal checks content.yml's pair validate-artifact, $1, and validate-artifact-name,
# $2, as input_refusal does.
validate_artifact_refusal() {
  local why
  why=$(jq -rn --arg f "$1" --arg n "$2" "$artifact_jq"'
    if $f == "" and $n == "" then empty
    elif $f == "" or $n == "" then "validate-artifact and validate-artifact-name are set together or not at all, and one is set alone"
    elif ($f | folder_ok | not) then "validate-artifact is not a folder\u0027s path from the repository\u0027s root of [A-Za-z0-9._/-], with no ., .. or .git part"
    elif ($n | plain_name | not) then "validate-artifact-name is not a plain artifact name: 1 to 200 of [A-Za-z0-9._-], not . or - first"
    else empty end') || { artifact_unread; return 1; }
  [ -z "$why" ] || {
    echo "$why"
    return 1
  }
}

# artifact_refusal checks the fields over a setting extra_checks_refusal has passed, $1, with validate's
# artifact name, $2 (empty for none), and prints why not, returning 1, or prints nothing. It reads the
# text alone: a folder is made by the script, so where it really lies is artifact-check.sh's to read,
# after the script, and a fetched file is artifact-fetched.sh's.
artifact_refusal() {
  local bad
  bad=$(jq -r "$artifact_jq"' first(.[] | objects | select(has("artifact")) | .artifact | select(folder_ok | not) | @json) // empty' <<<"$1") || { artifact_unread; return 1; }
  [ -z "$bad" ] || {
    echo "extra-checks holds an artifact, $bad, that is not a folder's path from the repository's root of [A-Za-z0-9._/-], with no ., .. or .git part"
    return 1
  }
  bad=$(jq -r "$artifact_jq"' first(.[] | objects | select(has("input-artifact") or has("input-sha256"))
    | if (has("input-artifact") and has("input-sha256")) | not then "an entry with one of input-artifact and input-sha256 alone: an entry sets both or neither"
      elif (."input-artifact" | plain_name | not) then "an input-artifact, \(."input-artifact" | @json), that is not a plain artifact name: 1 to 200 of [A-Za-z0-9._-], not . or - first"
      elif (."input-sha256" | digest | not) then "an input-sha256, \(."input-sha256" | @json), that is not a sha256: 64 lowercase hex digits"
      else empty end) // empty' <<<"$1") || { artifact_unread; return 1; }
  [ -z "$bad" ] || {
    echo "extra-checks holds $bad"
    return 1
  }
  bad=$(jq -r "$artifact_jq"' [.[] | objects | select(has("artifact")) | (.task // .run) as $t | (.systems // ["ubuntu-latest"])[] | artifact_name($t; .)]
    | group_by(.) | first(.[] | select(length > 1) | .[0]) // empty' <<<"$1") || { artifact_unread; return 1; }
  [ -z "$bad" ] || {
    echo "extra-checks holds two entries whose artifact would have one name, $bad: rename a task or a script"
    return 1
  }
  bad=$(jq -r --arg v "${2:-}" "$artifact_jq"' first(.[] | objects | select(has("artifact")) | (.task // .run) as $t
    | (.systems // ["ubuntu-latest"])[] | artifact_name($t; .) | select(. == $v)) // empty' <<<"$1") || { artifact_unread; return 1; }
  [ -z "$bad" ] || {
    echo "validate-artifact-name and an extra-check's artifact would have one name, $bad: give validate's another"
    return 1
  }
}
