# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: changie copies the files under its changesDir into its changelog, so their links lead from the
# changelog's folder: a link there to a file beside the changelog is green, and one to no file is red.
check() {
  put .changie.yaml 'changesDir: .changes' 'unreleasedDir: unreleased' "changelogPath: 'CHANGELOG.md'"
  put CHANGELOG.md '# Changelog' '[redact](redact/README.md)'
  put redact/README.md '# redact'
  put .changes/v0.10.0.md '## v0.10.0' '* [redact](redact/README.md) and [gone](gone/README.md)'
  put docs/a.md '[redact](redact/README.md)'
  commit_work head >/dev/null
  run go-lib/docs.sh WHOLE=true
  want_exit 1
  want_says 'docs: .changes/v0.10.0.md: the link gone/README.md leads nowhere'
  want_not_says 'docs: .changes/v0.10.0.md: the link redact/README.md'
  want_says 'docs: docs/a.md: the link redact/README.md leads nowhere'
  want_says 'docs: read the links of 4 Markdown file(s)'
}
break_file=go-lib/docs.sh
break_from='then dir=$changelog_dir; fi'
break_to='then :; fi'
