# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Every checkout of the caller takes the whole history or the fetch-depth setting: go-lib.yml and
# go-nightly.yml as they are keep that; a copy of either with one fetch-depth line taken out is red.
check() {
  local wf
  for wf in go-lib go-nightly; do
    run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/$wf.yml"
    want_exit 0
    mkdir -p "$work/depth"
    cp "$CI/.github/workflows/$wf.yml" "$work/depth/"
    perl -0777 -pi -e 's/\n[ ]+fetch-depth: \$\{\{ inputs\.fetch-depth \}\}// or die "no fetch-depth line\n"' "$work/depth/$wf.yml" ||
      fail "mutate: $wf.yml has no fetch-depth setting on a checkout"
    run go-lib/rules.sh "WORKFLOW=depth/$wf.yml"
    want_exit 1
    want_says 'checks the caller out without fetch-depth: 0 or the fetch-depth setting'
  done
}
break_file=go-lib/rules.sh
break_from='if ((profile == "go-lib" || profile == "go-nightly" || profile == "go-flake-hunt") && costep && cocaller && !codepth) bad'
break_to='if (0) bad'
