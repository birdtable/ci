# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The vulnerability scan's artifact is a contract a release reads by name: go-nightly.yml as it is
# uploads it; a copy that names it otherwise is red.
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/.github/workflows/go-nightly.yml"
  want_exit 0
  mkdir -p "$work/vuln"
  cp "$CI/.github/workflows/go-nightly.yml" "$work/vuln/"
  perl -0777 -pi -e 's/name: vuln-\$/name: scan-\$/ or die "no vuln artifact\n"' "$work/vuln/go-nightly.yml" ||
    fail 'mutate: go-nightly.yml uploads no vuln artifact'
  run go-lib/rules.sh WORKFLOW=vuln/go-nightly.yml
  want_exit 1
  want_says 'job deps does not upload the artifact vuln-<vuln-sha>'
}
break_file=go-lib/rules.sh
break_from='if (profile == "go-nightly" && !record) bad'
break_to='if (0) bad'
