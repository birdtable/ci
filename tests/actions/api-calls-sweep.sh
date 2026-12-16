# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# actions/verdict/api-calls-sweep.sh over a stubbed gh: two repositories (and .github, left out); a run
# whose jobs hold no verdict is passed over; the runs that carry an api-calls annotation are listed
# by their total, highest first; a run whose annotation is not "run <number>" is left out; an
# organisation with no run that carries one says so; RUNS that is not a whole number is refused.
check() {
  stub_cmd gh 'case "$*" in
*orgs/o/repos*) printf "alpha\nbeta\n.github\n" ;;
*repos/o/alpha/actions/runs\?*) printf "1 https://u/alpha/1\n2 https://u/alpha/2\n" ;;
*repos/o/beta/actions/runs\?*) printf "3 https://u/beta/3\n4 https://u/beta/4\n" ;;
*repos/o/alpha/actions/runs/1/jobs*) echo 11 ;;
*repos/o/alpha/actions/runs/2/jobs*) ;;
*repos/o/beta/actions/runs/3/jobs*) echo 33 ;;
*repos/o/beta/actions/runs/4/jobs*) echo 44 ;;
*check-runs/11/annotations*) echo "run 70" ;;
*check-runs/33/annotations*) echo "run 140" ;;
*check-runs/44/annotations*) echo "something else" ;;
*) echo "stub gh: unexpected $*" >&2; exit 1 ;;
esac'
  run actions/verdict/api-calls-sweep.sh ORG=o
  want_exit 0
  want_says '| 140 | beta | https://u/beta/3 |'
  want_says '| 70 | alpha | https://u/alpha/1 |'
  want_not_says 'something else'
  want_not_says 'https://u/alpha/2'
  want_not_says 'https://u/beta/4'
  [ "$(grep -n '^| 140 ' "$out_dir/log" | cut -d: -f1)" -lt "$(grep -n '^| 70 ' "$out_dir/log" | cut -d: -f1)" ] ||
    fail "the heavier run is not listed first"
  want_summary '| 140 | beta |'

  run actions/verdict/api-calls-sweep.sh ORG=o TOP=1
  want_exit 0
  want_says '| 140 | beta |'
  want_not_says '| 70 | alpha |'

  stub_cmd gh 'case "$*" in *orgs/o/repos*) echo alpha ;; *) ;; esac'
  run actions/verdict/api-calls-sweep.sh ORG=o
  want_exit 0
  want_says 'no run carried an api-calls annotation'

  run actions/verdict/api-calls-sweep.sh ORG=o RUNS=many
  want_exit 1
  want_says 'RUNS and TOP are whole numbers'
}
break_file=actions/verdict/api-calls-sweep.sh
break_from='sort -rn "$rows"'
break_to='sort -n "$rows"'
