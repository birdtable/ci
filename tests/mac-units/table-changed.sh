# shellcheck shell=bash disable=SC2034,SC2154
# A change to the table, its script or either workflow runs every macOS job; and the table is the base's,
# so a head that puts every file on the none list leaves nothing out by it.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  local f
  for f in tools/mac-units/run.sh .github/workflows/canary.yml .github/workflows/standard-test.yml; do
    base_with "$f"
    put "$f" "changed, $f"
    judge canary.yml
    want_all 'the workflows, the table or its script changed'
  done
  base_with go-lib/lib.sh
  put go-lib/lib.sh changed
  put tools/mac-units/units.txt 'canary.yml go-run x' 'none go-lib/** tools/**'
  judge canary.yml
  want_all 'the workflows, the table or its script changed'
}
# The table and its script are files as any other.
break_file=tools/mac-units/run.sh
break_from=' | tools/mac-units/*)'
break_to=')'
