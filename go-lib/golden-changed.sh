#!/usr/bin/env bash
# golden-changed: what go-golden-update.yml uploads, after `go test -update`. Its page:
# docs/go-golden-update.md.
#
# Run from the root of the checkout. It writes, in OUT: goldens.diff (one `git diff --binary HEAD`, every
# changed, new or deleted file), files/<path> (each changed or new file, copied with its mode and time), and
# written-at-commit.txt (the commit the goldens were written at). The artifact is readable by anyone
# signed in, so a changed path that is a symbolic link, or has one in its folders (so resolves outside
# the checkout or through a link), is refused by name and never copied, and the copy follows no link.
# A changed path outside a testdata/ folder is named in a warning: -update writes goldens alone, so it
# is a test's own doing. No change is a notice, not a failure.
#
# In (environment): OUT (a folder, made if missing), HEAD_SHA. Out: exit 1 when a path was refused.
set -uo pipefail
export LC_ALL=C

# annot <text>: text safe on a workflow command's line.
annot() {
  local s=$1
  s=${s//'%'/'%25'}
  s=${s//$'\r'/'%0D'}
  s=${s//$'\n'/'%0A'}
  printf '%s' "$s"
}

# through_link <path>: the first folder or file of the path that is a symbolic link, if any.
through_link() {
  local rest=$1 walked='' part
  while [ -n "$rest" ]; do
    part=${rest%%/*}
    if [ "$part" = "$rest" ]; then rest=; else rest=${rest#*/}; fi
    walked=${walked:+$walked/}$part
    if [ -L "$walked" ]; then printf '%s' "$walked"; return 0; fi
  done
  return 1
}

out=$OUT
mkdir -p "$out/files"
printf '%s\n' "$HEAD_SHA" >"$out/written-at-commit.txt"
git add --all --intent-to-add . || exit 1
git diff --binary HEAD >"$out/goldens.diff" || exit 1
n=0
refused=0
while IFS= read -r -d '' f; do
  n=$((n + 1))
  a=$(annot "$f")
  if [ -L "$f" ]; then
    echo "::error file=$a::$a is a symlink: it is not copied into the artifact"
    refused=1
    continue
  fi
  if link=$(through_link "$f"); then
    echo "::error file=$a::$a passes through $(annot "$link"), a symlink, so it resolves outside the checkout or through a link: it is not copied into the artifact"
    refused=1
    continue
  fi
  case "/$f" in
  */testdata/*) ;;
  *) echo "::warning file=$a::changed outside a testdata/ folder" ;;
  esac
  if [ -f "$f" ]; then
    mkdir -p "$out/files/$(dirname "$f")"
    cp -P -p -- "$f" "$out/files/$f"
  fi
done < <(git diff --name-only -z HEAD)
if [ "$n" -eq 0 ]; then
  echo "::notice::no golden changed"
else
  echo "$n file(s) changed:"
  git diff --stat HEAD
fi
if [ "$refused" -ne 0 ]; then
  echo "a changed path was refused (named above), so this step fails"
  exit 1
fi
