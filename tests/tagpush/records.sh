# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.bash
. "$(dirname "${BASH_SOURCE[0]}")/common.bash"
# tag-push-records.sh: hold takes the records artifact whose digest is make's and whose files are the
# ones named; pr puts them on release-records/<first tag> as one commit, pushes that branch alone, and
# asks gh for a pull request to the default branch with the caller's title. Main never moves. A folder
# that is not the one named (digest, an extra file, a missing file), a branch that already exists and a
# records branch that is the default branch are refused.
rec() { run go-lib/tag-push-records.sh "STEP=$1" RECORDS=records/x.json "RECORDS_DIR=$out/rec" DEFAULT_BRANCH=main FIRST_TAG=v1 \
  "RECORDS_DIGEST=${rdig:-}" 'TAGS=["v1"]' GH_TOKEN=t REPO=o/r "SOURCE=$SRC" 'PR_TITLE=Release records for v1' REMOTE="$rem"; }
check() {
  fresh
  mkdir -p "$out/rec/records"
  printf '{"v":1}\n' >"$out/rec/records/x.json"
  rdig=$(digest_of "$out/rec")
  stub_cmd gh "printf '%s\n' \"\$*\" >>'$stub/calls'; echo https://github.com/o/r/pull/9"
  local main_before
  main_before=$(git -C "$rem" rev-parse refs/heads/main)

  rec hold
  want_exit 0
  rec pr
  want_exit 0
  want_out url https://github.com/o/r/pull/9
  [ "$(git -C "$rem" rev-parse refs/heads/main)" = "$main_before" ] || fail 'main moved'
  [ "$(git -C "$rem" show refs/heads/release-records/v1:records/x.json)" = '{"v":1}' ] || fail 'the branch lacks the records file'
  [ "$(git -C "$rem" rev-list --count main..refs/heads/release-records/v1)" = 1 ] || fail 'the branch is not one commit past main'
  grep -q -- '--base main --head release-records/v1 --title Release records for v1' "$stub/calls" || fail "gh was called with: $(cat "$stub/calls")"

  rec pr
  want_exit 1
  want_says 'already exists'

  RECORDS_DIGEST="" rdig=0000000000000000000000000000000000000000000000000000000000000000 rec hold
  want_exit 1
  want_says "the records' digest is"
  printf 'x\n' >"$out/rec/extra.json"
  rdig=$(digest_of "$out/rec")
  rec hold
  want_exit 1
  want_says 'the records artifact holds'
  rm "$out/rec/extra.json"
  rdig=$(digest_of "$out/rec")
  run go-lib/tag-push-records.sh STEP=hold RECORDS=records/x.json "RECORDS_DIR=$out/rec" DEFAULT_BRANCH=release-records/v1 FIRST_TAG=v1 "RECORDS_DIGEST=$rdig"
  want_exit 1
  want_says 'the records branch is the default branch'
}
break_file=go-lib/tag-push-records.sh
break_from='[ "$branch" != "$DEFAULT_BRANCH" ] ||'
break_to='true ||'
