# shellcheck shell=bash disable=SC2154
# A module of one package, example.com/m/a, with the fuzz targets a case names, and a go whose list
# names it and whose test is the case's own bash, for fuzz.sh's cases. word stands for an input: a
# case's go prints it, and the log and the summary must not hold it.
word=quokkafenn
targets() { # $1 the bash go test runs, its target's name in $name; $2... the targets' names
  local n lines=()
  for n in "${@:2}"; do lines+=("func $n(f *testing.F) {}"); done
  put a/a_test.go 'package a' "${lines[@]}"
  stub_cmd go "
tab=\$'\\t' word=$word
case \"\$1\" in
list) printf 'example.com/m/a\\t%s/a\\n' \"\$PWD\" ;;
test)
  name=\${5#^} name=\${name%\\\$}
  $1
  ;;
esac"
}
fuzz() { # $@ more NAME=value
  run go-lib/fuzz.sh 'MODULES=["."]' FUZZTIME=30s MINUTES=60 "$@"
}
want_line() { # $1 a whole line of the log
  grep -qxF -- "$1" "$out_dir/log" || { fail "the log: want the line '$1'"; log_lines; }
}
want_no_word() {
  want_not_says "$word"
  want_no_summary "$word"
}
