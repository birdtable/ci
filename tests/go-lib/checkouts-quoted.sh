# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The checkout rule sees a uses: in quotes: a copy of content.yml whose first checkout is in quotes is as good as
# without them, and red, naming the file, once its persist-credentials: false is out.
check() {
  local q
  for q in "'" '"'; do
    mkdir -p "$work/quoted"
    cp "$CI/.github/workflows/go-lib.yml" "$work/quoted/"
    Q=$q perl -0777 -pe 's/uses: (actions\/checkout@[0-9a-f]+)/uses: $ENV{Q}$1$ENV{Q}/ or die "no checkout\n"' \
      "$CI/.github/workflows/content.yml" >"$work/quoted/content.yml" || fail "quoted: content.yml has no checkout"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_exit 0
    perl -0777 -pi -e 's/(uses: ["\x27]actions\/checkout@(?:(?!\n      - ).)*?)\n[ ]+persist-credentials: false/$1/s or die "no persist-credentials line\n"' \
      "$work/quoted/content.yml" || fail "mutate: the quoted checkout has no persist-credentials: false"
    run go-lib/rules.sh "WORKFLOW=quoted/go-lib.yml"
    want_exit 1
    want_says 'rules: quoted/content.yml:'
    want_says 'a checkout without persist-credentials: false'
  done
}
break_file=go-lib/rules.sh
break_from='uses:[ \t]*["\047]?actions\/checkout@/ { co = NR }
  code ~ /^ *persist-credentials:'
break_to='uses:[ \t]*actions\/checkout@/ { co = NR }
  code ~ /^ *persist-credentials:'
