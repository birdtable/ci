# shellcheck shell=bash disable=SC2034,SC2154
# A base with no table, or with a line that cannot be read, runs every macOS job.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  local line
  put docs/a.md old
  base=$(commit_work base)
  put docs/a.md changed
  judge canary.yml
  want_all 'the base has no table'
  for line in 'none docs/*.md' 'none **' 'none docs/**/a.md' 'none /docs/**'; do
    put tools/mac-units/units.txt 'canary.yml go-run go-lib/**' 'none docs/**' "$line"
    base=$(commit_work base)
    put docs/a.md "changed under $line"
    judge canary.yml
    want_all 'the table has a glob that is not a path or a folder with /** after it'
  done
  for line in 'other.yml go-run docs/**' 'canary.yml Go:Run docs/**'; do
    put tools/mac-units/units.txt 'canary.yml go-run go-lib/**' 'none docs/**' "$line"
    base=$(commit_work base)
    put docs/a.md "changed under $line"
    judge canary.yml
    want_all 'the table has a line that cannot be read'
  done
}
# Any glob is taken.
break_file=tools/mac-units/run.sh
break_from="'' | /* | *['*?[']*) doubt"
break_to="'') doubt"
