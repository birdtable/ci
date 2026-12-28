#!/usr/bin/env bash
# tag-push-made: what the tasks made, read back after they ran, in the clone at source. Its page:
# docs/tag-push.md.
#
#   the tags     a tag the clone holds now and did not hold before the tasks (tag-push-source.sh's
#                file), or holds at another object: a new one is made; a moved one is a tag the
#                remote has, and red. Each made tag is a name git takes, points to a commit, and that
#                commit is source or a descendant of it. None made is red.
#   the bundle   `git bundle create` of those tags alone, with the objects past source; verified, and
#                holding exactly those refs.
#   the records  each file of RECORDS copied under OUT/records at its relative path: a regular file,
#                with no link in its path, and no path that leaves the repository.
#   the digests  the sha256 of each artifact's manifest ("<sha256>  <path>" a line, by path).
#
# In (environment): SOURCE, RECORDS, RECORDS_TAG, STATE (tag-push-source.sh's), OUT (a folder: bundle/ and
# records/ are made in it), RUN_KEY (the artifacts' suffix). Out: tags (a JSON list), first-tag (the
# first by name, or the one RECORDS_TAG matches), bundle-digest, records-digest, bundle-artifact, records-artifact.
set -uo pipefail
# shellcheck source=go-lib/tag-push-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/tag-push-lib.sh"
JOB='make'

: "${SOURCE:?}" "${STATE:?}" "${OUT:?}" "${RUN_KEY:?}"
[ -f "$STATE/tags.before" ] || refuse "no record of the tags before the tasks: $STATE/tags.before"

now=$(git for-each-ref --format='%(refname) %(objectname)' refs/tags | LC_ALL=C sort)
made=()
while IFS= read -r row; do
  [ -n "$row" ] || continue
  grep -qxF -- "$row" "$STATE/tags.before" && continue
  ref=${row% *}
  t=${ref#refs/tags/}
  if awk -v r="$ref" '$1 == r { f = 1 } END { exit !f }' "$STATE/tags.before"; then
    refuse "the tag $t is already on the remote, at ${row##* }: a task moved it to $(git rev-parse "$ref"), and no tag is moved"
  fi
  tag_ok "$t" || refuse "the tag '$t' is not a plain tag name: a letter or digit, then letters, digits and . _ + - /, one git takes"
  c=$(git rev-parse --verify -q "$ref^{commit}") || refuse "the tag $t does not point to a commit"
  git merge-base --is-ancestor "$SOURCE" "$c" ||
    refuse "the tag $t points to $c, which is not source $SOURCE or a descendant of it"
  made+=("$t")
done <<<"$now"
[ "${#made[@]}" -gt 0 ] || refuse "no tag made: the tasks left the clone's tags as they were"

rm -rf "$OUT"
mkdir -p "$OUT/bundle" "$OUT/records"
refs=()
for t in "${made[@]}"; do refs+=("refs/tags/$t"); done
# The objects past source alone, when git can make that (a tag at source itself leaves it nothing to
# send), else every object of the tags.
git bundle create "$OUT/bundle/tags.bundle" "${refs[@]}" "^$SOURCE" >/dev/null 2>&1 ||
  git bundle create "$OUT/bundle/tags.bundle" "${refs[@]}" >/dev/null 2>&1 ||
  refuse "git bundle could not hold the tags: ${made[*]}"
git bundle verify "$OUT/bundle/tags.bundle" >/dev/null 2>&1 || refuse "the bundle does not verify"
held=$(git bundle list-heads "$OUT/bundle/tags.bundle" | awk '{print $2}' | LC_ALL=C sort)
want=$(printf 'refs/tags/%s\n' "${made[@]}" | LC_ALL=C sort)
[ "$held" = "$want" ] || refuse "the bundle holds other refs than the tags made"

root=$(pwd -P)
while IFS= read -r p; do
  rel_ok "$p" || refuse "the records path '$p' is not a path inside the repository"
  # No link on the way, so the file is the repository's own: a link out would send what the tasks
  # never wrote here.
  walk=
  IFS=/ read -ra parts <<<"$p"
  for c in "${parts[@]}"; do
    walk+="${walk:+/}$c"
    [ ! -L "$walk" ] || refuse "the records path '$p' goes through a link ($walk), which may lead out of the repository"
  done
  [ -f "$p" ] || refuse "the records path '$p' is not a file the tasks wrote at $root"
  mkdir -p "$OUT/records/$(dirname "$p")"
  cp "$p" "$OUT/records/$p"
done < <(lines "${RECORDS:-}")

dir_digest "$OUT/bundle"
bundle_digest=$digest
dir_digest "$OUT/records"
records_digest=$digest
tags=$(printf '%s\n' "${made[@]}" | LC_ALL=C sort | jq -R . | jq -s -c .)
# The tag the records are called by: the first by name, or the one made tag RECORDS_TAG matches.
first=$(jq -r '.[0]' <<<"$tags")
if [ -n "${RECORDS_TAG:-}" ]; then
  named=()
  for t in "${made[@]}"; do
    # shellcheck disable=SC2053 # a pattern, on purpose
    [[ $t != $RECORDS_TAG ]] || named+=("$t")
  done
  [ "${#named[@]}" = 1 ] || refuse "records-tag '$RECORDS_TAG' matches ${#named[@]} of the tags made (${made[*]}), not one"
  first=${named[0]}
fi

echo "tag-push: tags made: $(jq -r 'join(", ")' <<<"$tags"); bundle $bundle_digest, records $records_digest"
summary "tag-push: made $(jq -r 'join(", ")' <<<"$tags") at $SOURCE; bundle $bundle_digest"
out tags "$tags"
out first-tag "$first"
out bundle-digest "$bundle_digest"
out records-digest "$records_digest"
out bundle-artifact "tag-push-bundle-$RUN_KEY"
out records-artifact "tag-push-records-$RUN_KEY"
