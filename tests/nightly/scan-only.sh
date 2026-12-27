# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A dispatch with scan-only: true is unmoved without asking GitHub, and its plan holds deps and the
# scan's legs and nothing else. The moved step, the plan step and settings all get the input.
check() {
  stub_cmd gh 'echo "gh: asked" >&2; exit 1'
  run go-lib/moved.sh EVENT=workflow_dispatch SCAN_ONLY=true
  want_exit 0
  want_out moved false
  want_says 'moved: false: scan-only: the vulnerability scan alone'
  run go-lib/plan.sh NIGHTLY=true "MOVED=$(got moved)" SCAN_ONLY=true TEST=true FULL=true 'DOMAINS=["core"]' \
    'RACE_PARTS=["core"]' 'OS=["ubuntu-latest","macos-latest"]' FUZZTIME=2m VULN_CGO=true 'VULN_GOOS=["linux","darwin","windows"]'
  want_exit 0
  want_jq run '[to_entries[] | select(.value) | .key] | sort == ["deps", "deps-leg", "deps-leg-macos"]' 'deps and its legs alone'
  want_says 'go-lib: plan: scan-only: deps alone'
  [ "$(grep -cF 'SCAN_ONLY: ${{ inputs.scan-only }}' "$CI/.github/workflows/go-nightly.yml")" = 3 ] ||
    fail 'go-nightly.yml: the settings, moved and plan steps do not each get SCAN_ONLY'
}
break_file=go-lib/moved.sh
break_from='true) answer false "scan-only: the vulnerability scan alone" ;;'
break_to='true) ;;'
