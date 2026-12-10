# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# ci's own checkout is out of the caller's tree, in every shared workflow: the workflows as they are keep
# it; a copy of any of them with one move taken out is red, and so is one that reads an action from the
# caller's tree, or one whose last step is a checkout of ci.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0

  local w
  for w in go-lib go-nightly go-release-proof go-release content; do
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

  mkdir -p "$work/last"
  cp "$CI/.github/workflows/go-lib.yml" "$work/last/"
  cat "$CI/.github/workflows/content.yml" - >"$work/last/content.yml" <<'EOF'
  last:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - name: check out ci last
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          repository: ${{ job.workflow_repository }}
          path: .birdtable-ci
          persist-credentials: false
EOF
  run go-lib/rules.sh WORKFLOW=last/go-lib.yml
  want_exit 1
  want_says "is never moved out of the caller's tree"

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
