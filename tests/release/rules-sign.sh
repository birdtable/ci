# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The workflow rules of go-release.yml's signature. The sign job holds the run's identity, so it is what
# rules.sh holds, word for word: a copy is red whose sign job has an environment, a cache, a secret, a
# checkout of the caller's or a command of the caller's; whose scopes are more or fewer than its three; that
# runs with nothing asked for, or past a red check; that signs another folder, does not hold check's release,
# or whose actions/attest is not at a full commit. So is id-token: write or attestations: write in another job
# or at the top, actions/attest in another job, and a publish that runs past a red sign or one that was asked
# for and skipped, takes the attestation without its digest, holds it to another workflow, or does not say
# whether one was asked for. The fixture's sign may differ by its one term and nothing else.
# shellcheck source=tests/release/rules-common.sh
. "$suite_dir/rules-common.sh"
check() {
  local words="job sign: is not, word for word, the job that holds check's release to its digest"
  local begin='      - name: sign the assets and the checksums file
' subject='          subject-path: ${{ runner.temp }}/release/assets
' scopes='      contents: read
      id-token: write
      attestations: write
' action=actions/attest@1e69f48acb82d1966a394da916b4c1698aa569d6
  local write="a write permission besides publish's contents: write and sign's id-token: write and attestations: write"
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  # $1 the copy's name, $2 text of the job, $3 what it becomes.
  sign_red() {
    mutate_job sign "$2" "$3" "sign-$1.yml"
    rules "sign-$1.yml"
    want_exit 1
    want_says "$words"
  }
  sign_red environment '    timeout-minutes: 10
' '    timeout-minutes: 10
    environment: npm
'
  sign_red cache "$begin" "      - uses: actions/cache@0057852bfaa89a56745cba8c7296529d2fc39830 # v4.3.0
        with:
          path: \${{ runner.temp }}/release
          key: release
$begin"
  sign_red secret "$subject" "$subject          github-token: \${{ secrets.MODULES_APP_KEY }}
"
  want_says 'a secret is read outside job modules'
  sign_red checkout "$begin" "      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
$begin"
  sign_red command "$begin" "      - name: the caller's command
        env:
          BUILD_COMMAND: \${{ inputs.build-command }}
        run: bash -euo pipefail -c \"\$BUILD_COMMAND\"
$begin"
  sign_red asked " && needs.guard.outputs.sign == 'true'" ''
  sign_red check-red " && needs.check.result == 'success'" ''
  sign_red runner 'runs-on: ubuntu-latest' 'runs-on: ${{ inputs.runner }}'
  sign_red subject "$subject" '          subject-path: ${{ runner.temp }}/release
'
  sign_red predicate "$subject" "$subject          predicate-type: https://example.com/other
"
  sign_red continue "$begin" "$begin        continue-on-error: true
"
  sign_red after '      - name: report API calls
' '      - name: one thing more
        run: echo more
      - name: report API calls
'

  # The three scopes, no more and no fewer, in a block of their own.
  sign_red metadata "$scopes" "$scopes      artifact-metadata: write
"
  want_says 'job sign: permissions holds more than contents: read, id-token: write and attestations: write'
  want_says "$write"
  sign_red contents "$scopes" "${scopes/contents: read/contents: write}"
  want_says 'job sign: permissions holds more than'
  want_says "$write"
  sign_red read-more "$scopes" "$scopes      packages: read
"
  want_says 'job sign: permissions holds more than'
  sign_red no-id "$scopes" "${scopes/      id-token: write$'\n'/}"
  sign_red no-attestations "$scopes" "${scopes/      attestations: write$'\n'/}"
  sign_red all "    permissions:
$scopes" '    permissions: write-all
'
  want_says 'job sign: permissions is not a block of its own'

  # Its download is held to the digest check gave.
  sign_red held '          DIGEST: ${{ needs.check.outputs.digest }}
' '          DIGEST: ${{ needs.build.outputs.digest }}
'
  # The first four steps are the engine job's.
  mutate_job sign 'run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci"' 'run: mv .birdtable-ci "$RUNNER_TEMP/birdtable-ci" && env' sign-first.yml
  rules sign-first.yml
  want_exit 1
  want_says 'job sign: its first four steps are not those of job engine'

  # The action at a full commit: not a tag, a branch, a short commit, or a longer one.
  local at i=0
  for at in v4 main "${action#*@}0" 1e69f48acb82; do
    i=$((i + 1))
    mutate_job sign "$action" "actions/attest@$at" "sign-at-$i.yml"
    rules "sign-at-$i.yml"
    want_exit 1
    want_says 'job sign: actions/attest is not at a full commit'
  done

  # Neither scope anywhere else: in each other kind of job, beside publish's own, and at the top.
  local scope job
  for scope in id-token attestations; do
    for job in guard build check; do
      mutate_job "$job" '    steps:
' "    permissions:
      contents: read
      $scope: write
    steps:
" "$job-$scope.yml"
      rules "$job-$scope.yml"
      want_exit 1
      want_says "$write"
      want_says 'a job sets its own permissions; publish and sign alone do'
    done
    mutate_job publish '      contents: write
' "      contents: write
      $scope: write
" "publish-$scope.yml"
    rules "publish-$scope.yml"
    want_exit 1
    want_says "$write"
    want_says 'job publish: permissions holds more than contents: write'
    mutate '  contents: read
  actions: read
' "  contents: read
  actions: read
  $scope: write
" "top-$scope.yml"
    rules "top-$scope.yml"
    want_exit 1
    want_says "$write"
  done
  mutate_job check '      - id: upload
' "      - uses: $action # v4.2.2
        with:
          subject-path: dist
      - id: upload
" check-attest.yml
  rules check-attest.yml
  want_exit 1
  want_says 'job check: uses actions/attest; sign alone does'

  # publish past a red sign, and past one that was asked for and skipped.
  local pubif='job publish: if: is not ${{ !cancelled()'
  mutate_job publish " && (needs.sign.result == 'success' || (needs.sign.result == 'skipped' && needs.guard.outputs.sign != 'true'))" '' publish-sign-red.yml
  rules publish-sign-red.yml
  want_exit 1
  want_says "$pubif"
  mutate_job publish " && needs.guard.outputs.sign != 'true'" '' publish-sign-skipped.yml
  rules publish-sign-skipped.yml
  want_exit 1
  want_says "$pubif"

  # publish says itself what was asked for, from the input, and holds the attestation to this workflow.
  local steps_words='job publish: its steps are not, once each and in this order, release-publish.sh hold, create, read and public'
  mutate_job publish "      ATTEST: \${{ inputs.attest && 'true' || 'false' }}
" "      ATTEST: \${{ needs.guard.outputs.sign }}
" publish-attest.yml
  rules publish-attest.yml
  want_exit 1
  want_says 'job publish: does not pass ATTEST: ${{ inputs.attest'
  local change
  for change in 'SIGNER: birdtable/ci/.github/workflows/go-release.yml|SIGNER: birdtable/ci/.github/workflows/' \
    'SIGNER: birdtable/ci/.github/workflows/go-release.yml|SIGNER: ${{ inputs.signer }}' \
    'SIGNER_SHA: ${{ job.workflow_sha }}|SIGNER_SHA: ${{ needs.guard.outputs.sha }}' \
    'BUNDLE: ${{ runner.temp }}/attestation/attestation.json|BUNDLE: ${{ runner.temp }}/release/attestation.json' \
    'release-publish.sh" hold|release-publish.sh" read' 'release-publish.sh" hold|release-publish.sh" hold || true'; do
    i=$((i + 1))
    mutate_job publish "${change%%|*}" "${change#*|}" "publish-signer-$i.yml"
    rules "publish-signer-$i.yml"
    want_exit 1
    want_says "$steps_words"
  done
  mutate_job publish '          DIGEST: ${{ needs.sign.outputs.digest }}
' '          DIGEST: ${{ needs.check.outputs.digest }}
' publish-digest.yml
  rules publish-digest.yml
  want_exit 1
  want_says 'job publish: the download of release-attestation is not followed at once by the step that holds it'

  # guard and check are told too.
  for job in guard check; do
    mutate_job "$job" "          ATTEST: \${{ inputs.attest && 'true' || 'false' }}
" '' "$job-attest.yml"
    rules "$job-attest.yml"
    want_exit 1
    want_says "job $job: does not pass ATTEST: "
  done

  mutate '
  sign:
' '
  seal:
' sign-renamed.yml
  rules sign-renamed.yml
  want_exit 1
  want_says 'the release has twelve jobs'

  # The canary's sign has one term of its own, and no other.
  mutate 'name: go-release' 'name: go-release' fixture-term.yml
  fold_fixture " && inputs.sign != 'skipped' }}" " && inputs.sign != 'red' }}"
  rules fixture-term.yml
  want_exit 1
  want_says "canary-publish-if.yml:1: job sign: its needs: and if: are not go-release.yml's, word for word"
}
break_file=go-lib/rules.sh
break_from='if (jobhead["sign"] laststeps["sign"] != signwant())'
break_to='if (jobhead["sign"] laststeps["sign"] == "")'
