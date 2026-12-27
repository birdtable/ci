# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-release.yml, which hold what a release workflow must keep: the file as it
# is keeps them; a copy that puts ${{ }} in a run: script (a one-line run and a block), gives setup-go
# or setup-node a cache, drops GORELEASER_CURRENT_TAG from a build, runs gh release in the file, asks
# to write anywhere but publish's contents: write, drops a need of check, checks the caller out but
# through validate-sha, or runs no tree-proof in verdict is red, naming the rule. So is a publish
# that runs off the tag (no tag: skipped) or past a red verdict (red verdict: skipped), asks for more
# than contents: write or for none, or a job besides publish that sets permissions or publishes. So is
# a secret declared besides modules-app-id and modules-app-key, secrets read by index or whole, a secret or the app token read outside
# job modules, a token asking more than contents: read or not scoped to private-modules, a
# building job that does not need modules, a guard or modules job that does not
# pass the repository's visibility, and an engine job whose container step loses its id or
# release-container.sh, whose record upload is gone or no longer if-no-files-found: error, or whose
# darwin start check is gone, runs before the engine's upload, on another if:, or cannot fail the job, or
# is given a shell:, a working-directory: or another env:, or any job with continue-on-error, on a step or on
# the job, but on the step that keeps the API call count, or whose step for that count is without it. So is a check job
# with continue-on-error in any other spelling, or whose release-check.sh, digest steps and
# upload are not there once each, in that order, with their own if: and keys alone; a defaults: but the
# file's own, or none, and a shell: anywhere else; and, in each file beside it, a key that is not written plain, a { last
# on its line too, and a [...] of several lines. So is a build or a rebuild without the
# engine condition, which keeps a refused engine out of the release, or with a way round it. So is a
# check that runs past a red install or os on a release, or that does not run past one on a dry run.
wf=.github/workflows/go-release.yml
# rules.sh reads every workflow beside the one it is given, so each copy is alone in work: a rule that names an
# earlier copy would answer for this one.
alone() { mkdir -p "$work" && find "$work" -maxdepth 1 -name '*.yml' -delete; }
mutate() { # $1 text of the file (its first place), $2 what it becomes, $3 the copy's name in work
  alone
  FROM=$1 TO=$2 perl -0777 -ne '$i = index($_, $ENV{FROM}); exit 1 if $i < 0;
    substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$3" ||
    fail "mutate: '$1' is not in $wf"
  cp "$CI/.github/workflows/canary-publish-if.yml" "$work/"
}
mutate_again() { # $1 a copy mutate made, $2 text of it (its first place), $3 what it becomes
  FROM=$2 TO=$3 perl -0777 -i -pe '$i = index($_, $ENV{FROM}); die "not in the copy\n" if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}' "$work/$1" ||
    fail "mutate_again: '$2' is not in $1"
}
mutate_job() { # $1 job, $2 text in it (its first place there), $3 what it becomes, $4 the copy's name in work
  alone
  JOB=$1 FROM=$2 TO=$3 perl -0777 -ne '$j = index($_, "\n  $ENV{JOB}:\n"); exit 1 if $j < 0;
    $i = index($_, $ENV{FROM}, $j); exit 1 if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}; print' "$CI/$wf" >"$work/$4" ||
    fail "mutate_job: '$2' is not in job $1 of $wf"
  cp "$CI/.github/workflows/canary-publish-if.yml" "$work/"
}
fold_fixture() { # $1 text of canary-publish-if.yml in work, $2 what it becomes
  FROM=$1 TO=$2 perl -0777 -i -pe '$i = index($_, $ENV{FROM}); die "not in the fixture\n" if $i < 0; substr($_, $i, length $ENV{FROM}) = $ENV{TO}' "$work/canary-publish-if.yml" ||
    fail "fold_fixture: '$1' is not in canary-publish-if.yml"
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
  want_says 'job modules: setup-go is not given cache: false'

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
  want_says 'gh release is run in the workflow; publish runs it through release-publish.sh alone'

  mutate '  contents: read
  actions: read' '  contents: write
  actions: read' write.yml
  rules write.yml
  want_exit 1
  want_says "a write permission besides publish's contents: write; publish alone writes"

  mutate '    needs: [guard, engine, build, rebuild, install, os]' '    needs: [guard, engine, build, rebuild]' needs.yml
  rules needs.yml
  want_exit 1
  want_says 'job check: needs is not [guard, engine, build, rebuild, install, os]'
  # With no need of the job that made an artifact, its digest is empty.
  mutate '    needs: [guard, engine, build, rebuild, install, os]' '    needs: [guard, build, rebuild, install, os]' needs-engine.yml
  rules needs-engine.yml
  want_exit 1
  want_says 'job check: needs is not [guard, engine, build, rebuild, install, os]'
  mutate '    needs: [guard, build, modules]' '    needs: [guard, build]' needs-modules.yml
  rules needs-modules.yml
  want_exit 1
  want_says 'job install: needs is not [guard, build, modules]'

  mutate "      - name: the caller's os-command" "      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          ref: main
          persist-credentials: false
      - name: the caller's os-command" checkout.yml
  rules checkout.yml
  want_exit 1
  want_says 'job os: checks out a commit other than through validate-sha'

  # No tag: skipped. publish's if: must ask guard whether the run is on the tag.
  mutate "needs.guard.outputs.publish == 'true' && needs.guard.result" "needs.guard.result" no-tag.yml
  rules no-tag.yml
  want_exit 1
  want_says "job publish: if: is not \${{ !cancelled() && needs.guard.outputs.publish == 'true' && needs.guard.result == 'success' && needs.verdict.result == 'success' && needs.check.result == 'success'"

  # Red verdict: skipped. publish's if: must ask for a green verdict.
  mutate " && needs.verdict.result == 'success' && needs.check.result" " && needs.check.result" verdict-red.yml
  rules verdict-red.yml
  want_exit 1
  want_says 'job publish: if: is not'

  # A tag off main, or with no .changes file: guard is red, so publish's if: must ask for a green guard.
  mutate "publish == 'true' && needs.guard.result == 'success' && " "publish == 'true' && " guard-red.yml
  rules guard-red.yml
  want_exit 1
  want_says 'job publish: if: is not'

  mutate '    needs: [guard, verdict, check]' '    needs: [guard, check]' publish-needs.yml
  rules publish-needs.yml
  want_exit 1
  want_says 'job publish: needs is not [guard, verdict, check]'

  # A skipped modules (no private-modules): publish must still run, so its if: starts with !cancelled(),
  # and so does every job after a job that can be skipped. canary-publish-if.yml keeps publish's text.
  mutate "    if: \${{ !cancelled() && needs.guard.outputs.publish" "    if: \${{ needs.guard.outputs.publish" publish-cancelled.yml
  rules publish-cancelled.yml
  want_exit 1
  want_says "job publish: its if: does not start with !cancelled() or always(), so a skipped verdict before it would skip it"
  want_says "canary-publish-if.yml:1: job publish: its needs: and if: are not go-release.yml's, word for word"

  # The same for install, after a modules that was skipped, and for check, after an engine that was: each
  # still runs, and the fixture that shows it live keeps the text of both.
  mutate_job install "      !cancelled() && needs.build.result" "      needs.build.result" install-cancelled.yml
  rules install-cancelled.yml
  want_exit 1
  want_says "job install: its if: does not start with !cancelled() or always()"
  want_says "canary-publish-if.yml:1: job install: its needs: and if: are not go-release.yml's, word for word"
  mutate_job check "      !cancelled() && needs.build.result" "      needs.build.result" check-cancelled.yml
  rules check-cancelled.yml
  want_exit 1
  want_says "job check: its if: does not start with !cancelled() or always()"
  want_says "canary-publish-if.yml:1: job check: its needs: and if: are not go-release.yml's, word for word"

  # A folded if: is read whole: publish's text folded onto a second line is still publish's, and with a
  # line added it is not, though canary-publish-if.yml is folded the same way.
  one="    if: \${{ !cancelled() && needs.guard.outputs.publish == 'true' && needs.guard.result == 'success' && needs.verdict.result == 'success' && needs.check.result == 'success' }}"
  first="\${{ !cancelled() && needs.guard.outputs.publish == 'true' &&"
  rest="needs.guard.result == 'success' && needs.verdict.result == 'success' && needs.check.result == 'success'"
  folded="    if: >-
      $first
      $rest }}"
  mutate "$one" "$folded" folded.yml
  fold_fixture "$one" "$folded"
  rules folded.yml
  want_exit 0
  added="    if: >-
      $first
      $rest
      || always() }}"
  mutate "$one" "$added" folded-added.yml
  fold_fixture "$one" "$added"
  rules folded-added.yml
  want_exit 1
  want_says "job publish: if: is not \${{ !cancelled() && needs.guard.outputs.publish"
  # publish's whole text on the folded if:'s first line, a line added after it: a first-line read passes it.
  whole="    if: >-
      ${one#    if: }
      || always()"
  mutate "$one" "$whole" folded-whole.yml
  fold_fixture "$one" "$whole"
  rules folded-whole.yml
  want_exit 1
  want_says "job publish: if: is not \${{ !cancelled() && needs.guard.outputs.publish"
  # The fixture's folded if: is read whole too: go-release.yml's folded as it was, the fixture's with a
  # line added, so only the comparison of the two can refuse it.
  mutate "$one" "$folded" folded-fixture.yml
  fold_fixture "$one" "$added"
  rules folded-fixture.yml
  want_exit 1
  want_says "canary-publish-if.yml:1: job publish: its needs: and if: are not go-release.yml's, word for word"
  # In a folded if: YAML keeps a # as text: a # x line, and # x after }}, are each refused.
  hashline="    if: >-
      $first
      $rest }}
      # x"
  mutate "$one" "$hashline" folded-hash-line.yml
  fold_fixture "$one" "$hashline"
  rules folded-hash-line.yml
  want_exit 1
  # The line of the # in the copy, read from it: go-release.yml grows.
  n=$(grep -nxF "      # x" "$work/folded-hash-line.yml" | cut -d: -f1)
  want_says "folded-hash-line.yml:$n: job publish: its folded if: holds a #, which YAML keeps as text in it"
  hashafter="    if: >-
      $first
      $rest }} # x"
  mutate "$one" "$hashafter" folded-hash-after.yml
  fold_fixture "$one" "$hashafter"
  rules folded-hash-after.yml
  want_exit 1
  n=$(grep -nxF "      $rest }} # x" "$work/folded-hash-after.yml" | cut -d: -f1)
  want_says "folded-hash-after.yml:$n: job publish: its folded if: holds a #, which YAML keeps as text in it"
  # A one-line if: with a YAML comment after it is still read without the comment.
  mutate "$one" "$one # x" oneline-comment.yml
  fold_fixture "$one" "$one # x"
  rules oneline-comment.yml
  want_exit 0

  mutate "      !cancelled() && needs.guard.result == 'success' && (needs.verdict.result == 'success' || (needs.verdict.result == 'skipped' && inputs.dry-run)) && fromJSON(needs.guard.outputs.run).os" "      needs.guard.result == 'success' && (needs.verdict.result == 'success' || (needs.verdict.result == 'skipped' && inputs.dry-run)) && fromJSON(needs.guard.outputs.run).os" os-cancelled.yml
  rules os-cancelled.yml
  want_exit 1
  want_says "job os: its if: does not start with !cancelled() or always()"

  mkdir -p "$work/nofixture"
  cp "$CI/$wf" "$work/nofixture/go-release.yml"
  rules nofixture/go-release.yml
  want_exit 1
  want_says "no canary-publish-if.yml beside it"

  mutate '    permissions:
      contents: write
' '    permissions:
      contents: write
      actions: write
' publish-more.yml
  rules publish-more.yml
  want_exit 1
  want_says 'job publish: permissions holds more than contents: write'

  mutate '    permissions:
      contents: write
' '    permissions: write-all
' publish-all.yml
  rules publish-all.yml
  want_exit 1
  want_says 'job publish: permissions is not contents: write alone'

  mutate '    permissions:
      contents: write
' '' publish-none.yml
  rules publish-none.yml
  want_exit 1
  want_says 'job publish: permissions is not contents: write'

  mutate_job check '    outputs:
' '    permissions:
      contents: write
    outputs:
' check-write.yml
  rules check-write.yml
  want_exit 1
  want_says 'a job sets its own permissions; publish alone does'

  # check's two forms: a release asks for install and os, a dry run for build and rebuild alone.
  local dry="(inputs.dry-run || ((needs.install.result == 'success'" checkbad='job check: if: is not !cancelled()'
  mutate "$dry" "(!inputs.dry-run || ((needs.install.result == 'success'" check-release.yml
  rules check-release.yml
  want_exit 1
  want_says "$checkbad"
  mutate "$dry" "(inputs.tag != '' || inputs.dry-run || ((needs.install.result == 'success'" check-tag.yml
  rules check-tag.yml
  want_exit 1
  want_says "$checkbad"
  mutate "      && (needs.os.result == 'success' || (needs.os.result == 'skipped' && !fromJSON(needs.guard.outputs.run).os))))
" '      )))
' check-os.yml
  rules check-os.yml
  want_exit 1
  want_says "$checkbad"
  mutate "$dry" "(((needs.install.result == 'success'" check-dry.yml
  rules check-dry.yml
  want_exit 1
  want_says "$checkbad"

  mutate '      - id: upload' '      - name: publish from check
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/release-publish.sh" create
      - id: upload' check-publish.yml
  rules check-publish.yml
  want_exit 1
  want_says 'job check: runs release-publish.sh; publish alone does'

  mutate '        uses: ./../../_temp/birdtable-ci/actions/tree-proof # zizmor' '        uses: ./../../_temp/birdtable-ci/actions/verdict # zizmor' proof.yml
  rules proof.yml
  want_exit 1
  want_says 'job verdict does not run tree-proof'

  # The private modules: two secrets by name, read in job modules alone, and its token too.
  mutate '      modules-app-key:
        required: false' '      modules-app-key:
        required: false
      deploy-key:
        required: false' secret-more.yml
  rules secret-more.yml
  want_exit 1
  want_says 'a secret declared besides modules-app-id and modules-app-key'

  mutate '          OS_COMMAND: ${{ inputs.os-command }}' '          OS_COMMAND: ${{ secrets.modules-app-key }}' secret-guard.yml
  rules secret-guard.yml
  want_exit 1
  want_says 'a secret is read outside job modules'

  mutate "          HAS_KEY: \${{ secrets.modules-app-key != '' }}" "          HAS_KEY: \${{ secrets['modules-app-key'] != '' }}" secret-index.yml
  rules secret-index.yml
  want_exit 1
  want_says 'secrets read by index or whole; name each one as secrets.<name>'

  # No space after the opening braces: the same read, and no less red.
  mutate '          OS_COMMAND: ${{ inputs.os-command }}' "          OS_COMMAND: \${{secrets['modules-app-key']}}" secret-tight.yml
  rules secret-tight.yml
  want_exit 1
  want_says 'secrets read by index or whole; name each one as secrets.<name>'

  # The name is read without regard to case, and a } earlier in the expression ends nothing.
  mutate '          OS_COMMAND: ${{ inputs.os-command }}' "          OS_COMMAND: \${{ SECRETS['modules-app-key'] }}" secret-case.yml
  rules secret-case.yml
  want_exit 1
  want_says 'secrets read by index or whole; name each one as secrets.<name>'

  mutate '          OS_COMMAND: ${{ inputs.os-command }}' "          OS_COMMAND: \${{ format('{0}', secrets) }}" secret-brace.yml
  rules secret-brace.yml
  want_exit 1
  want_says 'secrets read by index or whole; name each one as secrets.<name>'

  mutate '          OS_COMMAND: ${{ inputs.os-command }}' '          OS_COMMAND: ${{ toJSON(secrets) }}' secret-whole.yml
  rules secret-whole.yml
  want_exit 1
  want_says 'secrets read by index or whole; name each one as secrets.<name>'

  mutate '          app-id: ${{ secrets.modules-app-id }}' '          app-id: ${{ secrets.GITHUB_TOKEN }}' secret-other.yml
  rules secret-other.yml
  want_exit 1
  want_says 'one besides modules-app-id and modules-app-key'

  mutate '          MODULES: ${{ runner.temp }}/private-modules' '          MODULES: ${{ steps.app.outputs.token }}' token-engine.yml
  rules token-engine.yml
  want_exit 1
  want_says 'an app token is read outside job modules'

  mutate '          permission-contents: read' '          permission-contents: read
          permission-actions: read' token-more.yml
  rules token-more.yml
  want_exit 1
  want_says 'the app token asks for more than contents: read'

  mutate "          repositories: \${{ join(fromJSON(inputs.private-modules), ',') }}
" '' token-all.yml
  rules token-all.yml
  want_exit 1
  want_says 'job modules: the app token is not contents: read on the repositories of private-modules'

  mutate '    needs: [guard, verdict, engine, modules]' '    needs: [guard, verdict, engine]' needs-modules.yml
  rules needs-modules.yml
  want_exit 1
  want_says 'job build: needs is not [guard, verdict, engine, modules]'

  # private-modules needs a private repository: guard and modules each pass its visibility.
  mutate '          PRIVATE_MODULES: ${{ inputs.private-modules }}
          VISIBILITY: ${{ github.event.repository.visibility }}
' '          PRIVATE_MODULES: ${{ inputs.private-modules }}
' vis-guard.yml
  rules vis-guard.yml
  want_exit 1
  want_says 'job guard does not pass VISIBILITY: ${{ github.event.repository.visibility }}'

  mutate '          STEP: fetch
          PRIVATE_MODULES: ${{ inputs.private-modules }}
          VISIBILITY: ${{ github.event.repository.visibility }}
' '          STEP: fetch
          PRIVATE_MODULES: ${{ inputs.private-modules }}
' vis-modules.yml
  rules vis-modules.yml
  want_exit 1
  want_says 'job modules does not pass VISIBILITY: ${{ github.event.repository.visibility }}'

  # The engine job's wiring, which no CI run goes through before a caller's release: its container
  # step and the upload of its record.
  mutate "      - name: the caller's engine-command, in engine-image
        id: container
        if: matrix.container != ''
" "      - name: the caller's engine-command, in engine-image
        if: matrix.container != ''
" engine-id.yml
  rules engine-id.yml
  want_exit 1
  want_says 'job engine: no step runs release-container.sh with id: container'

  mutate "        run: bash \"\$RUNNER_TEMP/birdtable-ci/go-lib/release-container.sh\"
" '        run: bash -euo pipefail -c "$ENGINE_COMMAND"
' engine-container.yml
  rules engine-container.yml
  want_exit 1
  want_says 'job engine: no step runs release-container.sh with id: container'

  mutate '      - id: image-upload
        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: runner-image-${{ matrix.pass }}-${{ matrix.target }}
          path: ${{ runner.temp }}/runner-image
          if-no-files-found: error
          retention-days: 7
' '' engine-record.yml
  rules engine-record.yml
  want_exit 1
  want_says 'job engine: does not upload runner-image-${{ matrix.pass }}-${{ matrix.target }}'

  mutate '          name: runner-image-${{ matrix.pass }}-${{ matrix.target }}
          path: ${{ runner.temp }}/runner-image
          if-no-files-found: error' '          name: runner-image-${{ matrix.pass }}-${{ matrix.target }}
          path: ${{ runner.temp }}/runner-image
          if-no-files-found: ignore' engine-record-files.yml
  rules engine-record-files.yml
  want_exit 1
  want_says 'job engine: does not upload runner-image-${{ matrix.pass }}-${{ matrix.target }}'

  # The darwin engine's start check: its script, its if:, its place after the uploads, and its red.
  local start="      - name: the darwin engine holds LC_UUID and starts
        if: startsWith(matrix.target, 'darwin_') && runner.os == 'macOS'
        env:
          TARGET: \${{ matrix.target }}
          ENGINE_PATH: \${{ inputs.engine-path }}
        run: bash \"\$RUNNER_TEMP/birdtable-ci/go-lib/release-start.sh\"
"
  local no_start='job engine: no step after its uploads runs release-start.sh'
  mutate "$start" '' engine-start.yml
  rules engine-start.yml
  want_exit 1
  want_says "$no_start"

  mutate "        if: startsWith(matrix.target, 'darwin_') && runner.os == 'macOS'
" "        if: startsWith(matrix.target, 'darwin_') && runner.os == 'macOS' && matrix.cgo
" engine-start-if.yml
  rules engine-start-if.yml
  want_exit 1
  want_says "$no_start"

  mutate "$start" '' engine-start-moved.yml
  mutate_again engine-start-moved.yml "      - name: the caller's engine-command, in engine-image
" "$start      - name: the caller's engine-command, in engine-image
"
  rules engine-start-moved.yml
  want_exit 1
  want_says "$no_start"

  mutate "      - name: the darwin engine holds LC_UUID and starts
" "      - name: the darwin engine holds LC_UUID and starts
        continue-on-error: true
" engine-start-continue.yml
  rules engine-start-continue.yml
  want_exit 1
  want_says 'job engine: continue-on-error; a red engine publishes nothing'

  # continue-on-error is let by in the engine job on the step that keeps the API call count, and nowhere else:
  # not on the engine's upload, the image record's, a step that takes the count's name or its artifact, or the job.
  local coe='job engine: continue-on-error; a red engine publishes nothing'
  local count='the step that keeps the API call count is not if: always(), continue-on-error: true and the upload'
  local upload='        uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
' name job
  for name in engine runner-image; do
    mutate "${upload}        with:
          name: $name-\${{ matrix.pass }}" "${upload}        continue-on-error: true
        with:
          name: $name-\${{ matrix.pass }}" "$name-continue.yml"
    rules "$name-continue.yml"
    want_exit 1
    want_says "$coe"
    want_not_says "$count"
  done

  mutate "      - id: engine-upload
${upload}        with:
          name: engine-" "      - name: keep the API call count
        if: always()
        continue-on-error: true
${upload}        with:
          name: engine-" engine-count-name.yml
  rules engine-count-name.yml
  want_exit 1
  want_says "$coe"
  want_says "job engine: $count"

  mutate "      - name: this pass's runner image
" "      - name: this pass's runner image
        continue-on-error: true # name: api-calls-
" engine-count-comment.yml
  rules engine-count-comment.yml
  want_exit 1
  want_says "$coe"

  mutate '    name: engine ${{ matrix.pass }} ${{ matrix.target }}
' '    name: engine ${{ matrix.pass }} ${{ matrix.target }}
    continue-on-error: true
' engine-job-continue.yml
  rules engine-job-continue.yml
  want_exit 1
  want_says "$coe"

  # The check job: continue-on-error on none of its steps, nor on the job, but on the count's.
  local ccoe='job check: continue-on-error; a red check publishes nothing'
  local order='job check: its steps are not, once each and in this order, release-check.sh with no if:'
  local checked='      - name: the two builds are the same, and the release staged
' fetched='      - if: fromJSON(needs.guard.outputs.run).digest
' compared='      - name: the runners install-digest names installed the same digest
' uploaded='      - id: upload
' at i=0
  for at in "$checked" "$fetched" "$compared" "$uploaded"; do
    i=$((i + 1))
    mutate_job check "$at" "$at        continue-on-error: true
" "check-continue-$i.yml"
    rules "check-continue-$i.yml"
    want_exit 1
    want_says "$ccoe"
  done
  mutate_job check '    timeout-minutes: 10
' '    timeout-minutes: 10
    continue-on-error: true
' check-job-continue.yml
  rules check-job-continue.yml
  want_exit 1
  want_says "$ccoe"
  want_not_says "$order"

  # Nor in any other job, on a step or on the job.
  for job in guard verdict modules build rebuild install os publish; do
    mutate_job "$job" "      - name: name go-lib's own commit
" "      - name: name go-lib's own commit
        continue-on-error: true
" "$job-step-continue.yml"
    rules "$job-step-continue.yml"
    want_exit 1
    want_says "job $job: continue-on-error; a red $job publishes nothing"
    mutate_job "$job" '    steps:
' '    continue-on-error: true
    steps:
' "$job-job-continue.yml"
    rules "$job-job-continue.yml"
    want_exit 1
    want_says "job $job: continue-on-error; a red $job publishes nothing"
  done

  # Its order: the digest steps gone, each alone and both; both after the upload; release-check.sh after it.
  local pair text
  pair=$(perl -0777 -ne 'print $1 if /(      - if: fromJSON\(needs\.guard\.outputs\.run\)\.digest\n.*?)      - id: upload\n/s' "$CI/$wf"; echo .)
  pair=${pair%.}
  text=${pair#*"$compared"}
  for at in "$pair" "${pair%"$compared$text"}" "$compared$text"; do
    i=$((i + 1))
    mutate_job check "$at" '' "check-order-$i.yml"
    rules "check-order-$i.yml"
    want_exit 1
    want_says "$order"
  done
  mutate_job check "$pair" '' check-late-digest.yml
  mutate_again check-late-digest.yml '      - name: report API calls
        if: always()
        env:
          JOB: check
' "$pair"'      - name: report API calls
        if: always()
        env:
          JOB: check
'
  rules check-late-digest.yml
  want_exit 1
  want_says "$order"
  text=$(perl -0777 -ne 'print $1 if /(      - name: the two builds are the same, and the release staged\n.*?release-check\.sh"\n)/s' "$CI/$wf"; echo .)
  text=${text%.}
  mutate_job check "$text" '' check-late.yml
  mutate_again check-late.yml '      - name: report API calls
        if: always()
        env:
          JOB: check
' "$text"'      - name: report API calls
        if: always()
        env:
          JOB: check
'
  rules check-late.yml
  want_exit 1
  want_says "$order"

  # What is built once, release-check.sh is told by guard's matrix alone: with the line gone or another in its place, red.
  local told='          ROWS: ${{ needs.guard.outputs.engine }}
          RUNNER_IMAGES:'
  for at in '          RUNNER_IMAGES:' '          ROWS: ${{ inputs.engine-targets }}
          RUNNER_IMAGES:'; do
    i=$((i + 1))
    mutate_job check "$told" "$at" "check-rows-$i.yml"
    rules "check-rows-$i.yml"
    want_exit 1
    want_says "$order"
  done

  # rebuild and check each take every engine, on a pass of their own: the other's is red.
  mutate_job rebuild '          PASS: rebuild' '          PASS: both' rebuild-pass.yml
  rules rebuild-pass.yml
  want_exit 1
  want_says 'job rebuild: the download of engine-* is not followed at once by the step that holds it'
  mutate_job check '          PASS: both' '          PASS: rebuild' check-pass.yml
  rules check-pass.yml
  want_exit 1
  want_says 'job check: the download of engine-* is not followed at once by the step that holds it'

  # build's own engines are build's alone: rebuild taking them as build does, download and pass both, is red.
  local taken='          pattern: engine-*
          path: ${{ runner.temp }}/artifacts/engines
          skip-decompress: true
      - name: each engine held to the digest its engine job gave, and this build'"'"'s put in engine-path
        if: fromJSON(needs.guard.outputs.run).engine
        env:
          ROWS: ${{ needs.guard.outputs.engine }}
          OUTPUTS: ${{ toJSON(needs.engine.outputs) }}
          PASS: rebuild'
  at=${taken/engine-\*/engine-build-*}
  at=${at/PASS: rebuild/PASS: build}
  mutate_job rebuild "$taken" "$at" rebuild-as-build.yml
  rules rebuild-as-build.yml
  want_exit 1
  want_says "job rebuild: downloads 'engine-build-*', an artifact whose digest no job gives"

  # The artifacts. Each download keeps its zip, in a folder of its own, and the next step holds it: for each kind,
  # with that step gone, on another if:, given another job's digest, or going on past its red, it is red.
  local what hold gone other
  for what in 'engine|release-modules' 'build|engine-build-*' 'rebuild|engine-*' 'install|release-build' \
    'check|release-build' 'check|release-rebuild' 'check|engine-*' 'check|runner-image-*' 'check|release-notes' \
    'check|install-digest-*' 'publish|${{ needs.check.outputs.artifact }}'; do
    job=${what%%|*} name=${what#*|}
    hold=$(JOB=$job NAME=$name perl -0777 -ne '($j) = /^  \Q$ENV{JOB}\E:\n(.*?)(?=^  [a-z]+:\n|\z)/ms;
      print $1 if $j =~ /          (?:name|pattern): \Q$ENV{NAME}\E\n          path: [^\n]+\n          skip-decompress: true\n(.*?release-artifacts\.sh" [a-z-]+\n)/s' "$CI/$wf"; echo .)
    hold=${hold%.}
    [ -n "$hold" ] || fail "no hold of $name in job $job"
    gone="job $job: the download of $name is not followed at once by the step that holds it, on the same if:"
    for other in '' "${hold/        env:/        if: always()
        env:}" "${hold/outputs/outputs.other}" "${hold%?} || true
" "${hold/        run:/        working-directory: other
        run:}"; do
      i=$((i + 1))
      mutate_job "$job" "$hold" "$other" "hold-$i.yml"
      rules "hold-$i.yml"
      want_exit 1
      want_says "$gone"
    done
  done
  for at in '|          skip-decompress: true
' '${{ runner.temp }}/built|${{ runner.temp }}/artifacts/build'; do
    i=$((i + 1))
    mutate_job check "${at#*|}" "${at%%|*}" "zip-$i.yml"
    rules "zip-$i.yml"
    want_exit 1
    want_says 'job check: the download of release-build does not keep its zip: skip-decompress: true, and a path: of its own'
  done
  mutate_job check '          name: release-rebuild
' '          name: release-other
' download-other.yml
  rules download-other.yml
  want_exit 1
  want_says "job check: downloads 'release-other', an artifact whose digest no job gives"

  # Each upload's digest is an output of its job, a matrix job's in the slot of its row and in no other.
  for at in 'guard|notes-upload' 'modules|modules-upload' 'engine|engine-upload' 'engine|image-upload' 'build|build-upload' \
    'rebuild|rebuild-upload' 'check|upload'; do
    job=${at%%|*} name=${at#*|}
    mutate_job "$job" "steps.$name.outputs.artifact-digest" "steps.$name.outputs.artifact-id" "$name-output.yml"
    rules "$name-output.yml"
    want_exit 1
    want_says "job $job: its outputs do not hold the digest of each artifact it uploads, word for word"
  done
  for at in 'engine|matrix.slot == 16 &&|matrix.slot == 15 &&' 'install|matrix.slot == 2 &&|matrix.slot == 1 &&'; do
    job=${at%%|*} at=${at#*|}
    mutate_job "$job" "${at%%|*}" "${at#*|}" "$job-slot.yml"
    rules "$job-slot.yml"
    want_exit 1
    want_says "job $job: its outputs do not hold the digest of each artifact it uploads, word for word"
  done
  mutate_job build '      - id: build-upload
        uses: ' '      - uses: ' upload-id.yml
  rules upload-id.yml
  want_exit 1
  want_says 'job build: uploads an artifact whose digest is no output of the job'

  # Nothing else is downloaded once release-check.sh has compared the builds.
  hold=$(perl -0777 -ne '($j) = /^  check:\n(.*?)(?=^  publish:\n)/ms; print $1 if $j =~ /(      - uses: actions\/download-artifact.*?release-artifacts\.sh" one\n)/s' "$CI/$wf"; echo .)
  hold=${hold%.}
  mutate_job check "$hold" '' download-late.yml
  mutate_again download-late.yml "$fetched" "$hold$fetched"
  rules download-late.yml
  want_exit 1
  want_says "$order"

  # Each of the five keeps its own if: and keys: an upload that runs past a red comparison, a second one, a
  # comparison that is skipped, on another if:, in another shell, or whose script goes on on the next line.
  local held
  for held in "$uploaded|$uploaded        if: always()
" "$uploaded|      - uses: actions/upload-artifact@v7
        with:
          name: other
$uploaded" "$checked|$checked        if: inputs.dry-run
" "$checked|$checked        shell: 'true {0}'
" "$fetched|      - if: always()
" "$compared        if: fromJSON(needs.guard.outputs.run).digest
|$compared        if: inputs.dry-run
" 'go-lib/release-check.sh"
|go-lib/release-check.sh"
          || true
' 'release-digest.sh" compare
|release-digest.sh" compare || true
'; do
    i=$((i + 1))
    mutate_job check "${held%%|*}" "${held#*|}" "check-held-$i.yml"
    rules "check-held-$i.yml"
    want_exit 1
    want_says "$order"
    want_not_says "$ccoe"
  done

  # A defaults: of a job, or another shell in the file's own, is every run: step's.
  mutate_job check '    timeout-minutes: 10
' "    timeout-minutes: 10
    defaults:
      run:
        shell: 'true {0}'
" check-defaults.yml
  rules check-defaults.yml
  want_exit 1
  want_says "defaults: is more than the file's own run: shell: bash"
  mutate '    shell: bash
' "    shell: 'true {0}'
" top-defaults.yml
  rules top-defaults.yml
  want_exit 1
  want_says "defaults: is more than the file's own run: shell: bash"
  # And the file has one: gone, or with no shell in it, it is red.
  for at in '' 'defaults:
  run:
'; do
    mutate 'defaults:
  run:
    shell: bash
' "$at" no-defaults.yml
    rules no-defaults.yml
    want_exit 1
    want_says 'no defaults: run: shell: bash at the top'
  done

  # Every other spelling of a key that GitHub reads as the same one: in the engine and check jobs
  # continue-on-error is red by its own rule too, and any key is red by the rule of the keys.
  local plain='a key is not written plain' key why
  for job in engine check; do
    for key in '"continue-on-error": true|in quotes' "'continue-on-error': true|in quotes" \
      'continue-on-error : true|a space before its colon' '? continue-on-error|after a ?'; do
      i=$((i + 1))
      mutate_job "$job" '      - name: count API calls
' "      - name: count API calls
        ${key%|*}
" "spelled-$i.yml"
      rules "spelled-$i.yml"
      want_exit 1
      want_says "$plain (${key#*|})"
      want_says "job $job: continue-on-error; a red $job publishes nothing"
    done
  done
  for key in '"if": false|in quotes' "'shell': bash|in quotes" 'working-directory : dist|a space before its colon' \
    '"continue\x2don-error": true|in quotes' 'env: {A: b}|in a {...} mapping' 'env: &a|an anchor, an alias or a tag' \
    'env: *a|an anchor, an alias or a tag' '!!str if: false|an anchor, an alias or a tag'; do
    i=$((i + 1))
    mutate_job engine '      - name: count API calls
' "      - name: count API calls
        ${key%|*}
" "spelled-$i.yml"
    rules "spelled-$i.yml"
    want_exit 1
    want_says "$plain (${key#*|})"
  done
  for key in '- {name: x, run: "true"}|in a {...} mapping' '-|a dash alone on its line' '- *a|an anchor, an alias or a tag'; do
    i=$((i + 1))
    mutate_job check "$uploaded" "      ${key%|*}
$uploaded" "spelled-$i.yml"
    rules "spelled-$i.yml"
    want_exit 1
    want_says "$plain (${key#*|})"
  done
  # A [...] that goes on past its line, whatever its later lines hold, and one that only looks closed.
  for key in 'needs: [a,
          b, {"if": false}]' 'needs: [
          b, {"if": false}]' 'needs: ["a]
          b", {"if": false}]' 'needs: [[a]
          , {"if": false}]'; do
    i=$((i + 1))
    mutate_job engine '      - name: count API calls
' "      - name: count API calls
        $key
" "spelled-$i.yml"
    rules "spelled-$i.yml"
    want_exit 1
    want_says "$plain (in a [...] of several lines, which may hold one)"
  done
  # A step's own shell:, in a job no other rule holds to its keys, first in the step too.
  local shell="a shell: besides that of the file's defaults:"
  for job in os guard publish; do
    mutate_job "$job" '    steps:
' '    steps:
      - name: another shell
        shell: sh
        run: make | tee log
' "shell-$job.yml"
    rules "shell-$job.yml"
    want_exit 1
    want_says "$shell"
  done
  mutate_job os '    steps:
' '    steps:
      - shell: bash
        run: make
' shell-first.yml
  rules shell-first.yml
  want_exit 1
  want_says "$shell"
  # The same text in a script is no key.
  mutate_job os '    steps:
' '    steps:
      - run: |
          shell: sh
' shell-text.yml
  rules shell-text.yml
  want_not_says "$shell"

  # A { that is last on its line, or has a comment alone after it: over a key, an action, a job's write and a job.
  for key in '- {
          name: x, "if": false
        }' '- { # a step
          uses: actions/checkout@main,
        }'; do
    i=$((i + 1))
    mutate_job check "$uploaded" "      $key
$uploaded" "spelled-$i.yml"
    rules "spelled-$i.yml"
    want_exit 1
    want_says "$plain (in a {...} mapping)"
  done
  mutate_job build '    steps:
' '    permissions: {
      contents: write,
    }
    steps:
' brace-write.yml
  rules brace-write.yml
  want_exit 1
  want_says "$plain (in a {...} mapping)"
  mutate '
jobs:
' '
jobs:
  extra: {
    runs-on: ubuntu-latest
  }
' brace-job.yml
  rules brace-job.yml
  want_exit 1
  want_says "$plain (in a {...} mapping)"
  # In a file beside it too; and not in a script, where such a line is text.
  mkdir -p "$work/beside"
  cp "$CI/$wf" "$CI/.github/workflows/canary-publish-if.yml" "$work/beside/"
  printf '%s\n' 'jobs:' '  a:' '    steps:' '      - run: |' '          "if": false' '          x : y' >"$work/beside/other.yml"
  rules beside/go-release.yml
  want_exit 0
  printf '%s\n' '        "if": false' >>"$work/beside/other.yml"
  rules beside/go-release.yml
  want_exit 1
  want_says "other.yml:7: $plain (in quotes)"

  # Every step that keeps the count has it: in engine, in another job, and under another name.
  local kept='      - name: keep the API call count
        if: always()
        continue-on-error: true
'
  for job in engine publish; do
    mutate_job "$job" "$kept" '      - name: keep the API call count
        if: always()
' "$job-count.yml"
    rules "$job-count.yml"
    want_exit 1
    want_says "job $job: $count"
    want_not_says "$coe"
  done
  mutate_job guard "$kept" '      - name: the count
        if: always()
' guard-count-renamed.yml
  rules guard-count-renamed.yml
  want_exit 1
  want_says "job guard: $count"

  # Nothing else in that step: a shell: that runs nothing, another folder, a longer time.
  local more='job engine: the step that runs release-start.sh holds more than its name:, if:, env: (TARGET and ENGINE_PATH) and run:'
  local run_line="        run: bash \"\$RUNNER_TEMP/birdtable-ci/go-lib/release-start.sh\"
"
  mutate "$run_line" "        shell: 'true {0}'
$run_line" engine-start-shell.yml
  rules engine-start-shell.yml
  want_exit 1
  want_says "$more"

  mutate "$run_line" "        working-directory: dist
$run_line" engine-start-folder.yml
  rules engine-start-folder.yml
  want_exit 1
  want_says "$more"

  mutate "$run_line" "          START_SECONDS: '9999'
$run_line" engine-start-env.yml
  rules engine-start-env.yml
  want_exit 1
  want_says "$more"

  # The engine job uploads an engine before it can refuse it: build and rebuild each keep the condition
  # that it did not, and nothing beside it lets them run.
  local other cond="
      && (needs.engine.result == 'success' || (needs.engine.result == 'skipped' && !fromJSON(needs.guard.outputs.run).engine))"
  for job in build rebuild; do
    other=build
    [ "$job" = rebuild ] || other=rebuild
    mutate_job "$job" "$cond" '' "$job-no-engine.yml"
    rules "$job-no-engine.yml"
    want_exit 1
    want_says "job $job: if: is not !cancelled() && needs.guard.result == 'success'"
    want_not_says "job $other: if: is not"
  done
  mutate_job build "$cond" "$cond || always()" build-engine-or.yml
  rules build-engine-or.yml
  want_exit 1
  want_says 'job build: if: is not !cancelled()'
}
break_file=go-lib/rules.sh
break_from='if (builds[j] && !tagged[j])'
break_to='if (builds[j] && !builds[j])'
