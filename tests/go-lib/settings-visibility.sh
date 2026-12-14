# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# canary-visibility, the canary's seam for a private caller, is birdtable/ci's alone: any other caller is
# refused, so no run claims a visibility its repository lacks; and it is public, private or internal.
check() {
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run CANARY_VISIBILITY=private
  want_exit 1
  want_says "go-lib: refused: canary-visibility is only for birdtable/ci's own canary"
  run go-lib/settings.sh SELF_REPOSITORY=other-org/app CANARY_VISIBILITY=public
  want_exit 1
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/ci CANARY_VISIBILITY=secret
  want_exit 1
  want_says 'go-lib: refused: canary-visibility is not one of public private internal'
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/ci CANARY_VISIBILITY=private
  want_exit 0
  want_says 'go-lib: settings checked'
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run
  want_exit 0
}
break_file=go-lib/settings.sh
break_from='if [ "${SELF_REPOSITORY:-}" != birdtable/ci ] && [ -n "${CANARY_VISIBILITY:-}" ]; then'
break_to='if false; then'
