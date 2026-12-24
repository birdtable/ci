# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# An Intel macOS runner's legs are report-only, so a run whose only macOS runners are Intel names no
# tree, and says why. Beside macos-latest it names one, and macos: never names one as before. Only a
# pull request under macos: label is told to add ci:os.
tree=0123456789abcdef0123456789abcdef01234567
says="proof: no tree: the run's only macOS runners are Intel ones, whose legs are report-only: gate does not read them"
check() {
  local r
  for r in macos-26-intel macos-13 macos-15-large; do
    run go-lib/proof.sh GATE=success FULL=true EVENT=schedule TREE=$tree MACOS=always "OS=[\"ubuntu-latest\",\"$r\"]"
    want_exit 0
    want_out proof-tree ''
    want_says "$says"
    want_not_says 'ci:os'
  done
  run go-lib/proof.sh GATE=success FULL=true EVENT=pull_request 'LABELS=["ci:full"]' TREE=$tree PROOF_FROM_LABEL=true \
    MACOS=label 'OS=["ubuntu-latest","macos-26-intel"]'
  want_out proof-tree ''
  want_says "$says; the ci:os label adds macos-latest, read at the next push or after draft and ready"
  run go-lib/proof.sh GATE=success FULL=true EVENT=schedule TREE=$tree MACOS=always \
    'OS=["ubuntu-latest","macos-26-intel","macos-latest"]'
  want_out proof-tree "$tree"
  run go-lib/proof.sh GATE=success FULL=true EVENT=push TREE=$tree MACOS=never 'OS=["ubuntu-latest","macos-26-intel"]'
  want_out proof-tree "$tree"
}
break_file=go-lib/proof.sh
break_from='      if is_intel_macos "$r"; then'
break_to='      if false; then'
