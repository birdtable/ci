# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-release.yml, which hold what a release workflow must keep: the file as it
# is keeps them; a copy that puts ${{ }} in a run: script (a one-line run and a block), gives setup-go
# or setup-node a cache, drops GORELEASER_CURRENT_TAG from a build, publishes with gh release, asks
# to write, drops a need of check, checks the caller out but through validate-sha, or runs no
# tree-proof in verdict is red, naming the rule.
wf=.github/workflows/go-release.yml
mutate() { # $1 text of the file (its first place), $2 what it becomes, $3 the copy's name in work
  mkdir -p "$work"
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
}
rules() { run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-release; }
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  mutate 'run: bash -euo pipefail -c "$GUARD_COMMAND"' 'run: ${{ inputs.guard-command }}' run-line.yml
  rules run-line.yml
  want_exit 1
  want_says 'job guard: a run: script reads ${{ }}; an input reaches it through env:'

  mutate '          echo "sha=$WORKFLOW_SHA" >> "$GITHUB_OUTPUT"' '          echo "sha=${{ job.workflow_sha }}" >> "$GITHUB_OUTPUT"' run-block.yml
  rules run-block.yml
  want_exit 1
  want_says 'job guard: a run: script reads ${{ }}'

  mutate '          cache: false' '          cache: true' go-cache.yml
  rules go-cache.yml
  want_exit 1
  want_says 'job engine: setup-go is not given cache: false'

  mutate '          package-manager-cache: false' '          package-manager-cache: true' node-cache.yml
  rules node-cache.yml
  want_exit 1
  want_says 'job build: setup-node is not given package-manager-cache: false'

  mutate '          GORELEASER_CURRENT_TAG: ${{ inputs.tag }}
' '' tag.yml
  rules tag.yml
  want_exit 1
  want_says 'job build: runs build-command, and does not set GORELEASER_CURRENT_TAG to inputs.tag'

  mutate '      - id: upload' '      - name: publish
        run: gh release create "$TAG" --verify-tag
      - id: upload' publish.yml
  rules publish.yml
  want_exit 1
  want_says 'gh release is run; the caller publishes, not the release'

  mutate '  contents: read
  actions: read' '  contents: write
  actions: read' write.yml
  rules write.yml
  want_exit 1
  want_says 'a write permission; the token reads and never writes'

  mutate '    needs: [guard, build, rebuild, install, os]' '    needs: [guard, build, rebuild]' needs.yml
  rules needs.yml
  want_exit 1
  want_says 'job check: needs is not [guard, build, rebuild, install, os]'

  mutate "      - name: the caller's os-command" "      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          ref: main
          persist-credentials: false
      - name: the caller's os-command" checkout.yml
  rules checkout.yml
  want_exit 1
  want_says 'job os: checks out a commit other than through validate-sha'

  mutate '        uses: ./../../_temp/birdtable-ci/actions/tree-proof # zizmor' '        uses: ./../../_temp/birdtable-ci/actions/verdict # zizmor' proof.yml
  rules proof.yml
  want_exit 1
  want_says 'job verdict does not run tree-proof'
}
break_file=go-lib/rules.sh
break_from='if (builds[j] && !tagged[j])'
break_to='if (builds[j] && !builds[j])'
