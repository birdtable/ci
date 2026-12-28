# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# (A case is sourced by tests/cases.sh; its break strings are text of break_file, taken literally.)
# The env of the step proof in job gate of go-nightly.yml, whole: the file as it is keeps the rule. A copy that
# lost a line of it is red, MOVED first, which proof.sh reads as true when it is not given, so that a night over
# an unmoved main would name a tree; so is a copy with another value or with one line more.
wf=.github/workflows/go-nightly.yml
env_edit() { # $1 a perl edit of the env's lines, $2 the copy's name in work
  mkdir -p "$work"
  EDIT=$1 perl -0777 -ne '/\n        id: proof\n        env:\n/ or exit 1; my ($head, $rest) = ($` . $&, $'\'');
    $rest =~ /\A((?:          .*\n)+)/ or exit 1; my ($env, $tail) = ($1, $'\''); $_ = $env; eval $ENV{EDIT}; die $@ if $@;
    exit 1 if $_ eq $env; print $head, $_, $tail' "$CI/$wf" >"$work/$2" || fail "env_edit: '$1' changes nothing in $wf"
}
rules() { # $1 the copy
  run go-lib/rules.sh WORKFLOW="$1" PROFILE=go-nightly
  want_exit 1
  want_says "job gate: the env of the step proof is not, line for line, the one proof.sh is given in go-nightly.yml"
}
check() {
  run go-lib/rules.sh "WORKFLOW=$CI/$wf"
  want_exit 0

  local name
  for name in MOVED GATE FULL TARGET_REPOSITORY EVENT MACOS OS; do
    env_edit "s/^          $name: .*\\n//m" "no-$name.yml"
    rules "no-$name.yml"
  done
  env_edit 's/^          MOVED: .*$/          MOVED: true/m' moved.yml
  rules moved.yml
  env_edit '$_ .= "          BASH_ENV: ./env.sh\n"' more.yml
  rules more.yml
}
break_file=go-lib/rules.sh
break_from='if (!a || substr(text[p], a, b - a) != envwant) bad('
break_to='if (!a) bad('
