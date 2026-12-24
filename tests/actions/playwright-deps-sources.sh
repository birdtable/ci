# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A runner whose apt sources do not use the mirror list (arm64), or that has no list: none is written.
# shellcheck source=tests/actions/playwright-deps-common.sh
. "$suite_dir/playwright-deps-common.sh"
break_file=actions/playwright-system-packages/install.sh
break_from='grep -rqs "mirror+file:$list"'
break_to='true "mirror+file:$list"'
check() {
  deps_stubs
  printf 'Types: deb\nURIs: http://ports.ubuntu.com/ubuntu-ports\n' >"$out_dir/etc/sources.list.d/ubuntu.sources"
  deps_run "NPX_PLAN=hang serve"
  want_exit 0
  want_says 'no other mirror for this runner'
  ! grep -q '^sudo tee' "$out_dir/calls" || fail "a file was written as root"
  deps_stubs
  rm "$out_dir/etc/apt-mirrors.txt"
  deps_run "NPX_PLAN=hang serve"
  want_exit 0
  [ ! -e "$out_dir/etc/apt-mirrors.txt" ] || fail "a mirror list was made"
}
