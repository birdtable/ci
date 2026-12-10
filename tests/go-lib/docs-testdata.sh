# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: a Markdown file under any testdata/ folder is not read, since a test may need its links broken;
# the same broken link outside one is still red, and a folder whose name only ends in testdata is read.
check() {
  put testdata/a.md '[x](under-root.md)'
  put pkg/testdata/deep/b.md '[x](under-pkg.md)'
  put mytestdata/c.md '[x](near.md)'
  commit_work head >/dev/null
  run go-lib/docs.sh WHOLE=true
  want_exit 1
  want_says 'docs: mytestdata/c.md: the link near.md leads nowhere'
  want_not_says 'under-root.md'
  want_not_says 'under-pkg.md'
}
break_file=go-lib/docs.sh
break_from='  case /$f in */testdata/*) continue ;; esac'
break_to='  :'
