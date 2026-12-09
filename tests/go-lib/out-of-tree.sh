# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# ci's own checkout is out of the caller's tree, in every shared workflow: the workflows as they are keep
# it; a copy of go-lib.yml or content.yml with one move taken out is red, and so is one that reads an
# action from the caller's tree.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  local w
  for w in go-lib content; do
    mkdir -p "$work/$w"
    cp "$CI/.github/workflows/go-lib.yml" "$work/$w/"
    [ "$w" = go-lib ] || cp "$CI/.github/workflows/$w.yml" "$work/$w/"
    perl -pi -e '$done++ if !$done && s/mv \.birdtable-ci "\$RUNNER_TEMP\/birdtable-ci"/true/; END { die "no move\n" unless $done }' "$work/$w/$w.yml" ||
      fail "mutate: $w.yml has no move"
    run go-lib/rules.sh "WORKFLOW=$w/go-lib.yml"
    want_exit 1
    want_says "rules: $w/$w.yml:"
    want_says "does not move it out of the caller's tree"
  done

  mkdir -p "$work/read"
  perl -pe '$done++ if !$done && s/\.\/\.\.\/\.\.\/_temp\/birdtable-ci\//.\/.birdtable-ci\//' \
    "$CI/.github/workflows/go-lib.yml" >"$work/read/go-lib.yml"
  run go-lib/rules.sh WORKFLOW=read/go-lib.yml
  want_exit 1
  want_says "ci is read from the caller's tree"
}
break_file=go-lib/rules.sh
break_from='if (pending && !moved) bad('
break_to='if (0) bad('
