#!/usr/bin/env bash
# The shared tools' cache key and folder, for setup-go-lib's shared-tools step.
#
#   DIR               working-directory
#   FOLDER            shared-tools: a folder inside DIR
#   LOCK              tools-lock, a file of DIR
#   KEY_FILES         shared-tools-key-files: plain file paths of DIR, one per line or separated by spaces
#   RUNNER_OS_NAME, RUNNER_ARCH_NAME
#   GITHUB_OUTPUT     where key and path are written
#
# The key is the system, the architecture and one hash over LOCK and KEY_FILES, each by name and by content (a
# name once, in byte order), so an edit or a rename of any of them is a new key, and a key file that a caller
# lists twice or in another order is the same key. Red: a FOLDER that leaves DIR, a key file that is not a plain
# path inside DIR (no pattern, no drive letter, no ..), or one that is not a file.
set -euo pipefail
set -f # a pattern in KEY_FILES is red below, and must not be expanded to the files it matches first

case $FOLDER in
/* | *..* | *\\* | *:*)
  echo "::error title=setup-go-lib::shared-tools $FOLDER is not a folder inside working-directory"
  exit 1
  ;;
esac
sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }
# shellcheck disable=SC2086 # the key files split on whitespace on purpose; set -f keeps a pattern from expanding
files=$(printf '%s\n' "$LOCK" ${KEY_FILES:-} | LC_ALL=C sort -u)
sum=""
while IFS= read -r f; do
  case $f in
  "" | /* | *..* | *\\* | *:* | *[\*\?\[]*)
    echo "::error title=setup-go-lib::shared-tools-key-files names $f, which is not a plain path inside working-directory"
    exit 1
    ;;
  esac
  if ! [ -f "$DIR/$f" ]; then
    echo "::error title=setup-go-lib::shared-tools-key-files names $f, which is not a file of working-directory"
    exit 1
  fi
  sum+="$f $(sha256 <"$DIR/$f" | cut -d' ' -f1)"$'\n'
done <<<"$files"
hash=$(printf '%s' "$sum" | sha256 | cut -c1-40)
{
  echo "key=setup-go-lib-tools-v1-$RUNNER_OS_NAME-$RUNNER_ARCH_NAME-$hash"
  echo "path=$DIR/$FOLDER"
} >>"$GITHUB_OUTPUT"
