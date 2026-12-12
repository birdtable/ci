# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The packages a domain's job runs: its reached packages from changes' domain-pkgs; with none (a
# whole-tree run), every package the domains file places in the domain, by the longest matching line;
# the domain "all" runs the whole of each module (an empty CI_PKGS).
printed() { # $1 what the domain's run must print, $2 the domain
  [ "$(cat "$out_dir/log")" = "$1" ] || fail "$2: want '$1', got '$(cat "$out_dir/log")'"
}
check() {
  stub_cmd go '
case "$*" in
"list -m -f {{.Path}}") echo example.com/m ;;
"list ./...") printf "%s\n" example.com/m example.com/m/kernel/clock example.com/m/app example.com/m/app/web ;;
*) echo "unexpected go $*" >&2; exit 2 ;;
esac'
  put .github/ci/domains.txt '# <domain> <path>' 'kernel  kernel/...' 'app     app/...' 'misc    ...'
  run go-lib/pkgs.sh DOMAIN=kernel 'DOMAIN_PKGS={"kernel":"./kernel/clock"}'
  want_exit 0
  printed ./kernel/clock kernel
  run go-lib/pkgs.sh DOMAIN=app 'DOMAIN_PKGS={}'
  want_exit 0
  printed './app ./app/web' app
  run go-lib/pkgs.sh DOMAIN=misc 'DOMAIN_PKGS={}'
  printed . misc
  run go-lib/pkgs.sh DOMAIN=all 'DOMAIN_PKGS={}'
  printed '' all
}
break_file=go-lib/lib.sh
break_from='        if (score > best) {'
break_to='        if (score >= 0) {'
