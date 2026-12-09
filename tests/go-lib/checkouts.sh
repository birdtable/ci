# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The checkout rule over every shared workflow: the workflows as they are keep it; a copy of go-lib.yml,
# content.yml or standard-test.yml with one persist-credentials: false taken out is red, naming the file.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  local w
  for w in go-lib content standard-test; do
    mkdir -p "$work/$w"
    cp "$CI/.github/workflows/go-lib.yml" "$work/$w/"
    [ "$w" = go-lib ] || cp "$CI/.github/workflows/$w.yml" "$work/$w/"
    perl -0777 -pi -e 's/\n[ ]+persist-credentials: false// or die "no persist-credentials line\n"' "$work/$w/$w.yml" ||
      fail "mutate: $w.yml has no persist-credentials: false"
    run go-lib/rules.sh "WORKFLOW=$w/go-lib.yml"
    want_exit 1
    want_says "rules: $w/$w.yml:"
    want_says 'a checkout without persist-credentials: false'
  done
}
break_file=go-lib/rules.sh
break_from='if (co && !kept) {'
break_to='if (co && !kept && 0) {'
