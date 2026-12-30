# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# shellcheck source=tests/tagpush/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
# The leak scan of make, go-lib/tag-push-leaks.sh, run from a copy of go-lib whose content/tools.sh and
# content/secrets.sh are stubs: tools.sh notes that it ran, and secrets.sh notes the range it was given
# and is red when that range, or the tag object it was given, holds the text LEAKED (tests/content/lib.sh
# runs the same script with the real scan). A tag past source is scanned from main, and its leak is red; an
# annotated tag's own text is scanned, on a commit main holds too; a lightweight tag there is not; the
# records are scanned as one commit on main, and their leak is red; records main already holds are not
# scanned; a bad default branch and a missing records folder are refused.
stub_ci() { # a copy of go-lib's tag-push scripts in $base/ci, with the content stubs, and the stubs' log
  sci=$base/ci slog=$base/scan.log
  rm -rf "$sci" "$slog"
  mkdir -p "$sci/go-lib" "$sci/content"
  cp "$CI/go-lib/tag-push-leaks.sh" "$CI/go-lib/tag-push-lib.sh" "$CI/go-lib/lib.sh" "$CI/go-lib/names.sh" "$sci/go-lib/"
  printf '%s\n' '#!/usr/bin/env bash' "echo tools \"\$*\" >>'$slog'" 'mkdir -p "$1/bin"' >"$sci/content/tools.sh"
  printf '%s\n' '#!/usr/bin/env bash' "echo \"scan \$BASE..\$HEAD \$SECRETS_CONFIG\${RULES_ALONE:+ rules-alone}\${TAG_OBJECT:+ tag \$TAG_OBJECT}\" >>'$slog'" \
    'if git log -p "$BASE..$HEAD" | grep -q LEAKED || { [ -n "$TAG_OBJECT" ] && git cat-file tag "$TAG_OBJECT" | grep -q LEAKED; }; then echo "leak found in $BASE..$HEAD"; exit 1; fi' >"$sci/content/secrets.sh"
}
leaks() { # $1 the tags, JSON; $2... more NAME=value
  local tags=$1
  shift
  CI=$sci run go-lib/tag-push-leaks.sh "TOOLS=$base/tools" DEFAULT_BRANCH=main "TAGS=$tags" "RECORDS_DIR=$recs" "$@"
}
check() {
  fresh
  stub_ci
  local main recs=$base/records
  main=$(g "$work" rev-parse origin/main)
  mkdir -p "$recs"

  # A lightweight tag at source, which main holds, and no records: nothing scanned, nothing fetched.
  g "$work" tag v1-light
  leaks '["v1-light"]'
  want_exit 0
  want_says "v1-light is a lightweight tag at $SRC, which main ($main) holds: nothing to scan"
  want_says 'no records'
  [ ! -e "$slog" ] || fail "a scan ran for a lightweight tag main holds: $(cat "$slog")"

  # An annotated tag there: its own text is scanned, and a leak in it is red.
  local o
  g "$work" tag -a v1 -m one
  o=$(g "$work" rev-parse refs/tags/v1)
  leaks '["v1"]'
  want_exit 0
  want_says "scanning the tag v1, $main..$SRC and the text of the tag object $o"
  grep -qx "scan $main..$SRC .gitleaks.toml tag $o" "$slog" || fail "v1's text was not scanned: $(cat "$slog")"
  g "$work" tag -a v1-leak -m LEAKED
  leaks '["v1-leak"]'
  want_exit 1
  want_says 'the scan of the tag v1-leak'
  want_says 'nothing is pushed'
  rm -f "$slog"

  # A tag a commit past source: scanned from main, with the default rules file, and never told that a
  # reviewer reads it, whatever the environment says: a change of the rules file stays red here.
  cm "$work" tree/build.txt 'built'
  g "$work" tag -a v2 -m two
  local v2
  v2=$(g "$work" rev-parse 'v2^{commit}')
  o=$(g "$work" rev-parse refs/tags/v2)
  leaks '["v1","v2"]' RULES_ALONE=reviewed
  want_exit 0
  want_says "scanning the tag v2, $main..$v2"
  grep -qx "scan $main..$v2 .gitleaks.toml tag $o" "$slog" || fail "v2 was not scanned from main: $(cat "$slog")"
  [ "$(grep -c '^tools ' "$slog")" = 1 ] || fail "the tools were not fetched once: $(cat "$slog")"

  # A lightweight tag past source has its commits scanned, and no text of its own.
  g "$work" tag v2-light
  leaks '["v2-light"]'
  want_exit 0
  grep -qx "scan $main..$v2 .gitleaks.toml" "$slog" || fail "v2-light was not scanned from main: $(cat "$slog")"

  # A tag past source with a leak in its own text alone is red.
  g "$work" tag -a v2-leak -m LEAKED
  leaks '["v2-leak"]'
  want_exit 1
  want_says 'the scan of the tag v2-leak'

  # A tag whose commits add a leak is red, and says nothing is pushed.
  cm "$work" tree/key.txt 'LEAKED'
  g "$work" tag -a v3 -m three
  leaks '["v3"]' SECRETS_CONFIG=rules/leaks.toml
  want_exit 1
  want_says 'the scan of the tag v3'
  want_says 'nothing is pushed'
  grep -q ' rules/leaks.toml tag ' "$slog" || fail "SECRETS_CONFIG did not reach the scan: $(cat "$slog")"

  # Records: scanned as one commit on main; a record main already holds alone is not.
  rm -f "$slog"
  printf 'first\n' >"$recs/README"
  leaks '[]'
  want_exit 0
  want_says 'the records change nothing on main: nothing to scan'
  [ ! -e "$slog" ] || fail "records main holds were scanned: $(cat "$slog")"
  mkdir -p "$recs/records"
  printf '{"v":1}\n' >"$recs/records/x.json"
  leaks '[]'
  want_exit 0
  want_says "scanning the records, $main.."
  grep -q "^scan $main\.\." "$slog" || fail "the records were not scanned from main: $(cat "$slog")"
  printf 'LEAKED\n' >"$recs/records/x.json"
  leaks '[]'
  want_exit 1
  want_says 'the scan of the records'

  # Refusals.
  leaks '[]' 'DEFAULT_BRANCH=-x'
  want_exit 1
  want_says "the default branch '-x' is not a branch name"
  leaks '[]' DEFAULT_BRANCH=gone
  want_exit 1
  want_says 'the clone holds no origin/gone'
  leaks '[]' "RECORDS_DIR=$base/none"
  want_exit 1
  want_says 'is not a folder'
  leaks 'v1'
  want_exit 1
  want_says 'the tags made are not a JSON list of names'
}
break_file=go-lib/tag-push-leaks.sh
break_from='scan "the tag $t" "$c" "$o"'
break_to='scan "the tag $t" "$c"'
