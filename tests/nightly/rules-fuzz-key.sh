# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The rule of go-lib/fuzz-recipient.txt: one line of the one kind is green; any other text, and no file, is red.
# shellcheck source=tests/nightly/rules-fuzz-common.sh
. "$suite_dir/rules-fuzz-common.sh"
check() {
  local form='go-lib/fuzz-recipient.txt: it is not one line that is a public key of the kind age1tagpq1, 2015 characters' t
  fresh
  rules
  want_exit 0
  for t in '' $'\n' $'no public key yet\n' "$key" "$key"$'\n'"$key"$'\n' "${key}q"$'\n' "${key%q}"$'\n' "${key%q}b"$'\n' \
    "${key%q}"$'\r\n' "age1pq1${key#age1tagpq1}qqq"$'\n'; do
    printf '%s' "$t" >"$work/copy/go-lib/fuzz-recipient.txt"
    red_with "$form"
  done
  rm "$work/copy/go-lib/fuzz-recipient.txt"
  red_with "$form"
}
break_file=go-lib/rules.sh
break_from='  [ "${#key}" = 2015 ] || form='
break_to=''
