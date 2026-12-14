# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# modules-from names the module folders by a go.work, a file or a glob, resolved once in settings
# to the one `modules` output every job reads. A glob picks up a plugin folder added later with no
# workflow edit; both settings, an empty match, and a path outside the repository are refused.
check() {
  put plugins/a/go.mod 'module example.com/a'
  put plugins/b/go.mod 'module example.com/b'
  run go-lib/settings.sh 'MODULES_FROM=plugins/*/go.mod'
  want_exit 0
  want_out modules '["plugins/a","plugins/b"]'
  put plugins/c/go.mod 'module example.com/c'
  run go-lib/settings.sh 'MODULES_FROM=plugins/*/go.mod'
  want_out modules '["plugins/a","plugins/b","plugins/c"]'
  put go.mod 'module example.com/root'
  run go-lib/settings.sh 'MODULES_FROM=*go.mod'
  want_out modules '["."]'
  put go.work 'go 1.23' '' 'use (' '	./plugins/b // second' '	./plugins/a' ')' 'use ./plugins/c'
  run go-lib/settings.sh MODULES_FROM=go.work
  want_out modules '["plugins/a","plugins/b","plugins/c"]'
  put modules.txt '# the modules' 'plugins/a' '' 'plugins/b/'
  run go-lib/settings.sh MODULES_FROM=modules.txt
  want_out modules '["plugins/a","plugins/b"]'
  run go-lib/settings.sh
  want_out modules '["."]'
  run go-lib/settings.sh 'MODULES=["plugins/a"]'
  want_out modules '["plugins/a"]'

  run go-lib/settings.sh MODULES_FROM=go.work 'MODULES=["."]'
  want_exit 1
  want_says 'go-lib: refused: modules and modules-from are both set'
  run go-lib/settings.sh 'MODULES_FROM=nothing/*/go.mod'
  want_exit 1
  want_says 'go-lib: refused: modules-from'"'"'s glob nothing/*/go.mod matches no go.mod'
  run go-lib/settings.sh 'MODULES_FROM=../*/go.mod'
  want_exit 1
  want_says 'a path outside the repository'
  run go-lib/settings.sh MODULES_FROM=/etc/passwd
  want_exit 1
  want_says 'a path outside the repository'
  run go-lib/settings.sh MODULES_FROM=missing.work
  want_exit 1
  want_says 'which is not a file of this commit'
  put gone.txt 'plugins/zzz'
  run go-lib/settings.sh MODULES_FROM=gone.txt
  want_exit 1
  want_says 'the folder plugins/zzz, which is not there'
  put bad/go.work 'go 1.23' 'use (' './plugins/a'
  run go-lib/settings.sh MODULES_FROM=bad/go.work
  want_exit 1
  want_says 'bad/go.work does not parse'
}
break_file=go-lib/settings.sh
break_from='  [ -z "${MODULES:-}" ] || refuse "modules and modules-from are both set: set one"'
break_to='  :'
