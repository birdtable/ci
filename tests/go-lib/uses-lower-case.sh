# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# A uses: that names actions/ is in lower case, since GitHub takes Actions/checkout@ too and the other rules
# do not: a copy of content.yml with one in another case is red, naming it.
check() {
  local name
  for name in Actions/checkout actions/Checkout; do
    mkdir -p "$work/cased"
    cp "$CI/.github/workflows/go-lib.yml" "$work/cased/"
    TO=$name perl -0777 -pe 's/uses: actions\/checkout@/uses: $ENV{TO}@/ or die "no checkout\n"' \
      "$CI/.github/workflows/content.yml" >"$work/cased/content.yml" || fail "$name: content.yml has no checkout"
    run go-lib/rules.sh "WORKFLOW=cased/go-lib.yml"
    want_exit 1
    want_says 'rules: cased/content.yml:'
    want_says "a uses: that names actions/ and is not in lower case: $name"
  done
}
break_file=go-lib/rules.sh
break_from='code != tolower(code) {'
break_to='code != code {'
