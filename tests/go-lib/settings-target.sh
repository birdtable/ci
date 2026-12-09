# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# target-repository and target-ref are birdtable/ci's canary's alone: any other caller is refused, so
# no caller's verdict can be green on another repository's tree.
check() {
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run TARGET_REPOSITORY=birdtable/go-proc
  want_exit 1
  want_says "go-lib: refused: target-repository is only for birdtable/ci's own canary"
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/go-run TARGET_REF=main
  want_exit 1
  run go-lib/settings.sh SELF_REPOSITORY=birdtable/ci TARGET_REPOSITORY=birdtable/go-run TARGET_REF=main
  want_exit 0
  want_says 'go-lib: settings checked'
}
break_file=go-lib/settings.sh
break_from='[ "${SELF_REPOSITORY:-}" != birdtable/ci ]; then'
break_to='false; then'
