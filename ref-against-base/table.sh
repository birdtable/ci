#!/usr/bin/env bash
# ref-against-base's table: from each side's log, the lines after the marker, and a diff -u of the
# two. Its page: docs/ref-against-base.md.
#
# It runs in a job that runs no code of the caller's: what it reads, each side's artifact, is text the
# caller's command wrote, and it is read as text alone. Each table is put in a code fence longer than
# any run of backticks in it, so nothing in a log can end the fence and be read as markdown (a link,
# an image or an @mention) in the summary or the comment.
#
# In (environment): IN, a folder holding ref/ and base/, each a side's artifact (log, status, saved),
# either missing when that side made none; OUT, the folder to write summary.md and comment.md to;
# MARKER, END (grep -E patterns, END empty for the log's end); TITLE; REF, REF_SHA, BASE, BASE_SHA;
# RUN_URL. Out: the two files, and changed, ref-status, base-status, ref-saved and base-saved in
# GITHUB_OUTPUT (a file of its own when unset).
set -euo pipefail

: "${IN:?}" "${OUT:?}" "${MARKER:?}" "${TITLE:?}" "${REF:?}" "${REF_SHA:?}" "${BASE:?}" "${BASE_SHA:?}" "${RUN_URL:?}"
END=${END:-}
output=${GITHUB_OUTPUT:-$OUT/output}
mkdir -p "$OUT"
# A comment holds 65536 characters at most; this leaves room for the action's own header line.
limit=${COMMENT_LIMIT:-60000}

# table <log>: the lines after the first one MARKER matches, up to the first later one END matches, with
# their common leading spaces taken off and any carriage return dropped. Nothing when no line matches.
table() {
  local log=$1 start n
  [ -f "$log" ] || return 0
  start=$(grep -n -E -m1 -e "$MARKER" "$log" | cut -d: -f1) || return 0
  [ -n "$start" ] || return 0
  tail -n "+$((start + 1))" "$log" | tr -d '\r' >"$OUT/rest"
  if [ -n "$END" ] && n=$(grep -n -E -m1 -e "$END" "$OUT/rest" | cut -d: -f1) && [ -n "$n" ]; then
    head -n "$((n - 1))" "$OUT/rest" >"$OUT/cut"
  else
    cp "$OUT/rest" "$OUT/cut"
  fi
  rm -f "$OUT/rest"
  # Leading blank lines and trailing ones are no part of the table.
  awk 'NF { for (; blank > 0; blank--) print ""; print; seen = 1; next } seen { blank++ }' "$OUT/cut" >"$OUT/trim"
  awk 'NR == FNR { if (NF) { match($0, /^ */); if (min == "" || RLENGTH < min) min = RLENGTH } next }
       { print substr($0, (min == "" ? 0 : min) + 1) }' "$OUT/trim" "$OUT/trim"
  rm -f "$OUT/cut" "$OUT/trim"
}

# fence <file>...: backticks, one more than the longest run of them in the files, and three at least.
fence() {
  local m
  m=$(cat "$@" 2>/dev/null | grep -o '``*' | awk '{ if (length($0) > m) m = length($0) } END { print m + 0 }')
  [ "$m" -ge 3 ] || m=2
  printf '%*s' "$((m + 1))" '' | tr ' ' '`'
}

# status <side>: the exit status the side wrote, digits alone, or empty when it wrote none.
status() {
  local s=''
  [ -f "$IN/$1/status" ] && s=$(head -c 8 "$IN/$1/status" | tr -cd '0-9')
  echo "$s"
}

table "$IN/ref/log" >"$OUT/ref.txt"
table "$IN/base/log" >"$OUT/base.txt"
ref_status=$(status ref)
base_status=$(status base)
saved() { [ -f "$IN/$1/saved" ] && [ "$(head -c 16 "$IN/$1/saved" | tr -cd '[:lower:]')" = success ] && echo true || echo false; }

changed=''
if [ -s "$OUT/ref.txt" ] && [ -s "$OUT/base.txt" ]; then
  if diff -u "$OUT/base.txt" "$OUT/ref.txt" >"$OUT/diff.txt"; then changed=false; else changed=true; fi
fi

# side <name> <ref> <sha> <status> <table>
side() {
  local how
  case $4 in
  '') how='made no log' ;;
  0) how='exit 0' ;;
  *) how="exit $4, red" ;;
  esac
  echo "**$1** \`$2\` at $3: $how"
  echo
  if [ -s "$5" ]; then
    f=$(fence "$5")
    echo "$f"
    cat "$5"
    echo "$f"
  else
    echo "_no table: no line after the marker, see the side's log_"
  fi
  echo
}

{
  echo "## $TITLE"
  echo
  side ref "$REF" "$REF_SHA" "$ref_status" "$OUT/ref.txt"
  side base "$BASE" "$BASE_SHA" "$base_status" "$OUT/base.txt"
  case $changed in
  true)
    echo "**ref against base** (a line starting with - is base's, with + ref's)"
    echo
    f=$(fence "$OUT/diff.txt")
    echo "${f}diff"
    tail -n +3 "$OUT/diff.txt"
    echo "$f"
    ;;
  false) echo "**ref against base**: the two tables are the same" ;;
  *) echo "**ref against base**: no diff, since a side has no table" ;;
  esac
} >"$OUT/summary.md"

{
  cat "$OUT/summary.md"
  echo
  echo "[The run]($RUN_URL)"
} >"$OUT/comment.md"
if [ "$(wc -c <"$OUT/comment.md")" -gt "$limit" ]; then
  {
    echo "## $TITLE"
    echo
    echo "The tables are too long for a comment: they are in [the run's summary]($RUN_URL)."
  } >"$OUT/comment.md"
fi

{
  echo "changed=$changed"
  echo "ref-status=$ref_status"
  echo "base-status=$base_status"
  echo "ref-saved=$(saved ref)"
  echo "base-saved=$(saved base)"
} >>"$output"
