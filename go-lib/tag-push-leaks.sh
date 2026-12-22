#!/usr/bin/env bash
# tag-push-leaks: tag-push.yml's leak scan, in the make job after the tags are bundled and the records
# copied, and before either artifact is uploaded, so a red scan pushes nothing. Source need only be on
# some branch of the remote, and a task may commit past it, so a tag can hold commits that no run of
# the caller's default branch has scanned; and records-pr pushes the records to a branch of their own.
# Each is scanned with content/secrets.sh as a pull request from the default branch would be, with
# the rules file of the default branch, which nothing scanned can change; a tag or a record that changes
# it is red whatever else it changes (RULES_ALONE is empty), since no reviewer reads one here:
#
#   each tag   <default branch>..<the tag's commit>, and the text of an annotated tag itself: its message,
#              its tagger and its other headers, and those of a tag it names. When the default branch holds
#              the commit, the caller's own leak scan read it there, and the tag's text alone is scanned; a
#              lightweight tag has none, so there it adds nothing.
#   records    <default branch>..R, where R is one commit on the default branch that holds the records
#              at their paths, as records-pr's commit does. Made with git commit-tree and a scratch
#              index, it is never pushed; records that change nothing there are not scanned.
#
# Its page: docs/tag-push.md, "Jobs".
#
# In (environment): DEFAULT_BRANCH (the caller's default branch), TAGS (the JSON list of tag names the
# tasks made), RECORDS_DIR (tag-push-made.sh's OUT/records), SECRETS_CONFIG (empty for .gitleaks.toml),
# TOOLS (the folder gitleaks and hatch are fetched into). Run from the caller's full clone at source,
# whose remote branches the checkout fetched.
# Out: one line per range; exit 1 on a leak or a scan that could not run.
set -euo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB='make'

tools=${TOOLS:?tag-push-leaks: TOOLS, the folder the scan tools are fetched into}
case ${DEFAULT_BRANCH:-} in '' | -*) refuse "leaks: the default branch '${DEFAULT_BRANCH:-}' is not a branch name" ;; esac
git check-ref-format "refs/heads/$DEFAULT_BRANCH" ||
  refuse "leaks: the default branch '${DEFAULT_BRANCH:-}' is not a branch name"
base=$(git rev-parse --verify --quiet "refs/remotes/origin/$DEFAULT_BRANCH^{commit}") ||
  refuse "leaks: the clone holds no origin/$DEFAULT_BRANCH to scan from"
jq -e 'type == "array" and all(.[]; type == "string")' >/dev/null 2>&1 <<<"${TAGS:-}" ||
  refuse "leaks: the tags made are not a JSON list of names"
[ -d "${RECORDS_DIR:-}" ] || refuse "leaks: the records folder '${RECORDS_DIR:-}' is not a folder"
content=$(cd "$(dirname "${BASH_SOURCE[0]}")/../content" && pwd) || refuse "leaks: go-lib's checkout holds no content folder"

fetched=
scan() { # <what> <commit> [<an annotated tag's object>]
  if [ -z "$fetched" ]; then
    bash "$content/tools.sh" "$tools" gitleaks hatch || refuse "leaks: gitleaks and hatch could not be fetched: the error is above"
    fetched=1
  fi
  echo "tag-push: leaks: scanning $1, $base..$2${3:+ and the text of the tag object $3}, with the rules of $DEFAULT_BRANCH"
  EVENT=pull_request BASE=$base HEAD=$2 SECRETS_CONFIG=${SECRETS_CONFIG:-.gitleaks.toml} RULES_ALONE='' TAG_OBJECT=${3:-} \
    bash "$content/secrets.sh" "$tools/bin/hatch" "$tools/bin/gitleaks" "$tools/gitleaks-base.toml" ||
    refuse "leaks: the scan of $1 ($base..$2) is red: the lines above say why, and nothing is pushed"
}

while IFS= read -r t; do
  c=$(git rev-parse --verify --quiet "refs/tags/$t^{commit}") || refuse "leaks: the tag $t names no commit"
  o=$(git rev-parse --verify --quiet "refs/tags/$t") || refuse "leaks: the tag $t cannot be read"
  type=$(git cat-file -t "$o") || refuse "leaks: the object of the tag $t cannot be read"
  [ "$type" = tag ] || o=
  if [ -z "$o" ] && git merge-base --is-ancestor "$c" "$base"; then
    echo "tag-push: leaks: $t is a lightweight tag at $c, which $DEFAULT_BRANCH ($base) holds: nothing to scan"
    continue
  fi
  scan "the tag $t" "$c" "$o"
done < <(jq -r '.[]' <<<"$TAGS")

files=()
while IFS= read -r -d '' f; do files+=("$f"); done < <(cd "$RECORDS_DIR" && find . -type f -print0 | LC_ALL=C sort -z)
if [ "${#files[@]}" -eq 0 ]; then
  echo "tag-push: leaks: no records"
  exit 0
fi
index=$(mktemp) || refuse "leaks: no scratch index could be made"
trap 'rm -f "$index"' EXIT
GIT_INDEX_FILE=$index git read-tree "$base" || refuse "leaks: the tree of $DEFAULT_BRANCH cannot be read"
for f in "${files[@]}"; do
  rel=${f#./}
  blob=$(git hash-object -w -- "$RECORDS_DIR/$rel") || refuse "leaks: the record $rel cannot be read"
  GIT_INDEX_FILE=$index git update-index --add --cacheinfo "100644,$blob,$rel" || refuse "leaks: the record $rel cannot be staged"
done
tree=$(GIT_INDEX_FILE=$index git write-tree) || refuse "leaks: the records' tree cannot be written"
if [ "$tree" = "$(git rev-parse "$base^{tree}")" ]; then
  echo "tag-push: leaks: the records change nothing on $DEFAULT_BRANCH: nothing to scan"
  exit 0
fi
r=$(GIT_AUTHOR_NAME=tag-push GIT_AUTHOR_EMAIL=tag-push@invalid GIT_COMMITTER_NAME=tag-push GIT_COMMITTER_EMAIL=tag-push@invalid \
  git commit-tree "$tree" -p "$base" -m "tag-push: the records, for the leak scan alone") || refuse "leaks: the records' commit cannot be made"
scan "the records" "$r"
exit 0
