# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# release-plan.sh: the defaults plan build-matrix for each target and api; an empty build-targets
# turns build-matrix off and api false turns api off; each setting it cannot read is refused before
# anything runs, naming the setting.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest","macos-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64","windows/arm64"]' \
    API=true 'MODULES=["."]' "$@"
}
check() {
  plan
  want_exit 0
  want_out run '{"modules":false,"build-matrix":true,"api":true,"extra-check":false}'
  want_out targets '[{"target":"linux/amd64"},{"target":"windows/arm64"}]'
  want_says 'release-plan: os-proof report; build-matrix linux/amd64 windows/arm64; api true; extra-check off'

  plan 'BUILD_TARGETS=[]' API=false
  want_exit 0
  want_out run '{"modules":false,"build-matrix":false,"api":false,"extra-check":false}'
  want_says 'build-matrix off; api false'

  plan 'PRIVATE_MODULES=["go-secret"]'
  want_exit 0
  want_jq run '.modules == true' 'private-modules naming a repository plans modules'
  plan 'PRIVATE_MODULES="go-secret"'
  want_exit 1
  want_says 'go-release-proof: refused: private-modules is not a JSON list of repository names'
  plan 'PRIVATE_MODULES=["go-secret,other"]'
  want_exit 1
  want_says "go-release-proof: refused: private-modules names \"go-secret,other\", which is not a repository name"

  plan OS_PROOF=always
  want_exit 1
  want_says 'go-release-proof: refused: os-proof is not one of require report off'
  plan API=yes
  want_exit 1
  want_says 'go-release-proof: refused: api is not true or false'
  plan API_NEXT=v0.8
  want_exit 1
  want_says 'go-release-proof: refused: api-next is not empty or a tag such as v0.8.0 or tools/v0.8.0'
  plan 'OS=[]'
  want_exit 1
  want_says 'go-release-proof: refused: os is not a JSON list of runner labels'
  plan 'OS_PROOF_PATHS=["nightly.yml"]'
  want_exit 1
  want_says 'go-release-proof: refused: os-proof-paths is not a JSON list of files under .github/workflows'
  plan 'BUILD_TARGETS=["linux"]'
  want_exit 1
  want_says 'go-release-proof: refused: build-targets is not a JSON list of GOOS/GOARCH'
  plan 'MODULES=["../x"]'
  want_exit 1
  want_says 'go-release-proof: refused: modules is not a JSON list of folders inside the repository'
}
break_file=go-lib/release-plan.sh
break_from='[unique[] | {target: .}]'
break_to='[unique[] | {target: .}] | .[:1]'
