#!/usr/bin/env bash
# split: a system's test legs on the basis the split setting names for it, planned once, in the changes
# job, before plan.sh. Its page: docs/go-lib.md, "split: a system's legs on a basis".
#
# A system is a runner's OS family: linux (ubuntu-*), macos (is_macos: macos-*, xcode-*) or windows
# (windows-*); a key * holds every system split does not name. A system with no key keeps its legs as
# they are, and so does one whose basis is domains with no jobs. The legs it plans are the unit jobs on
# Linux, and os-leg and os-report on every other runner of os.
#   domains   one job per domain, as with no split; jobs puts the named domains together in one job
#             each, its parts the most any of them has (domains.txt's parts=N).
#   folders   one job per group, holding each reached package whose folder the group's paths hold
#             longest (the domains file's rule); a reached package no group holds goes to a job rest.
#   time, size, packages
#             the reached packages in parts jobs of near-equal weight: a package's test time in the
#             times file (time; one with no time there weighs its size, scaled to seconds by the
#             packages that have both), the bytes of its _test.go files (size), or 1 (packages). A
#             package heavier than one part's share is shared between parts by a hash of each test's
#             name (part.sh), unless the task setting runs the tests, which hands a task whole packages.
#             By time, the package's slow tests are dealt to its shares first, by their seconds in the
#             test times file; the hash takes the rest.
# Only reached packages run: each domain's reached packages (domain-pkgs), or on a whole-tree run
# every package the domains file gives that domain, listed with that system's GOOS.
#
# In (environment): SPLIT (settings.sh checked it), OS (the changes output os), UNIT, TEST, DOMAINS,
# DOMAIN_PKGS, PARTS (the changes output domain-parts), DOMAINS_FILE, MODULES, TASK, RUN, REASON (the changes
# output reason), TIMES, the
# times file restored from the cache (go-nightly's parts job writes it; missing is no times): a JSON object
# of runner -> ./folder -> seconds; and TEST_TIMES, the test times file, restored likewise (missing: every share is
# by the hash alone): a JSON object of runner -> ./folder -> {tests: {name: seconds}, rest: seconds}.
# Out ($GITHUB_OUTPUT): split, a JSON object of runner -> {by, jobs}, each job {domain (its name), pkgs
# (./folders, space-separated; none: pkgs.sh's own), parts, shares ([{pkg, k, of, deal}]: pkg's tests that deal,
# a list of names for each share, the same in each of them, gives share k, and of the tests it does not name those
# whose hash gives k of of; no deal: the hash alone), packed (its packages are this plan's, and the parts job checks
# them)}; and reached, a JSON object of runner -> its reached packages, for each runner with packed jobs; and reason, REASON with
# split's own line after it for each times file it ignored.
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=go-lib/lib.sh
. "$here/lib.sh"

# go-lib's Linux runner: its runner input (RUNNER), ubuntu-latest when unset, as go-nightly leaves it.
linux=${RUNNER:-ubuntu-latest}
# reason is the changes reason (REASON) with split's own lines after it: a line for each times file it
# ignored. The changes job passes it up as its reason output.
notes=''
reason_out() {
  local r=${REASON:-} delim
  r=${r%"$nl"}
  [ -z "$notes" ] || r="$r${r:+$nl}${notes%"$nl"}"
  delim="EOF_$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
  printf 'reason<<%s\n%s\n%s\n' "$delim" "$r" "$delim" >>"${GITHUB_OUTPUT:-/dev/stdout}"
}
none() {
  out split '{}'
  out reached '{}'
  reason_out
  exit 0
}
spec_all=${SPLIT:-}
[ -n "$spec_all" ] && [ "$spec_all" != '{}' ] || none
[ -z "${RUN:-}" ] || none
[ "${TEST:-false}" = true ] || none
domains=$(json_lines "${DOMAINS:-[]}")
[ -n "$domains" ] || none
domain_pkgs=${DOMAIN_PKGS:-}
[ -n "$domain_pkgs" ] || domain_pkgs='{}'
parts=${PARTS:-}
[ -n "$parts" ] || parts='{}'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# A times file is data from the cache, never code: take copies it to $5 only when it is at most times_cap bytes and
# one JSON value of the shape $2. Any other is ignored whole, with a line saying why and what follows, $4; $5 stays {}.
times_cap=1048576
take() { # $1 the file, $2 its shape, a jq filter, $3 its name and what it must be, "<name>|<shape>", $4, $5
  local why line
  echo '{}' >"$5"
  [ -n "$1" ] && [ -f "$1" ] || return 0
  if [ "$(wc -c <"$1" | tr -d ' ')" -gt "$times_cap" ]; then
    why="is over $times_cap bytes"
  elif jq -e -s "length == 1 and (.[0] | $2)" >/dev/null 2>&1 <"$1"; then
    jq -c . <"$1" >"$5"
    return
  else
    why="is not ${3#*|}"
  fi
  line="split: the ${3%%|*} file $why, so it is ignored and $4"
  echo "go-lib: $line"
  summary "$line"
  notes="$notes$line$nl"
}
# runner -> ./folder -> a non-negative finite number of seconds.
times_shape='type == "object" and all(.[]; type == "object" and all(to_entries[];
  (.key | startswith(".") and (test("\\s") | not)) and (.value | type == "number" and . >= 0 and (isinfinite | not))))'
take "${TIMES:-}" "$times_shape" 'times|a JSON object of runner to ./folder to seconds' \
  'time weighs by size' "$work/times.json"
times=$(<"$work/times.json")
# runner -> ./folder -> {tests: {name: seconds}, rest: seconds}. A name is only a hint (dealt, below), so a bad one
# does not spoil the file.
tests_shape='def secs: type == "number" and . >= 0 and (isinfinite | not);
  type == "object" and all(.[]; type == "object" and all(to_entries[];
    (.key | startswith(".") and (test("\\s") | not))
    and (.value | type == "object" and keys == ["rest", "tests"] and (.rest | secs)
      and (.tests | type == "object" and all(.[]; secs)))))'
take "${TEST_TIMES:-}" "$tests_shape" 'test times|a JSON object of runner to ./folder to its tests and rest in seconds' \
  'the hash alone deals the tests of a shared package' "$work/test-times.json"

family() {
  if [ "$1" = "$linux" ]; then
    echo linux
  elif is_macos "$1"; then
    echo macos
  else
    case $1 in
    ubuntu-*) echo linux ;;
    windows-*) echo windows ;;
    *) echo '' ;;
    esac
  fi
}

# pkg_map prints "<domain>\t<./folder>" for every package of each module, as GOOS $1 lists them, once a
# GOOS. A missing domains file gives every package the domain all.
pkg_map() {
  local f=$work/map.${1:-host}
  if [ ! -f "$f" ]; then
    if [ -n "$1" ]; then GOOS=$1 MAP=true bash "$here/pkgs.sh" >"$f"; else MAP=true bash "$here/pkgs.sh" >"$f"; fi
  fi
  cat "$f"
}

# reached prints the reached packages of every domain of the run, one ./folder a line, sorted, for
# GOOS $1: a domain's own reached packages, else every package the domains file gives it.
reached() {
  local d p df=${DOMAINS_FILE:-.github/ci/domains.txt}
  for d in $domains; do
    p=$(jq -r --arg d "$d" '.[$d] // ""' <<<"$domain_pkgs" | tr -d '\r')
    if [ -n "$p" ]; then
      tr ' ' '\n' <<<"$p"
    elif [ "$d" = all ] || [ ! -f "$df" ]; then
      pkg_map "$1" | cut -f2
    else
      pkg_map "$1" | awk -F '\t' -v d="$d" '$1 == d { print $2 }'
    fi
  done | awk 'NF { sub(/\/$/, ""); if ($0 !~ /^\.(\/|$)/) $0 = "./" $0; print }' | sort -u
}

# test_bytes prints "<./folder>\t<bytes of its _test.go files>" for each folder on stdin.
test_bytes() {
  local d b f
  while IFS= read -r d; do
    [ -n "$d" ] || continue
    b=0
    for f in "$d"/*_test.go; do
      [ -f "$f" ] || continue
      b=$((b + $(wc -c <"$f")))
    done
    printf '%s\t%s\n' "$d" "$b"
  done
}

# pack lays weighted packages, {pkg, w}, in $1 parts: heaviest first, each to the lightest part (the
# lowest of equals), a share of a package to a part that holds no other share of it where one is
# lightest. A package heavier than total/parts is shared in ceil(w / (total/parts)) shares, at most
# parts, when $2 is true. Prints the non-empty parts, numbered again from 1.
# instead prints, for a system split by time that main's times say nothing of, what it was split by in their place:
# $1 the runner, $2 whether a package's tests are shared.
instead() {
  local what='' line
  jq -e --arg r "$1" '.[$r] // {} | length > 0' >/dev/null <"$work/times.json" || what='its packages weigh their size'
  if [ "$2" = true ] && ! jq -e --arg r "$1" '.[$r] // {} | length > 0' >/dev/null <"$work/test-times.json"; then
    what="${what:+$what, and }the hash deals the tests of a package it cuts"
  fi
  [ -n "$what" ] || return 0
  line="split: $1: split by time, and no entry of main's test times was found for it: $what"
  echo "go-lib: $line"
  summary "$line"
}
# The deal: with a package's test times ($tests), its slowest test goes first, each to the share with the least
# seconds so far, from an even part of the rest each; a share weighs its part of those seconds. A name that is
# not a plain one (Test, Fuzz or Example, then letters, digits and _) is not dealt: its test goes by the hash.
# A deal rides in each share of its package, so its bytes are capped: a runner's shares have an even part each of
# plan_cap. The lightest tests past the cap go by the hash.
# shellcheck disable=SC2016 # jq's own variables
pack='
def dealt($of; $cap): (.tests | to_entries | sort_by([-.value, .key])) as $all
  | (.rest + ($all | map(.value) | add // 0)) as $total
  | (reduce ($all[] | select(.key | test("\\A(Test|Fuzz|Example)[A-Za-z0-9_]*\\z"))) as $t ({used: (2 + 3 * $of), take: []};
      if .full then . elif .used + ($t.key | utf8bytelength) + 3 > $cap then .full = true
      else .used += ($t.key | utf8bytelength) + 3 | .take += [$t] end) | .take) as $take
  | if $total == 0 or $take == [] then null
    else (($total - ($take | map(.value) | add)) / $of) as $even
      | reduce $take[] as $t ([range($of) | {load: $even, names: []}];
          . as $s | ([range($of)] | min_by($s[.].load)) as $i | .[$i].load += $t.value | .[$i].names += [$t.key])
      | {part: map(.load / $total), names: map(.names)}
    end;
($items | map(.w) | add // 0) as $total
| (if $total > 0 then $total / $n else 1 end) as $t
| [$items[] | if $share and $n > 1 and $total > 0 and .w > $t
    then .of = ([((.w / $t) | ceil), $n] | min) else . end] as $sized
| [$sized[] | select(.of)] as $cut
| (if $cut == [] then 0 else $plan_cap / ($cut | map(.of) | add) | floor end) as $cap
| [$sized[] | if .of
    then . as $p | ($tests[0][$p.pkg] // null | if . then dealt($p.of; $cap) else null end) as $d
      | range(1; $p.of + 1) | {pkg: $p.pkg, w: (if $d then $p.w * $d.part[. - 1] else $p.w / $p.of end), k: ., of: $p.of}
        + (if $d then {deal: $d.names} else {} end)
    else . end]
| sort_by([-.w, .pkg, (.k // 0)])
| reduce .[] as $it ([range($n) | {load: 0, items: []}];
    . as $bins
    | ([range($n) | select(($it.k == null) or ([$bins[.].items[] | select(.pkg == $it.pkg)] == []))]) as $free
    | (if $free == [] then [range($n)] else $free end) as $cand
    | ($cand | min_by($bins[.].load)) as $i
    | .[$i].load += $it.w | .[$i].items += [$it])
| map(select(.items != []))
| length as $m
| [to_entries[] | .key as $j | .value
    | {domain: $by, part: ($j + 1), parts: $m, weight: (.load * 100 | round / 100),
       pkgs: ([.items[].pkg] | unique | join(" ")),
       shares: [.items[] | select(.k != null) | {pkg, k, of} + (if .deal then {deal} else {} end)], packed: true}]'

# deal_line says what the deals of the jobs $jobs hold: the tests dealt, the bytes they take, and the tests the
# file times that went by the hash.
# shellcheck disable=SC2016 # jq's own variables
deal_line='
[$jobs[].shares[] | select(.k == 1)] as $cut
| if $cut == [] then empty else
    ([$cut[].deal // [] | .[][]] | length) as $dealt
  | ([$cut[] | $tests[0][.pkg].tests // {} | length] | add) as $timed
  | [$jobs[] | [.shares[].deal // empty | tojson | utf8bytelength] | add // 0] as $bytes
  | "\($dealt) tests of \($cut | length) shared packages dealt by their time on main, \($timed - $dealt) more by the hash; the lists take \($bytes | max) bytes in a job at most, \($bytes | add) in all"
  end'

# spec_of prints what split says of runner $1's system, nothing when it says nothing.
spec_of() {
  jq -c --arg f "$(family "$1")" 'if $f != "" and has($f) then .[$f] else .["*"] // empty end' <<<"$spec_all"
}

plan='{}' reach='{}'
runners=''
[ "${UNIT:-true}" = true ] && runners=$linux
for r in $(json_lines "${OS:-[]}"); do
  # ubuntu-latest in os is the Linux runner, the runner input when it names another: no second Linux leg.
  [ "$r" = "$linux" ] || [ "$r" = ubuntu-latest ] || runners="$runners$nl$r"
done
# The bytes the deals of a plan may take, shared evenly by the runners split by time. The gate step gets every output
# of the changes job in one environment variable (NEEDS), 131072 bytes at most on Linux, and that job is held to 98304
# of them. go-nightly hands on each deal twice (legs and legs-by-os), go-lib once, and an escaped quote is two bytes,
# so a name of 4 letters, 7 bytes here, is 9 there: at most 24576 * 2 * 9 / 7 = 63195 bytes, and the rest is the
# plan's own. A package has two shares or more, so a job gets half of this at most: 12288 bytes, where a Windows
# environment variable holds 32767 characters.
plan_cap=24576 timed_runners=0
while IFS= read -r r; do
  [ -n "$r" ] || continue
  [ "$(spec_of "$r" | jq -r '.by' | tr -d '\r')" != time ] || timed_runners=$((timed_runners + 1))
done <<<"$runners"
[ "$timed_runners" -le 1 ] || plan_cap=$((plan_cap / timed_runners))
while IFS= read -r r; do
  [ -n "$r" ] || continue
  fam=$(family "$r")
  spec=$(spec_of "$r")
  [ -n "$spec" ] || continue
  by=$(jq -r '.by' <<<"$spec" | tr -d '\r')
  goos=''
  case $fam in linux) goos=linux ;; macos) goos=darwin ;; windows) goos=windows ;; esac
  case $by in
  domains)
    jq -e 'has("jobs")' >/dev/null <<<"$spec" || continue
    jobs=''
    grouped=''
    while IFS=$'\t' read -r job members; do
      [ -n "$job" ] || continue
      in_run='' pkgs=''
      for d in $members; do
        grep -qxF -- "$d" <<<"$domains" || continue
        in_run="$in_run $d"
        grouped="$grouped$d$nl"
      done
      [ -n "$in_run" ] || continue
      # shellcheck disable=SC2086 # in_run is a list of domain names
      # shellcheck disable=SC2030 # reached reads domains, set for this run alone
      pkgs=$(domains=$(printf '%s\n' $in_run) && reached "$goos" | tr '\n' ' ')
      pkgs=${pkgs% }
      [ -n "$pkgs" ] || continue
      # shellcheck disable=SC2086 # the domains, one a word
      n=$(jq -n -r --argjson p "$parts" '[$ARGS.positional[] | $p[.] // 1] | max' --args $in_run | tr -d '\r')
      jobs="$jobs$(jq -n -c --arg job "$job" --arg pkgs "$pkgs" --argjson n "$n" \
        '{domain: $job, pkgs: $pkgs} + (if $n > 1 then {part: 1, parts: $n} else {} end)')$nl"
      echo "go-lib: split: $r: job $job:$in_run, $(wc -w <<<"$pkgs" | tr -d ' ') packages$([ "$n" -gt 1 ] && echo ", parts $n")"
    done < <(jq -r '.jobs | to_entries[] | "\(.key)\t\(.value | join(" "))"' <<<"$spec" | tr -d '\r')
    # shellcheck disable=SC2031 # the run's own domains, not the subshell's
    for d in $domains; do
      grep -qxF -- "$d" <<<"$grouped" || jobs="$jobs$(jq -n -c --arg d "$d" '{domain: $d}')$nl"
    done
    plan=$(jq -c --arg r "$r" --argjson jobs "$(jq -s -c . <<<"$jobs")" '.[$r] = {by: "domains", jobs: $jobs}' <<<"$plan")
    ;;
  folders)
    all=$(reached "$goos")
    [ -n "$all" ] || continue
    jq -r '.groups | to_entries[] | .key as $g | .value[] | "\($g) \(.)"' <<<"$spec" | tr -d '\r' >"$work/groups"
    # shellcheck disable=SC2001 # a leading ./ on each line
    jobs=$(sed 's#^\./##' <<<"$all" | longest_match "$work/groups" |
      jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {job: (if .[0] == "" then "rest" else .[0] end),
          pkg: (if .[1] == "." then "." else "./" + .[1] end)})
        | group_by(.job) | map({domain: .[0].job, part: 1, parts: 1, pkgs: (map(.pkg) | join(" ")), shares: [], packed: true})')
    plan=$(jq -c --arg r "$r" --argjson jobs "$jobs" '.[$r] = {by: "folders", jobs: $jobs}' <<<"$plan")
    # shellcheck disable=SC2086 # the packages, one a word
    reach=$(jq -c --arg r "$r" '.[$r] = ($ARGS.positional)' --args $all <<<"$reach")
    ;;
  time | size | packages)
    all=$(reached "$goos")
    [ -n "$all" ] || continue
    n=$(jq -r '.parts' <<<"$spec" | tr -d '\r')
    share=true
    [ -z "${TASK:-}" ] || share=false
    [ "$by" != time ] || instead "$r" "$share"
    if [ "$by" = packages ]; then
      items=$(jq -R -s -c 'split("\n") | map(select(length > 0) | {pkg: ., w: 1})' <<<"$all")
    else
      items=$(test_bytes <<<"$all" | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {pkg: .[0], w: (.[1] | tonumber)})')
      if [ "$by" = time ]; then
        items=$(jq -c --argjson t "$(jq -c --arg r "$r" '.[$r] // {}' <<<"$times")" '
          [.[] | select($t[.pkg] | type == "number")] as $both
          | (if ($both | map(.w) | add // 0) > 0 then ($both | map($t[.pkg]) | add) / ($both | map(.w) | add) else 1 end) as $k
          | map(if ($t[.pkg] | type == "number") then .w = $t[.pkg] else .w = (.w * $k) end)' <<<"$items")
        timed=$(jq -r --argjson t "$(jq -c --arg r "$r" '.[$r] // {}' <<<"$times")" '[.[] | select($t[.pkg] | type == "number")] | length' <<<"$items" | tr -d '\r')
        echo "go-lib: split: $r: $timed of $(wc -l <<<"$all" | tr -d ' ') packages have a time on main; the rest weigh their size"
        summary "split: $r: $timed of $(wc -l <<<"$all" | tr -d ' ') packages have a time on main; the rest weigh their size"
      fi
    fi
    echo '{}' >"$work/tests.json"
    [ "$by" != time ] || jq -c --arg r "$r" '.[$r] // {}' <"$work/test-times.json" >"$work/tests.json"
    jobs=$(jq -n -c --argjson items "$items" --argjson n "$n" --argjson share "$share" --arg by "$by" \
      --slurpfile tests "$work/tests.json" --argjson plan_cap "$plan_cap" "$pack")
    if [ "$by" = time ]; then
      line=$(jq -n -r --argjson jobs "$jobs" --slurpfile tests "$work/tests.json" "$deal_line" | tr -d '\r')
      if [ -n "$line" ]; then
        echo "go-lib: split: $r: $line"
        summary "split: $r: $line"
      fi
    fi
    plan=$(jq -c --arg r "$r" --arg by "$by" --argjson jobs "$jobs" '.[$r] = {by: $by, jobs: $jobs}' <<<"$plan")
    # shellcheck disable=SC2086 # the packages, one a word
    reach=$(jq -c --arg r "$r" '.[$r] = ($ARGS.positional)' --args $all <<<"$reach")
    ;;
  esac
  jq -r --arg r "$r" '.[$r] // empty | .by as $by | .jobs[]
    | "split: \($r) (\($by)): \(.domain)\(if (.parts // 1) > 1 or .packed then " \(.part // 1)/\(.parts // 1)" else "" end): \(if .pkgs then (.pkgs | split(" ") | length | tostring) + " packages" else "its domain" end)\(if .weight then ", weight \(.weight)" else "" end)\(if (.shares // []) != [] then ", shares of " + (.shares | map("\(.pkg) \(.k)/\(.of)") | join(", ")) else "" end)"' <<<"$plan" |
    tr -d '\r' | while IFS= read -r line; do
      echo "go-lib: $line"
      summary "$line"
    done
done <<<"$runners"
out split "$plan"
out reached "$reach"
reason_out
