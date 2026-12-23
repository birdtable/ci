# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A file in no line of the table runs every macOS job, beside a listed one too, and a folder's glob does
# not take a folder whose name only begins as its own does. The log holds the name on one line.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
check() {
  local f
  for f in new-folder/x docs-of-another-kind/x 'a name
::error::with a line of its own'; do
    base_with docs/a.md
    put docs/a.md "changed for $f"
    put "$f" new
    judge canary.yml
    want_all 'a changed file is in no line of the table'
    ! grep -q '^::error' "$out_dir/log" || fail 'the log: a file name made a line of its own'
    rm -f "$work/$f"
  done
}
# An unknown file is passed over.
break_file=tools/mac-units/run.sh
break_from='    $known || doubt'
break_to='    true || doubt'
