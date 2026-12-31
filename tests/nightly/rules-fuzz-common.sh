# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# A copy of the files rules.sh reads, whose fuzz-recipient.txt holds a line of the right form, for the cases of
# the rule of the sealed inputs.
wf=.github/workflows/go-nightly.yml
key=age1tagpq1$(printf 'q%.0s' {1..2005})
fresh() { # a copy of the files the rules read, in the next run's working folder
  mkdir -p "$work/copy/.github"
  cp -R "$CI/go-lib" "$CI/actions" "$work/copy/"
  cp -R "$CI/.github/workflows" "$work/copy/.github/"
  printf '%s\n' "$key" >"$work/copy/go-lib/fuzz-recipient.txt"
}
rules() { local CI=$work/copy; run go-lib/rules.sh "WORKFLOW=$work/copy/$wf"; }
red_with() { # $1 what the rule says
  rules
  want_exit 1
  want_says "$1"
}
mutate() { # $1 a file, $2 text that is in it once, $3 what it becomes, $4 what the rule then says
  cp "$CI/$1" "$work/copy/$1"
  FROM=$2 TO=$3 perl -0777 -i -pe 'my $n = s/\Q$ENV{FROM}\E/$ENV{TO}/g; die unless $n == 1' "$work/copy/$1" 2>/dev/null ||
    fail "mutate: '$2' is not in $1 once"
  red_with "$4"
  cp "$CI/$1" "$work/copy/$1"
}
