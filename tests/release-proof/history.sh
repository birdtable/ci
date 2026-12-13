# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# extra-checks-history on a release proof: false by default, so an extra-check job checks out the tag's
# commit alone; true, the whole history and its tags. No other value is taken. The workflow gives the
# extra-check job the plan's depth, and a task that runs git describe fails on the shallow clone and
# passes on the whole one.
plan() { # $@ NAME=value over the defaults
  run go-lib/release-plan.sh OS_PROOF=report 'OS=["ubuntu-latest"]' \
    'OS_PROOF_PATHS=[".github/workflows/nightly.yml"]' 'BUILD_TARGETS=["linux/amd64"]' \
    API=true 'MODULES=["."]' 'EXTRA_CHECKS=["describe"]' "$@"
}
describe() { # $1 the plan's depth: a clone of a two-commit repository with a tag on the first, then git describe
  local src=$work/history-src dst=$work/history-$1
  rm -rf "$src" "$dst"
  git init -q "$src"
  git -C "$src" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
  git -C "$src" tag v1.0.0
  git -C "$src" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m two
  if [ "$1" = 0 ]; then git clone -q "file://$src" "$dst"; else git clone -q --depth "$1" "file://$src" "$dst"; fi
  git -C "$dst" describe --tags --abbrev=0 >/dev/null 2>&1
}
check() {
  local d
  plan
  want_exit 0
  want_out depth 1
  d=$(got depth)
  ! describe "$d" || fail "a clone at the default depth finds the last tag"
  plan EXTRA_CHECKS_HISTORY=false
  want_out depth 1
  plan EXTRA_CHECKS_HISTORY=true
  want_exit 0
  want_out depth 0
  d=$(got depth)
  describe "$d" || fail "a clone at the history's depth does not find the last tag"
  plan EXTRA_CHECKS_HISTORY=2
  want_exit 1
  want_says 'go-release-proof: refused: extra-checks-history is not true or false'
  plan EXTRA_CHECKS_HISTORY=yes
  want_exit 1
  grep -qF 'fetch-depth: ${{ needs.proof.outputs.depth }}' "$CI/.github/workflows/go-release-proof.yml" ||
    fail "go-release-proof.yml: the extra-check job does not take the plan's depth"
}
break_file=go-lib/release-plan.sh
break_from='out depth "$([ "${EXTRA_CHECKS_HISTORY:-false}" = true ] && echo 0 || echo 1)"'
break_to='out depth 1'
