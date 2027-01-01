#!/usr/bin/env bash
# content/artifact-fetched.sh: what was downloaded of an artifact of the run, checked before the script
# that takes it: an extra-check's (content.yml) and the caller's tasks' (tag-push.yml). proof-join.yml
# checks the file its caller's script made with it. Its pages: docs/content.md, "input-artifact",
# docs/tag-push.md and docs/proof-join.md.
#
# Called with no argument, which is how content.yml and tag-push.yml call it, it holds the file to SHA256, and
# an empty or missing SHA256 is red. Called with --print-sha256, for a file no job has named a digest of yet
# (proof-join.yml), it makes the same checks, takes no SHA256, and gives the one it found, as the output sha256.
#
# In (environment): JOB (the job's name, for the messages), FETCHED (the folder the download filled),
# SHA256 (the file's, 64 lowercase hex digits) and RUNNER_TEMP. Out ($GITHUB_OUTPUT, stdout when unset):
# file, the checked file's path, in a new folder of its own below RUNNER_TEMP, and with --print-sha256 sha256.
#
# Red unless the folder holds exactly one entry, a plain file (no link, no folder) of at most 100 MiB
# whose sha256, with no argument, is SHA256.
set -euo pipefail
# shellcheck source=go-lib/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../go-lib/lib.sh"

: "${JOB:=artifact}" "${FETCHED:?}" "${RUNNER_TEMP:?}"
most=104857600
no() { red "artifact: $JOB: the fetched artifact $*"; }

# The way is the argument's alone, written in the step: nothing in the environment chooses it.
case "$#:${1:-}" in
  0:) print=false
    [[ ${SHA256:-} =~ ^[0-9a-f]{64}$ ]] || no "has no sha256 to be held to: SHA256 is not 64 lowercase hex digits" ;;
  1:--print-sha256) print=true
    [ -z "${SHA256:-}" ] || no "is held to no sha256 with --print-sha256, and SHA256 is set" ;;
  *) no "is checked by no argument or --print-sha256, not by: $(printf '%q ' "$@")" ;;
esac
[ -d "$FETCHED" ] && [ ! -L "$FETCHED" ] || no "is not there"

n=0 file=
while IFS= read -r -d '' f; do
  n=$((n + 1))
  file=$f
done < <(find "$FETCHED" -mindepth 1 -maxdepth 1 -print0)
[ "$n" -eq 1 ] || no "holds $n entries, and it is one file"
# A name goes into a message quoted, so one with a line break in it stays one line.
name=${file##*/}
at=$(printf '%q' "$name")
[[ $name != *[[:cntrl:]]* ]] || no "holds $at, a name with a control character"
[ ! -L "$file" ] || no "holds $at, which is a link"
[ -f "$file" ] || no "holds $at, which is not a plain file"
size=$(($(wc -c <"$file")))
[ "$size" -le "$most" ] || no "holds $at of $size bytes, over the limit of $most"
if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum <"$file"); else got=$(shasum -a 256 <"$file"); fi
got=${got%% *}
[ "$print" = true ] || [ "$got" = "$SHA256" ] || no "holds $at with sha256 $got, not $SHA256"

dir=$(mktemp -d "$RUNNER_TEMP/artifact.XXXXXX")
mv -- "$file" "$dir/$name"
echo "file=$dir/$name" >>"${GITHUB_OUTPUT:-/dev/stdout}"
[ "$print" = false ] || echo "sha256=$got" >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "artifact: $JOB: $at, $size bytes, sha256 $got"
