# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: the relative links of the changed Markdown files must lead to a file of the tree; web links,
# mail links and anchors are passed over, and an unchanged file is not read.
check() {
  local base
  put README.md '# m'
  put docs/a.md 'See [the missing page](gone.md).'
  base=$(commit_work base)
  put docs/b.md '[a](a.md) [up](../README.md#m) [web](https://example.com/x) [top](#top)' '[broken](missing.md "a title")'
  commit_work head >/dev/null
  run go-lib/docs.sh "BASE=$base"
  want_exit 1
  want_says '::error title=go-lib::docs: docs/b.md: the link missing.md leads nowhere'
  want_not_says 'the link a.md'
  want_not_says 'README.md leads nowhere'
  want_not_says 'gone.md'
  want_says 'docs: read the links of 1 Markdown file(s)'
}
break_file=go-lib/docs.sh
break_from='    [ -e "$resolved" ] || bad'
break_to='    [ -n "$resolved" ] || bad'
