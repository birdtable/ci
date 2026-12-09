# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Every checkout of the caller takes the whole history or the fetch-depth setting: go-lib.yml as it is
# keeps that; a copy with one fetch-depth line taken out is red.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-lib.yml"
  want_exit 0
  mkdir -p "$work/depth"
  cp "$CI/.github/workflows/go-lib.yml" "$work/depth/"
  perl -0777 -pi -e 's/\n[ ]+fetch-depth: \$\{\{ inputs\.fetch-depth \}\}// or die "no fetch-depth line\n"' "$work/depth/go-lib.yml" ||
    fail 'mutate: go-lib.yml has no fetch-depth setting on a checkout'
  run go-lib/rules.sh WORKFLOW=depth/go-lib.yml
  want_exit 1
  want_says 'checks the caller out without fetch-depth: 0 or the fetch-depth setting'
}
break_file=go-lib/rules.sh
break_from='if (profile == "go-lib" && costep && cocaller && !codepth) bad'
break_to='if (0) bad'
