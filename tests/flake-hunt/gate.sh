# shellcheck shell=bash disable=SC2016,SC2034,SC2154
# The gate: green when the plan named no test (no hunt ran) or every hunt job was green; red when the
# plan was not green, or when it planned a hunt that did not finish green, skipped included.
gate() { # $1 plan's result, $2 hunt's result, $3 the plan's run object
  run go-lib/flake-hunt.sh MODE=gate "NEEDS={\"plan\":{\"result\":\"$1\"},\"hunt\":{\"result\":\"$2\"}}" "RUN=$3"
}
check() {
  gate success skipped '{"hunt":false}'
  want_exit 0
  want_out gate success
  want_says 'go-flake-hunt: gate: no test to hunt, so no job ran: green'

  gate success success '{"hunt":true}'
  want_exit 0
  want_out gate success

  gate success skipped '{"hunt":true}'
  want_exit 1
  want_out gate failure
  want_says 'gate: hunt: skipped'

  gate success failure '{"hunt":true}'
  want_exit 1
  want_out gate failure

  gate failure skipped ''
  want_exit 1
  want_out gate failure
  want_says 'gate: plan: failure, so no hunt ran'
}
# A planned hunt that was skipped or red is read as green.
break_file=go-lib/flake-hunt.sh
break_from='  if [ "$hunt" != success ]; then'
break_to='  if false; then'
