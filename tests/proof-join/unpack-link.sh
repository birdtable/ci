# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# A link with the wanted name is red.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  taken
  files=$(new_folder files)
  ln -s /etc/hosts "$files/race.json"
  pack link.zip race.json
  unpack_red link.zip 'race.json in the archive of race-1 is not a plain file'
}
break_file=go-lib/proof-join-unpack.sh
break_from='[[ $line == -* ]] ||'
break_to='true ||'
