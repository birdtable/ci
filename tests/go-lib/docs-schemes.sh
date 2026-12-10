# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# docs: a link with a URI scheme is not relative and is passed over; a relative link that leads
# nowhere beside it is still red.
check() {
  put docs/a.md '[d](data:text/html;base64,PGI+) [j](javascript:alert) [v](VbScript:x) [gone](gone.md)'
  commit_work head >/dev/null
  run go-lib/docs.sh WHOLE=true
  want_exit 1
  want_says 'docs: docs/a.md: the link gone.md leads nowhere'
  want_not_says 'the link data:'
  want_not_says 'the link javascript:'
  want_not_says 'the link VbScript:'
}
break_file=go-lib/docs.sh
break_from='    [[ $target =~ ^[A-Za-z][A-Za-z0-9+.-]+: ]] && continue'
break_to='    :'
