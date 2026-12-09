# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: what reads as a link inside code is none: a fenced block of either mark, a block in a quote
# and a code span are passed over, and the prose after a closed block is still read.
check() {
  put README.md '# m' \
    '```go' 'e, ok := errors.AsType[proc.Ended](err)' '```' \
    '~~~~' '~~~' '[x](inside.md)' '~~~~' \
    '> ```' '> [x](quoted.md)' '> ```' \
    'Call `f[T](span)`, then [the `x` page](after.md).'
  commit_work head >/dev/null
  run go-lib/docs.sh WHOLE=true
  want_exit 1
  want_says '::error title=go-lib::docs: README.md: the link after.md leads nowhere'
  want_not_says 'the link err'
  want_not_says 'inside.md'
  want_not_says 'quoted.md'
  want_not_says 'the link span'
}
break_file=go-lib/docs.sh
break_from='    { gsub(/`[^`]+`/, ""); print }'
break_to='    { print }'
