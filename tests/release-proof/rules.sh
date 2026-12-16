# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-release-proof.yml: the file as it is keeps them; a copy that runs
# tree-proof before validate-sha (the RULED order: a tag named main must not reach tree-proof), runs
# test.sh, reads the cache, checks the caller out but through validate-sha, or drops actions: read is
# red, naming the rule.
wf=.github/workflows/go-release-proof.yml
mutate() { # $1 text of the file, exactly once, $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-release-proof; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # The proof job's validate-sha (the first) and tree-proof swapped.
  mutate '        uses: ./../../_temp/birdtable-ci/actions/validate-sha # zizmor' '        uses: ./../../_temp/birdtable-ci/actions/tree-proof # zizmor' a.yml
  FROM='uses: ./../../_temp/birdtable-ci/actions/tree-proof # zizmor: ignore[self-repository] go-lib'"'"'s own checkout, at job.workflow_sha
        with:
          sha: ${{ inputs.tag-sha || github.sha }}
          tag-sha:' TO='uses: ./../../_temp/birdtable-ci/actions/validate-sha # zizmor: ignore[self-repository] go-lib'"'"'s own checkout, at job.workflow_sha
        with:
          sha: ${{ inputs.tag-sha || github.sha }}
          tag-sha:' perl -0777 -pe '$i = index($_, $ENV{FROM}); substr($_, $i, length $ENV{FROM}) = $ENV{TO} if $i >= 0' "$work/a.yml" >"$work/order.yml"
  rules order.yml
  want_exit 1
  want_says 'job proof runs tree-proof before validate-sha'

  mutate '        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/build.sh"' '        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/test.sh"' test.yml
  rules test.yml
  want_exit 1
  want_says 'job build-matrix: runs test.sh; the release proof runs no test'

  mutate '          cache: off' '          cache: ${{ inputs.cache }}' cache.yml
  rules cache.yml
  want_exit 1
  want_says 'setup-go-lib is given another cache than off'

  mutate '      - name: set up Go and the tools, with no cache' '      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          ref: main
          persist-credentials: false
      - name: set up Go and the tools, with no cache' checkout.yml
  rules checkout.yml
  want_exit 1
  want_says 'job build-matrix: checks out a commit other than through validate-sha'

  mutate '  contents: read
  actions: read' '  contents: read' perms.yml
  rules perms.yml
  want_exit 1
  want_says 'permissions does not hold actions: read'

  # private-modules: the app token read by a job besides modules, and modules run whatever the plan says.
  mutate '          STEP: use
          PRIVATE_MODULES: ${{ inputs.private-modules }}' '          STEP: use
          TOKEN: ${{ steps.app.outputs.token }}
          PRIVATE_MODULES: ${{ inputs.private-modules }}' token.yml
  rules token.yml
  want_exit 1
  want_says 'an app token is read outside job modules'
  mutate "    if: needs.proof.result == 'success' && fromJSON(needs.proof.outputs.run).modules" "    if: needs.proof.result == 'success'" modif.yml
  rules modif.yml
  want_exit 1
  want_says "job modules: if: is not needs.proof.result == 'success' && fromJSON(needs.proof.outputs.run).modules"
}
break_file=go-lib/rules.sh
break_from='validate > treeproof) bad'
break_to='validate < treeproof) bad'
