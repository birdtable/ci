# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# When go-nightly.yml's fuzz job seals: its step's own if:, read as jq, over each owner, visibility and outcome.
# Only a red of the fuzz step on a target, in a public repository of owner 342701058, gives the step; another
# owner, a private, internal or empty visibility, no failed target or a green job gives none. The upload needs
# the step to have ended green.
cond() { # $1 the step's name: prints its if: as a jq filter, or nothing when it holds a word not known here
  local c
  c=$(awk -v name="      - name: $1" '/^  fuzz:$/ { on = 1 } on && $0 == name { step = 1; next } step && /^      - / { exit }
    step && sub(/^        if: /, "")' "$CI/.github/workflows/go-nightly.yml")
  c=$(sed -e 's/failure()/.failure/g' -e 's/steps\.fuzz\.outputs\.failed-targets/.targets/g' -e 's/steps\.seal\.outcome/.seal/g' \
    -e 's/github\.event\.repository\.visibility/.visibility/g' -e 's/github\.repository_owner_id/.owner/g' \
    -e 's/&&/and/g' -e 's/||/or/g' -e "s/'/\"/g" <<<"$c")
  case $c in *github.* | *steps.* | *inputs.* | '') ;; *) printf '%s' "$c" ;; esac
}
want_step() { # $1 true or false, $2 the filter, $3 the run, as JSON
  local got
  got=$(jq -r "$2" <<<"$3" 2>&1)
  [ "$got" = "$1" ] || fail "in $3: want $1, got $got"
}
check() {
  local seal upload owner visibility targets red want
  seal=$(cond 'seal the failing inputs')
  upload=$(cond 'the sealed inputs')
  [ -n "$seal" ] && [ -n "$upload" ] || { fail "the if: of the seal step or of its upload cannot be read"; return; }
  for owner in 342701058 342701059 ''; do
    for visibility in public private internal ''; do
      for targets in 1 12 ''; do
        for red in true false; do
          want=false
          [ "$owner $visibility $red" != '342701058 public true' ] || [ -z "$targets" ] || want=true
          want_step "$want" "$seal" "{\"owner\": \"$owner\", \"visibility\": \"$visibility\", \"targets\": \"$targets\", \"failure\": $red}"
        done
      done
    done
  done
  want_step true "$upload" '{"failure": true, "seal": "success"}'
  for want in failure skipped cancelled ''; do
    want_step false "$upload" "{\"failure\": true, \"seal\": \"$want\"}"
  done
}
break_file=.github/workflows/go-nightly.yml
break_from=" && github.repository_owner_id == '342701058'"
break_to=''
