# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# .gragas/plugins: each plugin named is added from the pinned gragas module and approved at the digest
# the repository gives, before the check, with the pinned golangci-lint named in gragas's settings.
check() {
  local src=$work/module d
  d=sha256:$(printf '4f%.0s' {1..32})
  put tools/gragas.mod 'module tools'
  put tools/golangci-lint.mod 'module tools'
  put module/plugins/golangci-lint/1.0.2/plugin.yaml 'name: golangci-lint'
  put .gragas/plugins '# the lint preset needs it' "golangci-lint@1.0.2 $d"
  stub_cmd go "
case \"\$*\" in
'mod download'*) ;;
'list -modfile=tools/gragas.mod'*) echo '$src' ;;
'list -modfile=tools/golangci-lint.mod'*) echo v2.15.0 ;;
'tool -modfile=tools/golangci-lint.mod -n golangci-lint') echo /built/golangci-lint ;;
*) exit 2 ;;
esac"
  stub_cmd gragas 'echo "gragas $*"; [ "$1" != check ] || sed "s/^/settings: /" "$HOME/.config/gragas/settings.yaml"'
  run go-lib/gragas.sh GRAGAS=blocking "HOME=$work/home"
  want_exit 0
  want_says "gragas plugin add $src/plugins/golangci-lint/1.0.2 --apply"
  want_says "gragas plugin approve golangci-lint@1.0.2 --digest $d --apply"
  want_says 'settings:     golangci-lint@2.15.0: /built/golangci-lint'
  [ "$(grep '^gragas ' "$out_dir/log" | cut -d' ' -f2 | tr '\n' ' ')" = 'fetch plugin plugin check ' ] ||
    fail "order: want fetch, plugin add, plugin approve, check"
  put .gragas/plugins "golangci-lint@9.9.9 $d"
  run go-lib/gragas.sh GRAGAS=blocking "HOME=$work/home"
  want_exit 1
  want_says 'static: gragas: the pinned gragas ships no plugin golangci-lint@9.9.9'
  want_not_says 'gragas check'
  put .gragas/plugins 'golangci-lint@1.0.2'
  run go-lib/gragas.sh GRAGAS=blocking "HOME=$work/home"
  want_exit 1
  want_says "static: gragas: .gragas/plugins: want 'golangci-lint@<version> sha256:<digest>'"
}
break_file=go-lib/gragas.sh
break_from='  $gragas plugin approve "$plugin" --digest "$digest" --apply ||'
break_to='  true ||'
