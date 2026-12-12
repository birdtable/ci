# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# split's plan (SPLIT_PLAN) gives a runner's test jobs: packed jobs as split.sh gave them, a group of
# domains as one job in its domains' parts, and a domain with no packages of split's as today. A runner the
# plan does not name keeps one job a domain, and with no plan every matrix is as it was.
check() {
  local in=(TEST=true 'DOMAINS=["engine","cli","rest"]' 'OS=["ubuntu-latest","macos-latest","windows-latest"]'
    'PARTS={"engine":2}' 'LEG_SCRIPT={"macos-latest":"x.sh"}')
  run go-lib/plan.sh "${in[@]}"
  want_exit 0
  cp "$out_dir/o.unit" "$work/unit.before"
  cp "$out_dir/o.legs" "$work/legs.before"
  run go-lib/plan.sh "${in[@]}" 'SPLIT_PLAN={}'
  want_exit 0
  if ! cmp -s "$out_dir/o.unit" "$work/unit.before" || ! cmp -s "$out_dir/o.legs" "$work/legs.before"; then
    fail "an empty split plan: want the matrices with no plan, got unit $(got unit) legs $(got legs)"
  fi

  run go-lib/plan.sh "${in[@]}" 'SPLIT_PLAN={"macos-latest":{"by":"time","jobs":[
    {"domain":"time","part":1,"parts":2,"pkgs":"./eng ./cli","shares":[],"packed":true,"weight":5},
    {"domain":"time","part":2,"parts":2,"pkgs":"./gate","shares":[{"pkg":"./gate","k":1,"of":1}],"packed":true,"weight":5}]},
    "ubuntu-latest":{"by":"domains","jobs":[{"domain":"big","pkgs":"./eng ./cli","part":1,"parts":2},{"domain":"rest"}]}}'
  want_exit 0
  want_jq legs '[.[] | select(.runner == "macos-latest") | [.domain, .part, .parts, .pkgs, .packed]]
    == [["time",1,2,"./eng ./cli",true],["time",2,2,"./gate",true]]' 'macOS: the two packed jobs'
  want_jq legs '[.[] | select(.runner == "macos-latest" and .script)] | length == 1 and .[0].part == 1' 'the leg script on the first packed job'
  want_jq legs '[.[] | select(.runner == "windows-latest") | [.domain, .part]] == [["engine",1],["engine",2],["cli",null],["rest",null]]' 'Windows: one job a domain'
  want_jq unit 'map([.domain, .part, .parts, .pkgs]) == [["big",1,2,"./eng ./cli"],["big",2,2,"./eng ./cli"],["rest",null,null,null]]' 'Linux: big in its two parts, rest as today'
  want_jq run '.parts == true' 'the parts job'
}
break_file=go-lib/plan.sh
break_from='  jobs=$(jq -c --arg r "$r" '"'"'.[$r].jobs // [] | .[]'"'"' <<<"$split_plan")'
break_to='  jobs='
