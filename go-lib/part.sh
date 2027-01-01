# shellcheck shell=bash
# A domain split by parts=N: each of its N jobs runs its own share of the domain's top-level tests.
# Sourced by test.sh. Its page: docs/go-lib.md, "parts: a domain in N jobs".
#
# run_parts lists the tests of each module's packages with go test -list, gives each (package, test) to
# one part by a hash of the two, so a test added or removed moves no other, and runs this part's with
# -run. Packages go together in one go test where its one -run picks each package's own share and no
# more. A package with no test to list runs whole, in the first part that has a test, so that
# actions/test-counts still judges it. A packed job (PACKED) runs a package split.sh did not share whole:
# it goes in the same go test as the shared packages' tests, its own named beside them, so that a job makes
# one call a module. It goes in a go test with no -run, with the others of its module like it, when no such
# call has room for it, when the names would pick a test of another share, or when go test -list did not
# surely give all its tests; and when the module has no shared package.
#
# Of a shared package, a packed job runs the tests that split.sh dealt its share by their time on main (deal),
# and those the deal does not name whose hash falls to its share. The deal only says which share a test is in:
# what runs is what go test -list printed, so a dealt test that is gone is never named.
#
# In (environment): test.sh's, and PART and PARTS; JOB, PART_KIND (unit, os-leg, race or os-report),
# PART_RUNNER and CI_DOMAIN name the record; CI_PARTS_JSON, where the record goes (none when empty);
# PART_MAX, the most bytes one go test's packages and -run take (20000 on Windows, whose whole command line
# holds 32767 characters; 100000 on any other system: Linux takes 131072 bytes in one argument).
# Out: the events in CI_TEST_JSON; the record, {kind, runner, domain, part, parts, packed, pkgs, times (seconds a
# package), tests (seconds a top-level test of each package with its parallel subtests, the mean of its -count
# rounds), listed, ran, rounds, again, passed, failed, skipped}, in CI_PARTS_JSON, for the parts job; empty=true to $GITHUB_OUTPUT when no test
# of this part's is among the domain's reached packages, and nothing ran. ran holds a test once for each time it
# ran over the COUNT rounds (rounds), so a second run in one job is seen, and again holds [package, test, runs]
# for each test run more often than that. A task's count is not known, so there ran holds each test once.

# part_plan reads each module's list, <work>/<k>.list, and gives {listed, batches}. A batch is one go test:
# its module, its packages, the tests its -run names (none: the packages run whole) and n, its count of
# listed tests.
# shellcheck disable=SC2016 # jq's own variables
part_plan='
def hash: "\(.pkg) \(.test)" | reduce explode[] as $c (0; (. * 31 + $c) % 1000003);
def part_of: hash % $parts + 1;
def dir_of($k): $mods[$k] as $mo | ltrimstr($mo.path) | ltrimstr("/") as $rel
  | (if $mo.m == "." then $rel elif $rel == "" then $mo.m else $mo.m + "/" + $rel end) | if . == "" then "." else "./" + . end;
def long: (.run | keys_unsorted) + .pkgs | map(utf8bytelength + 1) | add;
def chunks: reduce .[] as $t ([[]];
  if (.[-1] | length) > 0 and ((.[-1] + [$t]) | join("|") | utf8bytelength) > $max then . + [[$t]] else .[-1] += [$t] end);
def is_whole: . as $p | $packed and ($shares[$p.pkg | dir_of($p.k)] == null);
def set: map({key: ., value: true}) | from_entries;
# plain: a line go test -list prints itself. Any other comes from the package itself, and may hide a name.
# unsure: the packages that printed such a line, and those with test files that listed no test: a TestMain may have
# ended before the list. A benchmark listed says it did not: go prints the tests before the benchmarks.
def plain: test("^((Test|Example|Fuzz|Benchmark)[\\p{L}\\p{N}_]*\r?\n|ok  .*\n|\\?   .*\\[no test files\\]\r?\n)$");
# room: the first batch that takes the tests $mine of $pkg, with no test of $rest and none it must not run.
def room($k; $pkg; $mine; $rest): . as $batches
  | [range(length) | . as $i | $batches[$i] as $b
      | select($b.k == $k
          and (any($rest[]; $b.run[.]) | not) and (any($mine[]; $b.skip[.]) | not)
          and (($b | .pkgs += [$pkg] | .run += ($mine | set) | long) <= $max))
      | $i] | first;
def put($i; $pkg; $mine; $rest):
  .[$i] |= (.pkgs += [$pkg] | .run += ($mine | set) | .skip += ($rest | set) | .n += ($mine | length));
[inputs as $line | (input_filename | split("/") | last | rtrimstr(".list")) as $k | $line | fromjson?
  | select(type == "object" and .Package != null) | . + {k: $k}] as $events
| ([$events[] | select(.Action == "output" and .Test == null) | . as $e | .Output // ""
    | capture("^(?<t>(Test|Example|Fuzz)[\\p{L}\\p{N}_]*)\r?\n$") | {k: $e.k, pkg: $e.Package, test: .t}]
  | unique) as $tests
| ([$tests[] | part_of] | min // 1) as $first
| (([$events[] | {k, pkg: .Package}] | unique) - ([$tests[] | {k, pkg}] | unique)) as $testless
| ([$events[] | {k, pkg: .Package}] | unique | map(select(is_whole))) as $wholes
| ([$events[] | select(.Action == "output" and (.Output // "" | plain | not)) | {k, pkg: .Package}]
    + ($testless - [$events[] | select(.Action == "output" and (.Output // "" | test("^Benchmark[\\p{L}\\p{N}_]*\r?\n$|\\[no test files\\]\r?\n$"))) | {k, pkg: .Package}])
  | unique) as $unsure
| ([$tests | group_by([.k, .pkg])[] | {key: "\(.[0].k) \(.[0].pkg)", value: map(.test)}] | from_entries) as $names
| reduce ($tests | map(select(is_whole | not)) | group_by([.k, .pkg])[]) as $g ([];
    $g[0].k as $k | $g[0].pkg as $pkg
    | ($pkg | dir_of($k)) as $dir | $shares[$dir] as $sh | ($deal[0][$dir] // {}) as $dealt
    | [$g[] | select(if $sh then ($dealt[.test] // (hash % $sh.of + 1)) == $sh.k else part_of == $part end) | .test] as $mine
    | (($g | map(.test)) - $mine) as $rest
    | if $mine == [] then .
      elif ($mine | join("|") | utf8bytelength) + ($pkg | utf8bytelength) > $max then
        . + [$mine | chunks[] | . as $c | {k: $k, pkgs: [$pkg], run: set, skip: ($g | map(.test) - $c | set), n: length}]
      else
        room($k; $pkg; $mine; $rest) as $i
        | if $i == null then . + [{k: $k, pkgs: [$pkg], run: ($mine | set), skip: ($rest | set), n: ($mine | length)}]
          else put($i; $pkg; $mine; $rest) end
      end)
| reduce ($wholes - $unsure)[] as $p (.;
    ($names["\($p.k) \($p.pkg)"] // []) as $mine
    | room($p.k; $p.pkg; $mine; []) as $i
    | if $i == null then . else put($i; $p.pkg; $mine; []) end)
| . as $named
| ($wholes - [$named[] | .k as $k | .pkgs[] | {k: $k, pkg: .}] | group_by(.k)
    | map(.[0].k as $k | map(.pkg) | chunks[] | . as $pkgs | (set) as $in
      | {k: $k, pkgs: $pkgs, run: {}, n: ([$tests[] | select(.k == $k and $in[.pkg])] | length)})) as $whole
| $whole + $named + [$testless | map(select(is_whole | not) | select(. as $p | $shares[$p.pkg | dir_of($p.k)] as $sh | if $sh then $sh.k == 1 else $part == $first end))
    | group_by(.k)[] | {k: .[0].k, pkgs: map(.pkg), run: {}, n: 0}]
| {listed: [$tests[] | [.pkg, .test]], batches: .,
   dirs: ([$events[] | . as $e | {key: .Package, value: (.Package | dir_of($e.k))}] | from_entries)}'

# With a task, a part is a share of packages, not of tests: a task runs the packages it is handed whole,
# so a test of a package in two parts would run twice. part_pkgs gives {listed, pkgs}: the packages of this
# part by a hash of the import path, and the packages with no test in the first part that has one.
# shellcheck disable=SC2016 # jq's own variables
part_pkgs='
def part_of: reduce explode[] as $c (0; (. * 31 + $c) % 1000003) | . % $parts + 1;
def dir_of($k): $mods[$k] as $mo | ltrimstr($mo.path) | ltrimstr("/") as $rel
  | (if $mo.m == "." then $rel elif $rel == "" then $mo.m else $mo.m + "/" + $rel end) | if . == "" then "." else "./" + . end;
[inputs as $line | (input_filename | split("/") | last | rtrimstr(".list")) as $k | $line | fromjson?
  | select(type == "object" and .Package != null) | . + {k: $k}] as $events
| ([$events[] | select(.Action == "output" and .Test == null) | . as $e | .Output // ""
    | capture("^(?<t>(Test|Example|Fuzz)[\\p{L}\\p{N}_]*)\r?\n$") | {k: $e.k, pkg: $e.Package, test: .t}]
  | unique) as $tests
| ([$tests[] | .pkg | part_of] | min // 1) as $first
| (([$events[] | {k, pkg: .Package}] | unique) - ([$tests[] | {k, pkg}] | unique)) as $testless
| {listed: [$tests[] | [.pkg, .test]],
   pkgs: (([$tests[] | select((.pkg | part_of) == $part) | {k, pkg}] | unique)
     + (if $part == $first then $testless else [] end)),
   dirs: ([$events[] | . as $e | {key: .Package, value: (.Package | dir_of($e.k))}] | from_entries)}'

# part_args sets plan_args, jq's arguments for a plan: the part and parts, the modules by number (their folder
# and module path, so a package's ./dir can be named), split's shares and whether the job is packed. A packed
# job (PACKED) runs every test of its packages, so it plans as part 1 of 1, but for a package split.sh shared
# (SHARES, [{pkg, k, of, deal}]): of that one it runs share k of of. deal, a list of test names a share, goes to
# jq as a file, <work>/deal.json, {pkg: {test: share}}, since a Windows command line has no room for it; a name in
# two lists is in the later share alone, and a list past of is no share's. $1 the work folder.
part_args() {
  local work=$1 f n mods='{}' shares='{}' packed=false part=${PART:?} parts=${PARTS:?}
  for f in "$work"/*.module; do
    n=$(basename "$f" .module)
    mods=$(jq -c --arg n "$n" --arg m "$(<"$f")" --arg p "$(tr -d '\r' <"$work/$n.path")" \
      '. + {($n): {m: $m, path: $p}}' <<<"$mods")
  done
  echo '{}' >"$work/deal.json"
  if [ "${PACKED:-false}" = true ]; then
    packed=true
    part=1
    parts=1
    if ! shares=$(jq -c 'if type == "array" then map({key: .pkg, value: {k, of}}) | from_entries else {} end' <<<"${SHARES:-[]}") ||
      ! jq -c 'if type == "array" then map({key: .pkg, value: ([(.deal // [])[:.of] | to_entries[]
        | (.key + 1) as $k | .value[] | {key: ., value: $k}] | from_entries)}) | from_entries else {} end' <<<"${SHARES:-[]}" >"$work/deal.json"; then
      echo "::error title=go-lib::$JOB: the job's shares are not a list split.sh gives: ${SHARES:-}"
      return 1
    fi
  fi
  plan_args=(--argjson part "$part" --argjson parts "$parts" --argjson mods "$mods" --argjson shares "$shares"
    --argjson packed "$packed" --slurpfile deal "$work/deal.json")
}

# run_parts runs this part. $1 the modules, one a line; $2... go's arguments for the run.
run_parts() {
  local mods=$1 work=$CI_TEST_JSON.parts m pkgs k=0 re status=0 a
  shift
  local list_args=(test -json -list . -timeout "$TIMEOUT")
  [ "${RACE:-false}" = true ] && list_args+=(-race)
  [ -n "${TAGS:-}" ] && list_args+=(-tags "$TAGS")
  mkdir -p "$work"
  while IFS= read -r m; do
    [ -n "$m" ] || continue
    pkgs=$(module_pkgs "$m")
    [ -n "$pkgs" ] || continue
    k=$((k + 1))
    printf '%s\n' "$m" >"$work/$k.module"
    (cd "$m" && GOWORK=off go list -m) >"$work/$k.path"
    echo "go-lib: $JOB: module $m: go ${list_args[*]} $pkgs"
    # shellcheck disable=SC2086 # pkgs is a list of ./paths, none with a space
    if ! (cd "$m" && go "${list_args[@]}" $pkgs) >"$work/$k.list"; then
      cat "$work/$k.list" >>"$CI_TEST_JSON"
      # go -json gives a build or vet error as events on stdout, so print them: the log says why. The
      # bar keeps a line of the repository's from reading as a workflow command.
      jq -R -r 'fromjson? | .Output // empty | rtrimstr("\n") | split("\n|\r"; "")[] | "| " + gsub("##\\["; "## [")' "$work/$k.list" | tr -d '\r'
      echo "::error title=go-lib::$JOB: module $m: go test -list failed, so this part ran no test"
      status=1
    fi
  done <<<"$mods"
  if [ "$k" -eq 0 ]; then
    echo "::error title=go-lib::$JOB: no module had a package to test (modules ${MODULES:-[\".\"]}, packages ${CI_PKGS:-./...}), so no test ran"
    return 1
  fi
  [ "$status" -eq 0 ] || return 1
  local plan_args
  part_args "$work" || return 1
  if [ -n "${TASK:-}" ]; then
    part_task "$work"
    return
  fi
  local max=100000
  case ${RUNNER_OS:-$OSTYPE} in Windows | msys* | cygwin*) max=20000 ;; esac
  if ! jq -n -c -R "${plan_args[@]}" --argjson max "${PART_MAX:-$max}" \
    "$part_plan" "$work"/*.list >"$work/plan.json"; then
    echo "::error title=go-lib::$JOB: jq could not split the tests go test -list gave, so no test ran"
    return 1
  fi
  echo "go-lib: $JOB: part $PART of $PARTS: $(jq -r '"\([.batches[].n] | add // 0) of the \(.listed | length) listed tests"' "$work/plan.json")"
  if [ "$(jq -r '.batches | length' "$work/plan.json" | tr -d '\r')" = 0 ]; then
    echo "go-lib: $JOB: no test of this part's is among the reached packages, so nothing runs here"
    out empty true
  fi
  while IFS=$'\t' read -r k pkgs re; do
    [ -n "$k" ] || continue
    m=$(<"$work/$k.module")
    a=("$@")
    [ -n "$re" ] && a+=(-run "^($re)\$")
    echo "go-lib: $JOB: module $m: go ${a[*]} $pkgs"
    # shellcheck disable=SC2086 # pkgs is a list of import paths, none with a space
    (cd "$m" && go "${a[@]}" $pkgs </dev/null) >>"$CI_TEST_JSON" || status=1
  done < <(jq -r '.batches[] | [.k, (.pkgs | join(" ")), (.run | keys_unsorted | join("|"))] | join("\t")' "$work/plan.json" | tr -d '\r')
  part_record "$work/plan.json" || status=1
  return "$status"
}

# part_task runs this part of a task job: the task, with CI_PKGS the packages of this part, as paths from the
# repository's root. $1 the work folder, holding each module's list, folder and module path.
part_task() {
  local work=$1 k pkg m path rel pkgs=''
  if ! jq -n -c -R "${plan_args[@]}" "$part_pkgs" "$work"/*.list >"$work/plan.json"; then
    echo "::error title=go-lib::$JOB: jq could not split the packages go test -list gave, so no test ran"
    return 1
  fi
  while IFS=$'\t' read -r k pkg; do
    [ -n "$k" ] || continue
    m=$(<"$work/$k.module")
    path=$(tr -d '\r' <"$work/$k.path")
    rel=${pkg#"$path"}
    rel=${rel#/}
    [ -n "$rel" ] || rel=.
    if [ "$m" = . ]; then pkgs+="./$rel "; elif [ "$rel" = . ]; then pkgs+="./$m "; else pkgs+="./$m/$rel "; fi
  done < <(jq -r '.pkgs[] | [.k, .pkg] | @tsv' "$work/plan.json" | tr -d '\r')
  pkgs=${pkgs% }
  echo "go-lib: $JOB: part $PART of $PARTS: task $TASK over ${pkgs:-no package}"
  if [ -z "$pkgs" ]; then
    echo "go-lib: $JOB: no package of this part's is among the reached packages, so nothing runs here"
    out empty true
    part_record "$work/plan.json"
    return
  fi
  CI_PKGS=$pkgs
  export CI_PKGS
  local status=0
  task_cmd || status=1
  part_record "$work/plan.json" || status=1
  return "$status"
}

# part_record writes this part's record from its plan, $1, and the events. Go stops a test's clock while its
# parallel subtests run, so theirs are added to it; the clock of a test that is not parallel runs on, and holds
# them already. Not counted twice over: the few seconds of a parallel subtest before its t.Parallel.
part_record() {
  [ -n "${CI_PARTS_JSON:-}" ] || return 0
  mkdir -p "$(dirname "$CI_PARTS_JSON")"
  jq -n -c -R --slurpfile plan "$1" --arg kind "${PART_KIND:-}" --arg runner "${PART_RUNNER:-}" \
    --arg domain "${CI_DOMAIN:-}" --argjson part "$PART" --argjson parts "$PARTS" \
    --argjson packed "$([ "${PACKED:-false}" = true ] && echo true || echo false)" \
    --argjson rounds "${COUNT:-1}" --arg task "${TASK:-}" '
    def ended($a): map(select(.Action == $a) | [.Package, .Test]) | unique | length;
    def names($a): map(select(.Action == $a) | {key: ([.Package, .Test] | tojson), value: true}) | from_entries;
    [inputs | fromjson? | select(type == "object")] as $all
    | [$all[] | select(.Test != null)] as $t
    | ($plan[0].dirs // {}) as $dirs
    | ($t | names("run")) as $started
    | ($t | names("pause")) as $paused
    | [$t[] | select(.Action == "run" and (.Test | contains("/") | not)) | [.Package, .Test]] as $runs
    | {kind: $kind, runner: $runner, domain: $domain, part: $part, parts: $parts, packed: $packed,
       pkgs: ([$dirs[]] | unique),
       times: ([$all[] | select(.Test == null and (.Action == "pass" or .Action == "fail") and .Elapsed != null)
         | {key: ($dirs[.Package] // .Package), value: .Elapsed}] | group_by(.key) | map({key: .[0].key, value: (map(.value) | add)}) | from_entries),
       tests: ([$t[] | select((.Action == "pass" or .Action == "fail" or .Action == "skip") and .Elapsed != null)
         | . as $e | (.Test | split("/")) as $n
         # A subtest is added when it called t.Parallel, and so did every test between it and the top-level one.
         | select(($n | length) == 1 or ($paused[[$e.Package, $e.Test] | tojson]
             and all(range(2; $n | length) | [$e.Package, ($n[0:.] | join("/"))] | tojson; $paused[.] or ($started[.] | not))))
         | {pkg: ($dirs[.Package] // .Package), test: $n[0], s: .Elapsed, top: (($n | length) == 1)}] | group_by([.pkg, .test])
         | map(select(any(.[]; .top)) | {pkg: .[0].pkg, test: .[0].test, s: ((map(.s) | add) / (map(select(.top)) | length))})
         | group_by(.pkg)
         | map({key: .[0].pkg, value: (map({key: .test, value: .s}) | from_entries)}) | from_entries),
       listed: $plan[0].listed,
       ran: ($runs
         | if $task != "" then unique
           else [group_by(.)[] | . as $g | range(($g | length) / $rounds | ceil) | $g[0]] end),
       rounds: $rounds,
       again: [$runs | group_by(.)[] | select($task == "" and length > $rounds) | .[0] + [length]],
       passed: ([$t[] | select(.Action == "pass")] | length), failed: ($t | ended("fail")),
       skipped: ($t | ended("skip"))}' "$CI_TEST_JSON" >"$CI_PARTS_JSON"
}
