# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# go-release.yml: verdict runs release-nightly-jobs.sh when nightly-jobs is set, after tree-proof, with
# that input, the tag's commit, the repository and the token, and its failure fails the job.
# shellcheck source=tests/release/step-nightly-common.sh
. "$suite_dir/step-nightly-common.sh"
check() { held nightly-jobs NIGHTLY_JOBS release-nightly-jobs.sh; }
break_file=.github/workflows/go-release.yml
IFS= read -r -d '' break_from <<'STEP' || true
      - name: the named jobs of the nightly passed at the tag's commit
        if: inputs.nightly-jobs != ''
        env:
          GH_TOKEN: ${{ github.token }}
          REPO: ${{ github.repository }}
          SHA: ${{ needs.guard.outputs.sha }}
          NIGHTLY_JOBS: ${{ inputs.nightly-jobs }}
        run: bash "$RUNNER_TEMP/birdtable-ci/go-lib/release-nightly-jobs.sh"
STEP
break_to=''
