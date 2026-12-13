# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# find-task names 100 tests at most: 100 is one plan, 101 is refused. A name printed twice counts
# once, so 100 names each printed twice are still one plan.
check() {
  stub_cmd task '
n=0
case $2 in
hundred) n=100 ;;
twice) n=100 ;;
many) n=101 ;;
esac
i=1
while [ "$i" -le "$n" ]; do
  echo "TestN$i"
  [ "$2" = twice ] && echo "TestN$i"
  i=$((i + 1))
done'
  run go-lib/flake-hunt.sh FIND_TASK=hundred
  want_exit 0
  want_jq run '.hunt == true' 'a hunt'

  run go-lib/flake-hunt.sh FIND_TASK=twice
  want_exit 0
  want_jq run '.hunt == true' 'a hunt'

  run go-lib/flake-hunt.sh FIND_TASK=many
  want_exit 1
  want_says 'go-flake-hunt: refused: find-task many printed over 100 tests; a hunt takes 100 at most'
}
# The cap is never read, and a task that prints 101 names, or 10,000, makes one -run pattern of them all.
break_file=go-lib/flake-hunt.sh
break_from='    [ "$(wc -l <<<"$names")" -le 100 ] || refuse'
break_to='    true || refuse'
