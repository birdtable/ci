# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# release-start.sh: a program that exits with an error of its own counts as started, since it need not
# know --version. It gets --version alone, no input, an empty folder, and none of the job's environment;
# a line of its output that starts with :: is not read as a workflow command.
# shellcheck source=tests/release/common.sh
. "$suite_dir/common.sh"
check() {
  local code
  for code in 1 2 125 128 255; do
    program engine "exit $code"
    start_check
    want_exit 0
    want_says ".tools/engine/engine starts (--version: exit $code)"
  done

  program engine 'echo "args: $*"' 'echo "files: $(ls -A | wc -l | tr -d " ")"' 'echo "input: $(cat | wc -c | tr -d " ")"' \
    'echo "names: $(env | cut -d= -f1 | grep -vxE "PWD|SHLVL|_|OLDPWD" | sort | tr "\n" " ")"' 'echo "::error::planted"'
  start_check GITHUB_TOKEN=not-for-the-engine
  want_exit 0
  want_says '  | args: --version'
  want_says '  | files: 0'
  want_says '  | input: 0'
  want_says '  | names: HOME PATH TMPDIR '
  want_not_says 'not-for-the-engine'
  ! grep -q '^[[:space:]]*::error::planted' "$out_dir/log" || fail 'a line of the program is a workflow command'

  # A build that leaves its program with no mode to run it by.
  program engine 'echo ran'
  chmod -x "$work/.tools/engine/engine"
  start_check
  want_exit 0
  want_says '  | ran'
}
break_file=go-lib/release-start.sh
break_from='  exit\ 126 | exit\ 127)'
break_to='  exit\ [1-9]* | exit\ 127)'
