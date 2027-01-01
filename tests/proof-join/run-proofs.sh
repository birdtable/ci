# shellcheck shell=bash disable=SC2016,SC2034,SC2119,SC2154
# proofs is one JSON list of 1 to 40 entries, each a job, or a job with its artifact and the file in it.
# shellcheck source=tests/proof-join/common.sh
. "$root/tests/proof-join/common.sh"
check() {
  new_world
  no() {
    find_run "PROOFS=$1"
    refused "proofs $2"
  }
  no '' 'is not one JSON list'
  no '[' 'is not JSON'
  no '{}' 'is not one JSON list'
  no "$proofs $proofs" 'is not one JSON list'
  no '[]' 'holds 0 entries, not 1 to 40'
  no "$(jq -n -c '[range(41) | {job: "j\(.)", artifact: "a\(.)", file: "f"}]')" 'holds 41 entries, not 1 to 40'
  no '["race"]' 'holds an entry that is neither'
  no '[{"job":"race","artifact":"race"}]' 'holds an entry that is neither'
  no '[{"job":"race","artifact":"race","file":"f","run":"x"}]' 'holds an entry that is neither'
  no '[{"job":"","artifact":"race","file":"f"}]' 'names a job that is not 1 to 200 printable ASCII characters'
  no '[{"job":"a\nb","artifact":"race","file":"f"}]' 'names a job that is not 1 to 200 printable ASCII characters'
  for a in a/b .. -a 'a b' 'a&name=b' ''; do
    no "$(jq -n -c --arg a "$a" '[{job: "race", artifact: $a, file: "f"}]')" 'names an artifact or a file with a character outside'
    no "$(jq -n -c --arg a "$a" '[{job: "race", artifact: "a", file: $a}]')" 'names an artifact or a file with a character outside'
  done
  no '[{"job":"race"}]' 'names no artifact'
  no '[{"job":"race","artifact":"a","file":"f"},{"job":"race","artifact":"A","file":"g"}]' 'names one artifact twice'
  no '[{"job":"race","artifact":"proof-run.json","file":"f"}]' "names an artifact proof-run.json, which is this workflow's own file"
}
break_file=go-lib/proof-join-run.sh
break_from='all(.[] | select(has("artifact")); (.artifact | plain) and (.file | plain)) | not'
break_to='false'
