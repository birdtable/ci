# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: a link with a URI scheme is not relative, a file docs-skip names is not read, and a docs-skip
# line that is a glob, a folder or no tracked file is red.
check() {
  put docs/a.md '[d](data:text/html;base64,PGI+) [j](javascript:alert) [v](VbScript:x) [gone](gone.md)'
  put fixtures/bad.md '[r](relative)'
  put fixtures/other.md '[o](other-gone)'
  commit_work head >/dev/null
  run go-lib/docs.sh WHOLE=true $'DOCS_SKIP=  fixtures/bad.md  \n\n'
  want_exit 1
  want_says 'docs: docs/a.md: the link gone.md leads nowhere'
  want_not_says 'the link data:'
  want_not_says 'the link javascript:'
  want_not_says 'the link VbScript:'
  want_not_says 'the link relative'
  want_says 'docs: not reading the links of fixtures/bad.md (docs-skip)'
  want_says 'docs: fixtures/other.md: the link other-gone leads nowhere'
  run go-lib/docs.sh WHOLE=true $'DOCS_SKIP=fixtures\nfixtures/*.md\nnone.md'
  want_exit 1
  want_says 'docs: docs-skip: fixtures is not a tracked Markdown file'
  want_says 'docs: docs-skip: fixtures/*.md is not a tracked Markdown file'
  want_says 'docs: docs-skip: none.md is not a tracked Markdown file'
  want_says 'docs: fixtures/bad.md: the link relative leads nowhere'
}
break_file=go-lib/docs.sh
break_from='  [[ $skip != *$'
break_to='  true || [[ $skip != *$'
