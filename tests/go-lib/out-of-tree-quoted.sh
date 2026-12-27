# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# ci's own checkout is seen with its uses: in quotes: a copy of content.yml whose first checkout of ci is in quotes
# is as good as without them, and red once the move out of the caller's tree is out.
check() {
  local q
  for q in "'" '"'; do
    mkdir -p "$work/quoted"
    cp "$CI/.github/workflows/go-lib.yml" "$work/quoted/"
    Q=$q perl -0777 -pe 's/uses: (actions\/checkout@[0-9a-f]+)([^\n]*\n(?:(?!      - )[^\n]*\n)*?[ ]+path: \.birdtable-ci\n)/uses: $ENV{Q}$1$ENV{Q}$2/ or die "no checkout\n"' \
      "$CI/.github/workflows/content.yml" >"$work/quoted/content.yml" || fail "quoted: content.yml has no checkout of ci"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_exit 0
    perl -0777 -pi -e 's/(uses: ["\x27]actions\/checkout@.*?)mv \.birdtable-ci "\$RUNNER_TEMP\/birdtable-ci"/$1true/s or die "no move\n"' \
      "$work/quoted/content.yml" || fail "mutate: no move after the quoted checkout"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_exit 1
    want_says 'rules: quoted/content.yml:'
    want_says "does not move it out of the caller's tree"
  done
}
break_file=go-lib/rules.sh
break_from='uses:[ \t]*["\047]?actions\/checkout@/ { co = NR }
  code ~ /^ *repository:'
break_to='uses:[ \t]*actions\/checkout@/ { co = NR }
  code ~ /^ *repository:'
