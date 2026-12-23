# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# Both workflows run the base's script, never the head's, and with no base commit or no script there the
# step answers with no job left out. The step is run as the workflow has it.
# shellcheck source=tests/mac-units/common.sh
. "$suite_dir/common.sh"
step() { # $1 workflow, $2 base
  run_step "$1" GITHUB_EVENT_NAME=pull_request WORKFLOW="$1" BASE="$2" BASE_REF=main HEAD="$head"
}
check() {
  local f bare
  put docs/a.md old
  bare=$(commit_work bare)
  put tools/mac-units/run.sh 'echo "units=the base" >>"$GITHUB_OUTPUT"'
  base=$(commit_work base)
  put tools/mac-units/run.sh 'echo "units=the head" >>"$GITHUB_OUTPUT"'
  head=$(commit_work head)
  for f in canary.yml standard-test.yml; do
    step "$f" "$base"
    [ "$(cat "$out_dir/output")" = 'units=the base' ] || fail "$f: want the base's script run, got $(tr '\n' '|' <"$out_dir/output")"
    for b in "$bare" '' 0000000000000000000000000000000000000000; do
      step "$f" "$b"
      if ! grep -qxF 'units={}' "$out_dir/output" || ! grep -qxF 'skip=[]' "$out_dir/output"; then
        fail "$f: base '$b': want no job left out, got $(tr '\n' '|' <"$out_dir/output")"
      fi
    done
  done
}
# canary's step asks git for the script with no look at the base: with none, git reads the index, which
# is the head's.
break_file=.github/workflows/canary.yml
break_from='if [[ $BASE =~ ^[0-9a-f]{40}$ ]] && git show'
break_to='if git show'
