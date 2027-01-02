# --- the runner: it names every file, and every file runs to its last line (#383) -------------------
# The runner is the one place that can run fewer cases than the suite holds and still print a count,
# so each way to do that is a case here. `rn_tree` builds a suite the real runner runs: the runner,
# the real library, for every other name on its list a file that says it was sourced and holds its
# last line, and for every name on its list of Python files an empty one, which nothing runs.
# `rn_run` runs it as a process under the shell it is given, leaves stdout in <tree>/out and stderr
# in <tree>/err, and prints its status. $rn_a and $rn_b are the first two names after the library and
# $rn_z is the last. $rn_a reports one passing case in every tree, so a run that went on has something
# to count, and leaves the text the runner gave it to read in <tree>/text. Every file but the library
# adds its name to <tree>/ran as it is sourced, which `rn_run` empties first.
rn_shells=sh; ! command -v dash >/dev/null 2>&1 || rn_shells="sh dash"
rn_a=""; rn_b=""; rn_z=""
for rn_n in $SUITE_NAMES; do
  if [ "$rn_n" = lib ]; then :; elif [ -z "$rn_a" ]; then rn_a=$rn_n; elif [ -z "$rn_b" ]; then rn_b=$rn_n; fi
  rn_z=$rn_n
done
rn_p=""; for rn_n in $SUITE_PY; do if [ -z "$rn_p" ]; then rn_p=$rn_n; fi; done
rn_ran() { printf 'echo %s >> "$ROOT/ran"\n' "$1"; }                   # the line that says a file was sourced
rn_file() { rn_ran "$1"; printf 'suite_file_ran %s\n' "$1"; }           # a file that holds nothing else
rn_tree() { # rn_tree <directory>
  mkdir -p "$1/scripts/test-gates"
  cp "$ROOT/scripts/test-gates.sh" "$1/scripts/test-gates.sh"
  cp "$SUITE_DIR/lib.sh" "$1/scripts/test-gates/lib.sh"
  for rn_n in $SUITE_NAMES; do
    if [ "$rn_n" != lib ]; then rn_file "$rn_n" > "$1/scripts/test-gates/$rn_n.sh"; fi
  done
  for rn_n in $SUITE_PY; do : > "$1/scripts/test-gates/$rn_n.py"; done
  { rn_ran "$rn_a"; printf 'printf "%%s\\n" "$SUITE_FILES" > "$ROOT/text"\nreport "one passes" ok\nsuite_file_ran %s\n' "$rn_a"; } > "$1/scripts/test-gates/$rn_a.sh"
}
rn_run() { rm -f "$2/ran"; "$1" "$2/scripts/test-gates.sh" > "$2/out" 2> "$2/err"; echo $?; }
# rn_none <tree> <status> <file> <what> — the run stopped before any case: status 1, nothing on
# stdout, and that one line on stderr. Prints what it saw where that is not so.
rn_none() {
  [ "$2" = 1 ] && [ ! -s "$1/out" ] && [ "$(cat "$1/err")" = "test-gates: scripts/test-gates/$3 $4" ] \
    || printf 'status=%s|out=%s|err=%s' "$2" "$(head -c 120 "$1/out" | tr '\n' '|')" "$(head -c 240 "$1/err" | tr '\n' '|')"
}
rn_counted='^test-gates: [0-9][0-9]* passed'

bad=""
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-whole-$rn_s"; fixture_at rn_tree "$rn_t"
  rn_st=$(rn_run "$rn_s" "$rn_t")
  [ "$rn_st" = 0 ] || bad="$bad[$rn_s-status=$rn_st] "
  [ "$(cat "$rn_t/out")" = "  ok   one passes

test-gates: 1 passed, 0 failed, 0 skipped" ] || bad="$bad[$rn_s-stdout=$(head -c 200 "$rn_t/out" | tr '\n' '|')] "
  [ ! -s "$rn_t/err" ] || bad="$bad[$rn_s-stderr=$(head -c 200 "$rn_t/err" | tr '\n' '|')] "
done
[ -z "$bad" ] && report "runner: with every file in place and whole, the run reaches its count" ok \
  || report "runner: with every file in place and whole, the run reaches its count" no "$bad"

bad=""
rn_what="is named by the runner and is not a file it can read. No case ran."
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-named-$rn_s"; fixture_at rn_tree "$rn_t"; rn_f="$rn_t/scripts/test-gates/$rn_b.sh"
  mv "$rn_f" "$rn_t/kept"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-missing: $out] "
  mkdir "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-a-directory: $out] "
  rmdir "$rn_f"; mv "$rn_t/kept" "$rn_f"
  if [ "$(id -u)" -ne 0 ]; then
    chmod 000 "$rn_f"
    out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-unreadable: $out] "
    chmod 644 "$rn_f"
  fi
  rn_f="$rn_t/scripts/test-gates/$rn_p.py"
  mv "$rn_f" "$rn_t/kept"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_p.py" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-a-python-file-missing: $out] "
  mkdir "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_p.py" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-a-python-file-a-directory: $out] "
  rmdir "$rn_f"; mv "$rn_t/kept" "$rn_f"
  if [ "$(id -u)" -ne 0 ]; then
    chmod 000 "$rn_f"
    out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_p.py" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-a-python-file-unreadable: $out] "
    chmod 644 "$rn_f"
  fi
  mv "$rn_t/scripts/test-gates/lib.sh" "$rn_t/kept"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" lib.sh "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-the-library-missing: $out] "
  mv "$rn_t/kept" "$rn_t/scripts/test-gates/lib.sh"
  [ "$(rn_run "$rn_s" "$rn_t")" = 0 ] || bad="$bad[$rn_s-put-back: the tree no longer passes] "
done
[ "$(id -u)" -ne 0 ] || note_skip "runner/unreadable-file" "root reads a file whatever its mode says"
[ -z "$bad" ] && report "runner: a file it names that is missing, a directory or unreadable stops the run before any case" ok \
  || report "runner: a file it names that is missing, a directory or unreadable stops the run before any case" no "$bad"

bad=""
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-unnamed-$rn_s"; fixture_at rn_tree "$rn_t"
  printf 'report "a case nobody runs" ok\n' > "$rn_t/scripts/test-gates/zz-not-named.sh"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" zz-not-named.sh "is not named by the runner. No case ran."); [ -z "$out" ] || bad="$bad[$rn_s-not-named: $out] "
  mv "$rn_t/scripts/test-gates/zz-not-named.sh" "$rn_t/scripts/test-gates/zz-not-named.py"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" zz-not-named.py "is not named by the runner. No case ran."); [ -z "$out" ] || bad="$bad[$rn_s-a-python-file-not-named: $out] "
  mv "$rn_t/scripts/test-gates/zz-not-named.py" "$rn_t/scripts/test-gates/zz-not-named.txt"
  [ "$(rn_run "$rn_s" "$rn_t")" = 0 ] || bad="$bad[$rn_s-not-a-sh-file: $(head -c 200 "$rn_t/err" | tr '\n' '|')] "
done
[ -z "$bad" ] && report "runner: a *.sh file beside the others that it does not name stops the run before any case" ok \
  || report "runner: a *.sh file beside the others that it does not name stops the run before any case" no "$bad"

bad=""
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-last-line-$rn_s"; fixture_at rn_tree "$rn_t"; rn_f="$rn_t/scripts/test-gates/$rn_b.sh"
  rn_what="does not end with its last line, suite_file_ran $rn_b. No case ran."
  printf 'report "a case with no line after it" ok\n' > "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-no-last-line: $out] "
  : > "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-empty: $out] "
  printf 'suite_file_ran %s\n' "$rn_a" > "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-another-file's-line: $out] "
  printf 'suite_file_ran %s\nreport "a case after the last line" ok\n' "$rn_b" > "$rn_f"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" "$rn_b.sh" "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-a-line-after-it: $out] "
  rn_file "$rn_b" > "$rn_f"
  [ "$(rn_run "$rn_s" "$rn_t")" = 0 ] || bad="$bad[$rn_s-put-back: the tree no longer passes] "
done
[ -z "$bad" ] && report "runner: a file that does not end with its own last line stops the run before any case" ok \
  || report "runner: a file that does not end with its own last line stops the run before any case" no "$bad"

bad=""
rn_what="did not run to its last line. The suite stops here."
rn_aborted="  ok   one passes

test-gates: ABORTED with status 1 after 1 cases, 0 of them failed; last case reported: one passes"
# rn_cut <shell> <tree> <file> <what cut it short> — status 1, that file named on stderr and nothing else there, and
# stdout ending at the one case that ran before it: no case of a later file, and no count
rn_cut() {
  rn_st=$(rn_run "$1" "$2")
  [ "$rn_st" = 1 ] || bad="$bad[$1-$4-status=$rn_st] "
  [ "$(cat "$2/err")" = "test-gates: scripts/test-gates/$3.sh $rn_what" ] || bad="$bad[$1-$4-stderr=$(head -c 240 "$2/err" | tr '\n' '|')] "
  [ "$(cat "$2/out")" = "$rn_aborted" ] || bad="$bad[$1-$4-stdout=$(head -c 240 "$2/out" | tr '\n' '|')] "
}
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-cut-short-$rn_s"; fixture_at rn_tree "$rn_t"; rn_f="$rn_t/scripts/test-gates/$rn_b.sh"; rn_l="$rn_t/scripts/test-gates/$rn_z.sh"
  for rn_w in 'return 0' continue break "suite_file_ran $rn_a; return 0"; do
    { printf '%s\nreport "a case after it in the file" ok\n' "$rn_w"; rn_file "$rn_b"; } > "$rn_f"
    { printf 'report "a case in a later file" ok\n'; rn_file "$rn_z"; } > "$rn_l"
    rn_cut "$rn_s" "$rn_t" "$rn_b" "$rn_w"
    rn_file "$rn_b" > "$rn_f"
    { printf '%s\nreport "a case after it in the file" ok\n' "$rn_w"; rn_file "$rn_z"; } > "$rn_l"
    rn_cut "$rn_s" "$rn_t" "$rn_z" "$rn_w-in-the-last-file"
  done
  rn_file "$rn_z" > "$rn_l"
  { printf 'report "a case before a syntax error" ok\nif then\n'; rn_file "$rn_b"; } > "$rn_f"
  rn_st=$(rn_run "$rn_s" "$rn_t")
  case $rn_st in 0|'') bad="$bad[$rn_s-syntax-status=$rn_st] " ;; esac
  ! grep -q "$rn_counted" "$rn_t/out" || bad="$bad[$rn_s-syntax: a count was printed] "
  case $(sed -n '$p' "$rn_t/out") in "test-gates: ABORTED with status "*) ;; *) bad="$bad[$rn_s-syntax-last-line=$(sed -n '$p' "$rn_t/out")] " ;; esac
  grep -q "scripts/test-gates/$rn_b.sh" "$rn_t/err" || bad="$bad[$rn_s-syntax: stderr does not name the file: $(head -c 240 "$rn_t/err" | tr '\n' '|')] "
  rn_file "$rn_b" > "$rn_f"
  { printf 'return 0\n'; cat "$SUITE_DIR/lib.sh"; } > "$rn_t/scripts/test-gates/lib.sh"
  out=$(rn_none "$rn_t" "$(rn_run "$rn_s" "$rn_t")" lib.sh "$rn_what"); [ -z "$out" ] || bad="$bad[$rn_s-the-library-cut-short: $out] "
  cp "$SUITE_DIR/lib.sh" "$rn_t/scripts/test-gates/lib.sh"
  [ "$(rn_run "$rn_s" "$rn_t")" = 0 ] || bad="$bad[$rn_s-put-back: the tree no longer passes] "
done
[ -z "$bad" ] && report "runner: a file that does not run to its last line stops the run, and no count is printed" ok \
  || report "runner: a file that does not run to its last line stops the run, and no count is printed" no "$bad"

bad=""
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-text-$rn_s"; fixture_at rn_tree "$rn_t"
  rn_want="$rn_t/scripts/test-gates.sh"
  for rn_n in $SUITE_NAMES; do rn_want="$rn_want
$rn_t/scripts/test-gates/$rn_n.sh"; done
  rn_st=$(rn_run "$rn_s" "$rn_t")
  [ "$rn_st" = 0 ] || bad="$bad[$rn_s-status=$rn_st] "
  [ "$(cat "$rn_t/text" 2>/dev/null)" = "$rn_want" ] || bad="$bad[$rn_s: $(grep -c '' "$rn_t/text" 2>/dev/null) lines, the first $(sed -n 1p "$rn_t/text" 2>/dev/null), the last $(sed -n '$p' "$rn_t/text" 2>/dev/null)] "
done
[ -z "$bad" ] && report "runner: the text it gives a case to read is itself and every file it names, in the order they run" ok \
  || report "runner: the text it gives a case to read is itself and every file it names, in the order they run" no "$bad"

bad=""
for rn_s in $rn_shells; do
  rn_t="$TMP/rn-order-$rn_s"; fixture_at rn_tree "$rn_t"
  rn_want=""
  for rn_n in $SUITE_NAMES; do if [ "$rn_n" != lib ]; then rn_want="$rn_want$rn_n
"; fi; done
  rn_st=$(rn_run "$rn_s" "$rn_t")
  [ "$rn_st" = 0 ] || bad="$bad[$rn_s-status=$rn_st] "
  [ "$(cat "$rn_t/ran" 2>/dev/null)" = "${rn_want%?}" ] || bad="$bad[$rn_s: $(grep -c '' "$rn_t/ran" 2>/dev/null) files sourced, the first $(sed -n 1p "$rn_t/ran" 2>/dev/null), the last $(sed -n '$p' "$rn_t/ran" 2>/dev/null)] "
done
[ -z "$bad" ] && report "runner: every file on its list is sourced once, in the order of the list" ok \
  || report "runner: every file on its list is sourced once, in the order of the list" no "$bad"
suite_file_ran runner
