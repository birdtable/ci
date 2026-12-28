# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The uses: lines of the composite actions are read too: in a copy of the tree, validate-sha with its checkout
# in quotes, or in a {...}, is red, naming the action's file.
check() {
  local tree=$work/tree
  mkdir -p "$tree/.github/workflows"
  cp "$CI/.github/workflows/go-lib.yml" "$tree/.github/workflows/"
  cp -R "$CI/actions" "$tree/"
  run go-lib/rules.sh "WORKFLOW=tree/.github/workflows/go-lib.yml"
  want_exit 0
  local to
  for to in 'uses: "NAME"' '{uses: NAME}'; do
    TO=$to perl -0777 -pe 's/uses: (actions\/checkout@[0-9a-f]+)[^\n]*/my ($name, $to) = ($1, $ENV{TO}); $to =~ s{NAME}{$name}; $to/e or die "no checkout\n"' \
      "$CI/actions/validate-sha/action.yml" >"$tree/actions/validate-sha/action.yml" || fail "validate-sha has no checkout"
    run go-lib/rules.sh "WORKFLOW=tree/.github/workflows/go-lib.yml"
    want_exit 1
    want_says 'actions/validate-sha/action.yml:'
    want_says 'a uses: that is not plain'
  done
}
break_file=go-lib/rules.sh
break_from='for d in "$dir/../../actions" "$dir/../actions"; do'
break_to='for d in; do'
