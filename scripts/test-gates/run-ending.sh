# --- how a run ends (#382) ----------------------------------------------------------------
# An EXIT trap does not run in a subshell, so the one way to see what a run prints last is to run
# one. `fr_script` copies the frame out of the suite's text by its two marker lines and puts a body
# after it; `fr_run` runs that as a process under the shell it is given, and prints its status.
# The process starts with HUP, INT and TERM at their defaults: a shell cannot trap a signal it was
# started ignoring, and a job started with `&`, as the quality gate starts this suite, is started
# ignoring INT.
fr_d="$TMP/fr-382"; mkdir -p "$fr_d"
fr_shells=sh; ! command -v dash >/dev/null 2>&1 || fr_shells="sh dash"
fr_py='import os, signal, sys
for s in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
    signal.signal(s, signal.SIG_DFL)
os.execvp(sys.argv[1], sys.argv[1:])'
fr_frame() { ( IFS='
'; set -f; awk '/^# --- the frame begins/ { on = 1 } on { print } /^# --- the frame ends/ { exit }' $SUITE_FILES ); }
fr_script() { # fr_script <name> — the frame, then the body on stdin, as $fr_d/<name>.sh
  { echo 'set -u'; fr_frame; cat; } > "$fr_d/$1.sh"
}
fr_run() { # fr_run <shell> <name> [<argument>...] — the run's status; all it printed is in $fr_d/<name>.all
  _fr_sh=$1; _fr_n=$2; shift 2
  python3 -c "$fr_py" "$_fr_sh" "$fr_d/$_fr_n.sh" "$@" > "$fr_d/$_fr_n.all" 2>&1; echo "$?"
}
fr_gone() { [ -s "$1" ] && [ ! -e "$(cat "$1")" ]; }   # the run wrote down where its own $TMP was, and removed it
fr_lines() { # fr_lines <from> <to> — the lines that `report "case N" no "detail N"` leaves for the end
  _fr_i=$1; while [ "$_fr_i" -le "$2" ]; do printf '  FAIL case %s — detail %s\n' "$_fr_i" "$_fr_i"; _fr_i=$((_fr_i+1)); done
}

# 489. #382 AC1 — a failed case is on one line again directly above the count, on stderr like the
#      line where it failed: its name, then its detail on that line, cut at 200 bytes and never
#      inside a character of two, three or four bytes. The line where it failed stays whole.
fr_a=$(printf '%0198d' 0)
fr_script fails <<'EOF'
printf '%s\n' "$TMP" > "$1"
report "one passes" ok
report "two fails" no "its detail,
on two lines$(printf '\t')and a tab$(printf '\r')and a return"
report "three fails" no "${2}0é and more"
report "four fails" no "${2}—and more"
report "five fails" no "${2}é, which ends at the cut"
report "six fails" no "${2%0}𝄞 and more"
report "seven
fails" no "a name on two lines"
report "eight passes" ok
suite_finish
EOF
bad=""
case $(fr_frame | sed -n '$p') in '# --- the frame ends'*) ;; *) bad="$bad[the suite's text holds no frame] " ;; esac
for fr_s in $fr_shells; do
  out=$(fr_run "$fr_s" fails "$fr_d/fails.tmp" "$fr_a")
  [ "$out" = 1 ] || bad="$bad[$fr_s-status=$out] "
  [ "$(tail -n 8 "$fr_d/fails.all")" = "
  FAIL two fails — its detail, on two lines and a tab and a return
  FAIL three fails — ${fr_a}0…
  FAIL four fails — ${fr_a}…
  FAIL five fails — ${fr_a}é…
  FAIL six fails — ${fr_a%0}…
  FAIL seven fails — a name on two lines
test-gates: 2 passed, 6 failed, 0 skipped" ] || bad="$bad[$fr_s-last-lines=$(tail -n 8 "$fr_d/fails.all" | cut -c1-40 | tr '\n' '|')] "
  [ "$(grep -c '^  FAIL two fails — its detail,$' "$fr_d/fails.all")" = 1 ] || bad="$bad[$fr_s-the-line-where-it-failed] "
  [ "$(grep -c "^on two lines$(printf '\t')and a tab$(printf '\r')and a return\$" "$fr_d/fails.all")" = 1 ] || bad="$bad[$fr_s-its-second-line] "
  [ "$(grep -c 'é and more$' "$fr_d/fails.all")" = 1 ] || bad="$bad[$fr_s-its-detail-whole] "
  fr_gone "$fr_d/fails.tmp" || bad="$bad[$fr_s-its-TMP-is-left] "
  python3 -c "$fr_py" "$fr_s" "$fr_d/fails.sh" "$fr_d/fails.tmp" "$fr_a" > "$fr_d/fails.out" 2> "$fr_d/fails.err"
  [ "$(sed -n '$p' "$fr_d/fails.out")" = 'test-gates: 2 passed, 6 failed, 0 skipped' ] || bad="$bad[$fr_s-stdout-ends=$(sed -n '$p' "$fr_d/fails.out")] "
  ! grep -q FAIL "$fr_d/fails.out" || bad="$bad[$fr_s-a-FAIL-line-on-stdout] "
  [ "$(tail -n 6 "$fr_d/fails.err" | sed -n '1p')" = '  FAIL two fails — its detail, on two lines and a tab and a return' ] || bad="$bad[$fr_s-stderr-ends] "
done
[ -z "$bad" ] && report "ending: a failed case is one line again, directly above the count" ok \
  || report "ending: a failed case is one line again, directly above the count" no "$bad"

# 490. #382 AC2 — 18 failed cases fit above the count, after the last case; of 19, the first 17
#      and a line for the rest. The count stays last.
fr_script fails-n <<'EOF'
i=0; while [ "$i" -lt "$1" ]; do i=$((i+1)); report "case $i" no "detail $i"; done
report "the last passes" ok
$2
EOF
bad=""
for fr_s in $fr_shells; do
  out=$(fr_run "$fr_s" fails-n 1 suite_finish)
  [ "$out|$(tail -n 3 "$fr_d/fails-n.all")" = "1|
$(fr_lines 1 1)
test-gates: 1 passed, 1 failed, 0 skipped" ] || bad="$bad[$fr_s-of-1=$out|$(tail -n 2 "$fr_d/fails-n.all" | tr '\n' '|')] "
  out=$(fr_run "$fr_s" fails-n 18 suite_finish)
  [ "$out|$(tail -n 21 "$fr_d/fails-n.all")" = "1|  ok   the last passes

$(fr_lines 1 18)
test-gates: 1 passed, 18 failed, 0 skipped" ] || bad="$bad[$fr_s-of-18=$out|$(tail -n 2 "$fr_d/fails-n.all" | tr '\n' '|')] "
  out=$(fr_run "$fr_s" fails-n 19 suite_finish)
  [ "$out|$(tail -n 20 "$fr_d/fails-n.all")" = "1|
$(fr_lines 1 17)
  … and 2 more failed, each on a FAIL line where it ran
test-gates: 1 passed, 19 failed, 0 skipped" ] || bad="$bad[$fr_s-of-19=$out|$(tail -n 2 "$fr_d/fails-n.all" | tr '\n' '|')] "
done
[ -z "$bad" ] && report "ending: the failed cases and the count fit in twenty lines, however many failed" ok \
  || report "ending: the failed cases and the count fit in twenty lines, however many failed" no "$bad"

# 491. #382 AC4 — a run where every case passes prints what it printed before, to the byte, on
#      stdout alone, and ends 0 with its $TMP removed.
fr_script passes <<'EOF'
printf '%s\n' "$TMP" > "$1"
report "one passes" ok
note_skip "two" "it could not run here"
report "three passes" ok
suite_finish
EOF
bad=""
for fr_s in $fr_shells; do
  out=$(fr_run "$fr_s" passes "$fr_d/passes.tmp")
  [ "$out|$(cat "$fr_d/passes.all")" = "0|  ok   one passes
  skip two — it could not run here
  ok   three passes

test-gates: 2 passed, 0 failed, 1 skipped" ] || bad="$bad[$fr_s=$out|$(tr '\n' '|' < "$fr_d/passes.all")] "
  [ "$(wc -l < "$fr_d/passes.all" | tr -d ' ')" = 5 ] || bad="$bad[$fr_s-lines=$(wc -l < "$fr_d/passes.all" | tr -d ' ')] "
  fr_gone "$fr_d/passes.tmp" || bad="$bad[$fr_s-its-TMP-is-left] "
done
[ -z "$bad" ] && report "ending: a run where every case passes prints what it printed before" ok \
  || report "ending: a run where every case passes prints what it printed before" no "$bad"

# 492. #382 AC3 — a run that ends before its count prints one ABORTED line last, which says how it
#      ended, how many cases it had reported and which was the last, on stdout like the count it
#      stands for, and ends non-zero: with the status the shell was leaving with, or 1 where that
#      was 0.
fr_script early <<'EOF'
printf '%s\n' "$TMP" > "$1"
[ "$2" = no-case ] || report "one passes" ok
case $2 in
  exit-0) exit 0 ;;
  exit-3|no-case) exit 3 ;;
  unbound) echo "$fr_never_set_382" ;;
  redirection) : > "$TMP/no-such-directory/file" ;;
esac
report "two passes" ok
[ "$2" = off-the-end ] || suite_finish
EOF
bad=""
for fr_s in $fr_shells; do
  for fr_m in exit-0 exit-3 no-case unbound redirection off-the-end; do
    out=$(fr_run "$fr_s" early "$fr_d/early.tmp" "$fr_m")
    case $fr_m in
      exit-0) fr_st=0; fr_rc=1; fr_n=1 ;;
      exit-3) fr_st=3; fr_rc=3; fr_n=1 ;;
      no-case) fr_st=3; fr_rc=3; fr_n=0 ;;
      off-the-end) fr_st=0; fr_rc=1; fr_n=2 ;;
      *) fr_st=$out; fr_rc=$out; fr_n=1; [ "$out" != 0 ] || fr_rc=non-zero ;;
    esac
    case $fr_n in 0) fr_last='no case was reported' ;; 1) fr_last='last case reported: one passes' ;; *) fr_last='last case reported: two passes' ;; esac
    [ "$out" = "$fr_rc" ] || bad="$bad[$fr_s-$fr_m-status=$out] "
    [ "$(tail -n 2 "$fr_d/early.all")" = "
test-gates: ABORTED with status $fr_st after $fr_n cases, 0 of them failed; $fr_last" ] || bad="$bad[$fr_s-$fr_m-last-line=$(sed -n '$p' "$fr_d/early.all")] "
    [ "$(grep -c ABORTED "$fr_d/early.all")" = 1 ] || bad="$bad[$fr_s-$fr_m-ABORTED-lines=$(grep -c ABORTED "$fr_d/early.all")] "
    ! grep -q 'passed, ' "$fr_d/early.all" || bad="$bad[$fr_s-$fr_m-a-count] "
    [ "$fr_m" != unbound ] || grep -q fr_never_set_382 "$fr_d/early.all" || bad="$bad[$fr_s-the-shell's-own-message] "
    [ "$fr_m" != exit-0 ] || [ "$(python3 -c "$fr_py" "$fr_s" "$fr_d/early.sh" "$fr_d/early.tmp" exit-0 2>/dev/null | sed -n '$p')" = "test-gates: ABORTED with status 0 after 1 cases, 0 of them failed; last case reported: one passes" ] \
      || bad="$bad[$fr_s-ABORTED-is-not-on-stdout] "
    fr_gone "$fr_d/early.tmp" || bad="$bad[$fr_s-$fr_m-its-TMP-is-left] "
  done
done
[ -z "$bad" ] && report "ending: a run that never reached its count says ABORTED, last, and ends non-zero" ok \
  || report "ending: a run that never reached its count says ABORTED, last, and ends non-zero" no "$bad"

# 493. #382 AC3 — an aborted run prints its failed cases again above the ABORTED line, however it
#      ended: 10 of them at most, and of 11 the first 9 and a line for the rest.
fr_script fails-early <<'EOF'
fx_382_in() { fixture fr_x fx_382_no_such_builder; echo "$fr_x"; }
i=0; while [ "$i" -lt "$1" ]; do i=$((i+1)); report "case $i" no "detail $i"; done
report "the last passes" ok
case $2 in
  exit-0) exit 0 ;;
  unbound) echo "$fr_never_set_382" ;;
  redirection) : > "$TMP/no-such-directory/file" ;;
  stopped) fr_v=$(fx_382_in); note_skip "two" "it could not run" ;;
esac
suite_finish
EOF
bad=""
for fr_s in $fr_shells; do
  for fr_m in 2:exit-0 2:unbound 2:redirection 2:stopped 10:exit-0 11:exit-0; do
    fr_n=${fr_m%:*}
    out=$(fr_run "$fr_s" fails-early "$fr_n" "${fr_m#*:}")
    case ${fr_m#*:} in exit-0) fr_st=0; fr_rc=1 ;; stopped) fr_st=1; fr_rc=1 ;; *) fr_st=$out; fr_rc=$out; [ "$out" != 0 ] || fr_rc=non-zero ;; esac
    case $fr_n in
      11) fr_k=12; fr_exp="$(fr_lines 1 9)
  … and 2 more failed, each on a FAIL line where it ran" ;;
      *) fr_k=$((fr_n + 2)); fr_exp=$(fr_lines 1 "$fr_n") ;;
    esac
    [ "$out|$(tail -n "$fr_k" "$fr_d/fails-early.all")" = "$fr_rc|
$fr_exp
test-gates: ABORTED with status $fr_st after $((fr_n + 1)) cases, $fr_n of them failed; last case reported: the last passes" ] \
      || bad="$bad[$fr_s-$fr_m=$out|$(tail -n 2 "$fr_d/fails-early.all" | tr '\n' '|')] "
    ! grep -q -e '  skip ' -e 'passed, ' "$fr_d/fails-early.all" || bad="$bad[$fr_s-$fr_m-it-went-on] "
  done
done
[ -z "$bad" ] && report "ending: an aborted run says which cases had failed, ten lines at most" ok \
  || report "ending: an aborted run says which cases had failed, ten lines at most" no "$bad"

# 494. #382 AC5 — once a fixture builder has stopped the run inside a $(…), the run reports nothing
#      more: no skip, no result, no fixture, no count. The builder's line, then the ABORTED line.
fr_script stopped <<'EOF'
fx_382_in() { fixture fr_x fx_382_no_such_builder; echo "$fr_x"; }
report "one passes" ok
fr_v=$(fx_382_in)
case $1 in
  skip) note_skip "two" "it could not run" ;;
  report) report "two passes" ok ;;
  fixture) fixture fr_y fx_382_another ;;
esac
suite_finish
EOF
bad=""
for fr_s in $fr_shells; do
  for fr_m in skip report fixture count; do
    out=$(fr_run "$fr_s" stopped "$fr_m")
    [ "$out" = 1 ] || bad="$bad[$fr_s-$fr_m-status=$out] "
    [ "$(grep -c '^test-gates: fixture builder fx_382_no_such_builder failed' "$fr_d/stopped.all")" = 1 ] || bad="$bad[$fr_s-$fr_m-the-builder's-line] "
    [ "$(tail -n 2 "$fr_d/stopped.all")" = "
test-gates: ABORTED with status 1 after 1 cases, 0 of them failed; last case reported: one passes" ] || bad="$bad[$fr_s-$fr_m-last-line=$(sed -n '$p' "$fr_d/stopped.all")] "
    ! grep -q -e '  skip ' -e 'two passes' -e fx_382_another -e 'passed, ' "$fr_d/stopped.all" || bad="$bad[$fr_s-$fr_m-it-went-on] "
  done
done
[ -z "$bad" ] && report "ending: a fixture stopped inside a substitution ends the run, with nothing after it but ABORTED" ok \
  || report "ending: a fixture stopped inside a substitution ends the run, with nothing after it but ABORTED" no "$bad"

# 495. #382 AC3 — HUP, INT and TERM, sent to the run and to the child it waits on, as a terminal
#      and the gate's deadline send them, each end it with the ABORTED line, which names the
#      signal, and with 128 and the signal's number; and one that arrives during the run's last
#      lines does not cut them short.
fr_script waits <<'EOF'
report "one passes" ok
echo $$ > "$1.pid"
sh -c 'echo $$ > "$1.kid"; exec sleep 20' _ "$1"
report "two passes" ok
suite_finish
EOF
fr_script again <<'EOF'
suite_list() { kill -s TERM $$; }
report "one passes" ok
exit 0
EOF
fr_signal() { # fr_signal <shell> <name> <signal> — the status of a run that was sent the signal, with the child it waited on
  rm -f "$fr_d/$2.pid" "$fr_d/$2.kid"
  ( i=0; while [ ! -s "$fr_d/$2.kid" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
    kill -s "$3" "$(cat "$fr_d/$2.pid")"; kill -s "$3" "$(cat "$fr_d/$2.kid")" ) >/dev/null 2>&1 &
  _fr_k=$!
  fr_run "$1" "$2" "$fr_d/$2"; wait "$_fr_k"
}
bad=""
for fr_s in $fr_shells; do
  for fr_m in HUP:129 INT:130 TERM:143; do
    out=$(fr_signal "$fr_s" waits "${fr_m%:*}")
    [ "$out" = "${fr_m#*:}" ] || bad="$bad[$fr_s-${fr_m%:*}-status=$out] "
    [ "$(tail -n 2 "$fr_d/waits.all")" = "
test-gates: ABORTED by ${fr_m%:*} after 1 cases, 0 of them failed; last case reported: one passes" ] || bad="$bad[$fr_s-${fr_m%:*}-last-line=$(sed -n '$p' "$fr_d/waits.all")] "
    ! grep -q -e 'two passes' -e 'passed, ' "$fr_d/waits.all" || bad="$bad[$fr_s-${fr_m%:*}-it-went-on] "
  done
  out=$(fr_run "$fr_s" again)
  [ "$out|$(sed -n '$p' "$fr_d/again.all")" = "1|test-gates: ABORTED with status 0 after 1 cases, 0 of them failed; last case reported: one passes" ] \
    || bad="$bad[$fr_s-a-TERM-in-its-last-lines=$out|$(sed -n '$p' "$fr_d/again.all")] "
done
[ -z "$bad" ] && report "ending: HUP, INT and TERM each end the run with an ABORTED line that names the signal" ok \
  || report "ending: HUP, INT and TERM each end the run with an ABORTED line that names the signal" no "$bad"

# 496. #382 AC3 — a stretch of the suite that listens for TERM itself gives it back through
#      `suite_signals` and never to its default, where a TERM would end the run with no line: a
#      TERM after the line a stretch ends with, as the suite's text has it, ends the run with its
#      ABORTED line. And the check that says so of every stretch finds one that does not, and
#      fails a text with no stretch.
fr_traps() { # fr_traps <file>... — each line that leaves HUP, INT or TERM away from suite_signals, then how many stretches gave them back
  awk '
    FNR == 1 { here = "" }
    here != "" { if ($0 == here) here = ""; next }
    /^[ \t]*#/ { next }
    /^trap .*(HUP|INT|TERM)/ {
      if ($2 == "-") print FILENAME ":" FNR ": puts a signal back to its default, where it ends the run with no line; say suite_signals"
      else if (!open) open = FNR
    }
    /^(.*; *)?suite_signals *(;.*)?$/ { if (open) { open = 0; back++ } }
    match($0, /<<-?[ \t]*[\047"\\]?[A-Za-z_][A-Za-z_0-9]*/) { here = substr($0, RSTART, RLENGTH); sub(/^<<-?[ \t]*[\047"\\]?/, "", here) }
    END { if (open) print FILENAME ":" open ": listens for a signal and never says suite_signals again"; print "stretches=" back + 0 }
  ' "$@"
}
bad=""
out=$( IFS='
'; set -f; fr_traps $SUITE_FILES )
case $out in stretches=[1-9]|stretches=[1-9][0-9]) ;; *) bad="$bad[the-suite: $out] " ;; esac
fr_end=$( IFS='
'; set -f; awk '/^trap .*_escaped.*TERM/ { on = 1; next } on && /^trap - / { print; exit }' $SUITE_FILES )
[ -n "$fr_end" ] || bad="$bad[the suite's text holds no stretch that listens for TERM] "
{ printf '%s\n' "trap 'fr_escaped=TERM' TERM; trap 'fr_escaped=USR1' USR1" "$fr_end"; cat <<'EOF'
report "one passes" ok
echo $$ > "$1.pid"
sh -c 'echo $$ > "$1.kid"; exec sleep 20' _ "$1"
report "two passes" ok
suite_finish
EOF
} | fr_script after-a-stretch
for fr_s in $fr_shells; do
  out=$(fr_signal "$fr_s" after-a-stretch TERM)
  [ "$out|$(sed -n '$p' "$fr_d/after-a-stretch.all")" = "143|test-gates: ABORTED by TERM after 1 cases, 0 of them failed; last case reported: one passes" ] \
    || bad="$bad[$fr_s-a-TERM-after-a-stretch=$out|$(sed -n '$p' "$fr_d/after-a-stretch.all")] "
done
fr_h='<''<'   # spelled apart, so that this case's own text holds no heredoc
printf '%s\n' "trap 'x=1' TERM" 'trap - TERM USR1' "trap 'y=1' TERM; trap 'y=1' USR1" 'trap - USR1; suite_signals' \
  "cat > f ${fr_h}'EOF'" "trap 'z=1' TERM" 'EOF' '# trap - TERM' "  trap 'w=1' TERM" 'trap - USR1' "trap 'v=1' INT" > "$fr_d/traps.sh"
out=$(fr_traps "$fr_d/traps.sh")
for fr_n in '2: puts a signal back' '11: listens for a signal'; do
  case "$out" in *"traps.sh:$fr_n"*) ;; *) bad="$bad[line-$fr_n-not-found] " ;; esac
done
for fr_n in 1 3 4 5 6 7 8 9 10; do
  case "$out" in *"traps.sh:$fr_n: "*) bad="$bad[line-$fr_n-found] " ;; esac
done
case "$out" in *"
stretches=1") ;; *) bad="$bad[stretches-counted=$(printf '%s\n' "$out" | sed -n '$p')] " ;; esac
[ "$(fr_traps /dev/null)" = "stretches=0" ] || bad="$bad[a-text-with-no-stretch=$(fr_traps /dev/null)] "
[ -z "$bad" ] && report "ending: no stretch of the suite leaves TERM at its default, and the check that says so can fail" ok \
  || report "ending: no stretch of the suite leaves TERM at its default, and the check that says so can fail" no "$bad"

suite_file_ran run-ending
