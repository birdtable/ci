# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-release.yml: verdict runs release-nightly.sh when nightly-vuln is set, after tree-proof, with that
# input, the tag's commit, the repository and the token, and its failure fails the job.
# shellcheck source=tests/release/step-nightly-common.sh
. "$suite_dir/step-nightly-common.sh"
check() { held nightly-vuln NIGHTLY release-nightly.sh; }
break_file=.github/workflows/go-release.yml
IFS= read -r -d '' break_from <<'STEP' || true
      - name: the nightly's vulnerability scan passed at the tag's module graph
        if: inputs.nightly-vuln != ''
        env:
          GH_TOKEN: ${{ github.token }}
          REPO: ${{ github.repository }}
          SHA: ${{ needs.guard.outputs.sha }}
          NIGHTLY: ${{ inputs.nightly-vuln }}
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/release-nightly.sh"
STEP
break_to=''
