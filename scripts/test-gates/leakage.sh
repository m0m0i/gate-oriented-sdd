# --- guards: scripts/check-leakage.sh ---------------------------------------
#
# 155. "Scanned nothing" and "found nothing" are not the same sentence.
#
# This guard had no case of any kind, in a suite of a hundred and fifty-four. AGENTS.md calls
# it the one that matters most — the extraction from a private polyrepo is clean-room and this
# is the backstop — and it printed `check-leakage: clean` over a work-set of zero files, and
# over a file it was handed and could not open, because all three scans discard stderr. Its
# own files() comment calls the first of those "the worst possible failure mode for a guard"
# and then does not check for it. #39.

leak_repo() {  # $1 = name. A git repo holding only the guard's own copy, which the guard scans
               # like any other file: a work-set of one, before a case adds to it (#357).
               # The hook scripts sit beside it under an exclude entry and their shims are in
               # place, so the working-tree scan finds this clone's hooks installed and the
               # work-set is still one file. A fixture's later commits take --no-verify: they
               # build a state, and the hooks' own cases are the ones under hook_repo (#360).
               #
               # `lkg-`, not `lk-`: $TMP is ONE flat namespace shared by every fixture here, and
               # lock_repo already owns lk-*. The first draft of this case reused lk-empty, got
               # that fixture's three files, and reported clean — a case failing for a reason
               # that has nothing to do with its subject, which is #124's whole class.
  r="$TMP/$1"; mkdir -p "$r/scripts/git-hooks"
  cp "$ROOT/scripts/check-leakage.sh" "$r/scripts/"
  cp "$ROOT"/scripts/git-hooks/*.sh "$r/scripts/git-hooks/"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t \
    && mkdir -p .git/info .git/hooks && printf 'scripts/git-hooks/\n' >> .git/info/exclude \
    && git add -A && git commit -qm init ) >/dev/null 2>&1
  for lk_h in "$r"/scripts/git-hooks/*.sh; do
    lk_h=${lk_h##*/}; lk_h=${lk_h%.sh}
    if [ "$lk_h" != shim ]; then cp "$r/scripts/git-hooks/shim.sh" "$r/.git/hooks/$lk_h"; chmod +x "$r/.git/hooks/$lk_h"; fi
  done
  echo "$r"
}
# Every run gets a synthetic pattern file and a HOME under $TMP, so no case reads the list of
# the machine it runs on. `zq_` marks every synthetic pattern: no path mktemp makes holds it (#357).
LKG_PAT="$TMP/lkg-patterns"; mkdir -p "$TMP/lkg-home"
printf '%s\n' '# a synthetic list' '' '[fail]' 'Zq_Exact' '[fail ignore-case]' 'zq_fold' \
  '[warn ignore-case]' 'zq_warn' > "$LKG_PAT"
run_leak() {  # $1 = repo; $2 = the pattern file, `-` to name none; $3 = HOME; $4 = XDG_CONFIG_HOME;
              # then the guard's own arguments, before which $2 to $4 may be given empty.
              # Standard input is the file $LK_IN names, else empty: never the suite's own. The
              # guard is the repo's copy, or the one $LK_GUARD names (#360).
  ( cd "$1" || exit
    unset GATE_SDD_LEAKAGE_PATTERNS XDG_CONFIG_HOME
    HOME=${3:-$TMP/lkg-home}; export HOME
    [ "${2:-$LKG_PAT}" = - ] || { GATE_SDD_LEAKAGE_PATTERNS=${2:-$LKG_PAT}; export GATE_SDD_LEAKAGE_PATTERNS; }
    [ -z "${4:-}" ] || { XDG_CONFIG_HOME=$4; export XDG_CONFIG_HOME; }
    if [ "$#" -gt 4 ]; then shift 4; else set --; fi
    sh "${LK_GUARD:-scripts/check-leakage.sh}" "$@" <"${LK_IN:-/dev/null}" >"$TMP/lkout" 2>"$TMP/lkerr"; printf '%s' "$?" )
}

# An empty work-set takes the guard's copy out of it: untracked, and ignored (#357).
fixture r leak_repo lkg-empty
( cd "$r" && git rm -q --cached scripts/check-leakage.sh && mkdir -p .git/info \
  && printf 'scripts/\n' >> .git/info/exclude ) >/dev/null 2>&1
out=$(run_leak "$r")
[ "$out" = "1" ] && grep -q 'work-set is empty' "$TMP/lkerr" && c0=ok || c0=no
case "$(cat "$TMP/lkout")" in *clean*) c1=no ;; *) c1=ok ;; esac

# The control, and the half that stops the fix from being "fail whenever it saw nothing":
# readable files, nothing private, clean and green — and now saying how many it read.
fixture r leak_repo lkg-clean; printf 'nothing to see\n' > "$r/note.md"
out=$(run_leak "$r")
[ "$out" = "0" ] && c2=ok || c2=no
case "$(cat "$TMP/lkout")" in *"2 file(s) scanned"*) c3=ok ;; *) c3=no ;; esac

# A file in the work-set it cannot open: `xargs grep … 2>/dev/null` swallowed the
# "Permission denied" and the scan went round it in silence.
fixture r leak_repo lkg-unread; printf 'nothing to see\n' > "$r/note.md"
chmod 000 "$r/note.md" 2>/dev/null
if cat "$r/note.md" >/dev/null 2>&1; then
  chmod 644 "$r/note.md" 2>/dev/null
  c4=ok; c5=ok
  note_skip "leakage/unreadable-file" "permissions not enforced here (running as root?)"
else
  out=$(run_leak "$r")
  chmod 644 "$r/note.md" 2>/dev/null
  [ "$out" = "1" ] && c4=ok || c4=no
  case "$(cat "$TMP/lkerr")" in *"note.md"*) c5=ok ;; *) c5=no ;; esac
fi

# And it still catches what it exists for. Assembled at run time rather than written out: this
# file is in the work-set of every real run, so a pattern spelled literally here would make the
# guard fire on the suite that tests it. `ADR-%s` does not match \bADR-[0-9]{4} — prefix and
# digits only meet inside the fixture.
fixture r leak_repo lkg-hit; printf 'see ADR-%s for the rationale\n' 0001 > "$r/doc.md"
out=$(run_leak "$r")
[ "$out" = "1" ] && c6=ok || c6=no
grep -Fxq -e 'LEAK [public] doc.md line(s): 1' "$TMP/lkerr" && c7=ok || c7=no

# A path git C-quotes, and a path holding a space. `core.quotePath` defaults to TRUE, so one
# byte above 0x80 arrives as the literal `"caf\303\251.md"` — a string `[ -r ]` cannot open,
# so the readability check declares a perfectly readable file unreadable and blocks the turn.
# check-leakage.sh is the FIRST entry on the `- Validators:` line, so that is every turn in
# this repository stopped on a wrong diagnosis, which check-steering-anchors.sh's own header
# calls the way a guard gets removed. The space is the mirror: it arrives bare, is counted,
# and is then split by xargs into two paths matching nothing — `clean — N file(s) scanned`
# printed over N-1 files actually read, which is AC4's promise broken by AC4's own fix.
odd=$(printf 'caf\303\251')     # UTF-8 e-acute; constructed so this file stays ASCII
fixture r leak_repo lkg-odd-names
printf 'nothing to see\n' > "$r/$odd.md"
printf 'nothing to see\n' > "$r/my file.md"
out=$(run_leak "$r")
[ "$out" = "0" ] && c8=ok || c8=no
case "$(cat "$TMP/lkout")" in *"3 file(s) scanned"*) c9=ok ;; *) c9=no ;; esac

# Counted is not scanned. Plant a real hit in each odd path: if either is only counted, the
# guard stays green and the count keeps saying it read them.
fixture r leak_repo lkg-odd-hit; printf 'see ADR-%s\n' 0001 > "$r/my file.md"
out=$(run_leak "$r"); [ "$out" = "1" ] && c10=ok || c10=no
fixture r leak_repo lkg-odd-hit2; printf 'see ADR-%s\n' 0001 > "$r/$odd.md"
out=$(run_leak "$r"); [ "$out" = "1" ] && c11=ok || c11=no

# A path beginning with `-`. git does not C-quote it, so it passes every test above, is
# counted, and then reaches grep as an OPTION because the file list follows the pattern with
# nothing ending option parsing — never read, while the count says it was. The spaced path
# wearing one more shape, and here it hides a real hit. Review round 2.
# RED-CAPABLE by restoring scripts/check-leakage.sh as at 912b6ba: this half goes red there
# — BSD getopt_long permutes, so `grep -HnE PAT -dash.md` parses `-d ash.md` and the planted
# hit is never seen — while the rest of the suite stays green.
fixture r leak_repo lkg-dash; printf 'see ADR-%s\n' 0001 > "$r/-dash.md"
out=$(run_leak "$r"); [ "$out" = "1" ] && c12=ok || c12=no

# A tracked path that is not on disk. `--cached` lists INDEX entries and filters on neither
# existence nor skip-worktree, so a plain `rm` before the deletion is staged — or a sparse
# checkout — reached `[ -r ]`, false for a file that is not there, and this guard blocked the
# turn saying "fix the permissions" about it. Absent and unreadable are different states: this
# issue's own subject, one level down inside its own fix. It is a count, never a failure.
# RED-CAPABLE at the same commit: all three halves go red there, the rest stays green.
fixture r leak_repo lkg-deleted
printf 'nothing to see\n' > "$r/note.md"; printf 'nothing to see\n' > "$r/keep.md"
( cd "$r" && git add -A && git commit -q --no-verify -m two ) >/dev/null 2>&1
rm "$r/note.md"
out=$(run_leak "$r")
[ "$out" = "0" ] && c13=ok || c13=no
case "$(cat "$TMP/lkout")" in *"not in the working tree"*) c14=ok ;; *) c14=no ;; esac
case "$(cat "$TMP/lkout")" in *"2 file(s) scanned"*) c15=ok ;; *) c15=no ;; esac

# A tracked file under a directory the process cannot SEARCH. `[ -e ]` is stat(), which
# returns EACCES through an unsearchable prefix, and `test` reports that as false — so the
# `absent` arm added in review round 2 counted a file that IS in the working tree as one that
# is not, and a planted hit went from caught to `clean` on exit 0. A fail-open in the
# clean-room backstop, introduced by the fix for the previous fail-open, three rounds running.
# The mechanism was already written down twice on this branch: case 153, and #195. The nested
# half matters separately — testing only the immediate parent misses `a/b/c.md` under a
# mode-000 `a/`, because `[ -d a/b ]` cannot be answered either. Review round 3.
# RED-CAPABLE at 6605fd3: all three halves go red there, the rest of the suite stays green.
fixture r leak_repo lkg-unsearchable; mkdir -p "$r/sub/deep"
printf 'see ADR-%s\n' 0001 > "$r/sub/secret.md"
printf 'see ADR-%s\n' 0001 > "$r/sub/deep/deeper.md"
printf 'nothing to see\n' > "$r/keep.md"
( cd "$r" && git add -A && git commit -q --no-verify -m two ) >/dev/null 2>&1
chmod 000 "$r/sub" 2>/dev/null
if cat "$r/sub/secret.md" >/dev/null 2>&1; then
  chmod 755 "$r/sub" 2>/dev/null
  c16=ok; c17=ok; c18=ok
  note_skip "leakage/unsearchable-dir" "permissions not enforced here (running as root?)"
else
  out=$(run_leak "$r")
  chmod 755 "$r/sub" 2>/dev/null
  [ "$out" = "1" ] && c16=ok || c16=no
  case "$(cat "$TMP/lkerr")" in *"sub/secret.md"*) c17=ok ;; *) c17=no ;; esac
  case "$(cat "$TMP/lkerr")" in *"sub/deep/deeper.md"*) c18=ok ;; *) c18=no ;; esac
fi

# A path git C-quotes, which is the state the `unscannable` arm exists for — and that arm has
# been DEAD since the `[ -e ]` test was put in front of it: the quoted form is not a path, so
# `[ -e ]` is false, the ancestor walk finds nothing to blame, and the entry is counted as
# absent on exit 0. A planted hit is caught at 912b6ba and missed at 7d56992. The arm was
# added in round 1, disabled in round 2 and preserved through round 3 with no case exercising
# it, which is why nothing said so: deleting it outright left the suite green. Review round 4,
# and the fourth consecutive round in which a fix to this file disabled the fix before it.
# RED-CAPABLE at 7d56992: both halves go red there, the rest of the suite stays green.
fixture r leak_repo lkg-quoted; printf 'see ADR-%s\n' 0001 > "$r/\"q\".md"
printf 'nothing to see\n' > "$r/keep.md"
( cd "$r" && git add -A && git commit -q --no-verify -m two ) >/dev/null 2>&1
out=$(run_leak "$r")
[ "$out" = "1" ] && c19=ok || c19=no
case "$(cat "$TMP/lkerr")" in *"cannot be handed to grep"*) c20=ok ;; *) c20=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14$c15$c16$c17$c18$c19$c20" = "okokokokokokokokokokokokokokokokokokokokok" ] \
  && report "check-leakage counts what it scanned, and fails on nothing or unreadable" ok \
  || report "check-leakage counts what it scanned, and fails on nothing or unreadable" no \
     "empty-exit=$c0 empty-not-clean=$c1 ctl-exit=$c2 ctl-count=$c3 unread-exit=$c4 unread-named=$c5 hit-exit=$c6 hit-msg=$c7 odd-exit=$c8 odd-count=$c9 space-hit=$c10 utf8-hit=$c11 dash-hit=$c12 del-exit=$c13 del-noted=$c14 del-count=$c15 unsearch=$c16/$c17/$c18 quoted=$c19/$c20"

# 421. #357 AC2 — a pattern file that is missing or cannot be used is not a pass. Each fault exits
#      1 over a tree with nothing in it to find, names itself and the file the guard looked in,
#      and prints no pattern: the report reaches a public CI log.
lk_fault() {  # $1 = fixture, $2 = pattern file, $3 = the fault's words, $4 = where in the file, if
              # the fault has a place. Prints ok, or what is wrong.
  fixture r leak_repo "$1"; printf 'nothing to see\n' > "$r/note.md"
  out=$(run_leak "$r" "$2"); all=$(cat "$TMP/lkout" "$TMP/lkerr")
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *"$3"*) ;; *) printf 'fault not named'; return ;; esac
  case "$all" in *"${4:-}"*) ;; *) printf 'place not named'; return ;; esac
  case "$all" in *"$2"*) ;; *) printf 'file not named'; return ;; esac
  case "$all" in *zq_*) printf 'a pattern is printed'; return ;; esac
  printf ok
}

f0=$(lk_fault lkg-f-absent "$TMP/lkg-p-absent" 'no such file')

p="$TMP/lkg-p-unreadable"; cp "$LKG_PAT" "$p"; chmod 000 "$p" 2>/dev/null
if cat "$p" >/dev/null 2>&1; then
  f1=ok
  note_skip "leakage/unreadable-patterns" "permissions not enforced here (running as root?)"
else
  f1=$(lk_fault lkg-f-unreadable "$p" 'cannot be read')
fi
chmod 644 "$p" 2>/dev/null

# No fail pattern: a section with nothing under it, and a list that only warns.
p="$TMP/lkg-p-nofail"; printf '%s\n' '[fail]' '# nothing under it' '' '[warn ignore-case]' 'zq_warn' > "$p"
f2=$(lk_fault lkg-f-nofail "$p" 'no fail pattern')

p="$TMP/lkg-p-orphan"; printf '%s\n' '# a comment' 'zq_orphan' '[fail]' 'zq_kept' > "$p"
f3=$(lk_fault lkg-f-orphan "$p" 'outside any section' 'line(s) 2')

# An invalid expression is a fault in whichever section holds it, the warning one included.
f4=""; lk_n=0
for s in 'fail' 'fail ignore-case' 'warn ignore-case'; do
  lk_n=$((lk_n + 1)); p="$TMP/lkg-p-invalid-$lk_n"
  printf '%s\n' '[fail]' 'zq_kept' "[$s]" 'zq_fine' 'zq_(open' > "$p"
  f4="$f4$(lk_fault "lkg-f-invalid-$lk_n" "$p" 'invalid expression' "[$s], line(s) 5")"
done

[ "$f0$f1$f2$f3$f4" = "okokokokokokok" ] \
  && report "check-leakage fails without a usable pattern file, and prints no pattern" ok \
  || report "check-leakage fails without a usable pattern file, and prints no pattern" no \
     "absent=$f0 unreadable=$f1 no-fail=$f2 orphan=$f3 invalid=$f4"

# 422. #357 AC1 — the file's three sections are a fail, a fail ignoring case and a warning ignoring
#      case. The file is the one GATE_SDD_LEAKAGE_PATTERNS names, else the one under
#      XDG_CONFIG_HOME, else the one under HOME's .config.
lk_plant() {  # $1 = fixture, $2 = the text planted, then run_leak's $2, $3 and $4. Prints the exit
              # status, with `+leak` after it when a line of the report starts with LEAK.
  fixture r leak_repo "$1"; printf 'a line holding %s here\n' "$2" > "$r/note.md"
  shift 2; out=$(run_leak "$r" "$@")
  grep -q '^LEAK' "$TMP/lkerr" && out="$out+leak"
  printf '%s' "$out"
}

s0=$(lk_plant lkg-s-exact Zq_Exact)
s1=$(lk_plant lkg-s-exact-case zq_exact)
s2=$(lk_plant lkg-s-fold ZQ_Fold)
s3=$(lk_plant lkg-s-warn ZQ_Warn)
case "$(cat "$TMP/lkerr")" in *WARNING*) s3="$s3+warning" ;; esac
case "$(cat "$TMP/lkout")" in *clean*) s3="$s3+clean" ;; esac

# A list written by another tool still loads: CRLF line ends, and a last line with no newline.
p="$TMP/lkg-p-crlf"; printf '[fail]\r\nzq_crlf\r\n' > "$p"
s4=$(lk_plant lkg-s-crlf zq_crlf "$p")
p="$TMP/lkg-p-noeol"; printf '[fail]\nzq_noeol' > "$p"
s5=$(lk_plant lkg-s-noeol zq_noeol "$p")

h="$TMP/lkg-home-own"; mkdir -p "$h/.config/gate-sdd"
printf '%s\n' '[fail]' 'zq_home' > "$h/.config/gate-sdd/leakage-patterns"
x="$TMP/lkg-xdg"; mkdir -p "$x/gate-sdd"
printf '%s\n' '[fail]' 'zq_xdg' > "$x/gate-sdd/leakage-patterns"
d0=$(lk_plant lkg-d-home zq_home - "$h")
d1=$(lk_plant lkg-d-home-other zq_xdg - "$h")
case "$(cat "$TMP/lkout")" in *clean*) d1="$d1+clean" ;; esac
d2=$(lk_plant lkg-d-xdg zq_xdg - "$h" "$x")
d3=$(lk_plant lkg-d-xdg-first zq_home - "$h" "$x")
d4=$(lk_plant lkg-d-named-first zq_xdg "$LKG_PAT" "$h" "$x")
# And a HOME with no file under it is the absent fault, at the default path.
d5=$(lk_plant lkg-d-none zq_home - "$TMP/lkg-home")
case "$(cat "$TMP/lkerr")" in *"$TMP/lkg-home/.config/gate-sdd/leakage-patterns"*) d5="$d5+named" ;; esac

[ "$s0 $s1 $s2 $s3 $s4 $s5" = "1+leak 0 1+leak 0+warning+clean 1+leak 1+leak" ] \
  && [ "$d0 $d1 $d2 $d3 $d4 $d5" = "1+leak 0+clean 1+leak 0 0 1+named" ] \
  && report "check-leakage loads its three sections from the named file, else XDG_CONFIG_HOME, else HOME" ok \
  || report "check-leakage loads its three sections from the named file, else XDG_CONFIG_HOME, else HOME" no \
     "exact=$s0 exact-other-case=$s1 fold=$s2 warn=$s3 crlf=$s4 no-eol=$s5 home=$d0 home-other=$d1 xdg=$d2 xdg-first=$d3 named-first=$d4 no-file=$d5"

# 423. #357 AC3, AC4 — a hit in a file's contents is reported as its tier, the file and the line
#      numbers. The report reaches a public CI log, so neither stream holds the text that matched
#      or the pattern, and it says the text is withheld. A warning does not change the status.
LKG_ID=$(printf 'ADR-%s' 0001)   # the public tier's hit, assembled here as in case 155
lk_report() {  # $1 = the exit status wanted, then each line the report must hold. Reads the last
               # run_leak, whose status is $out. Prints ok, or what is wrong.
  [ "$out" = "$1" ] || { printf 'exit=%s' "$out"; return; }
  shift
  for want in "$@"; do
    grep -Fxq -e "$want" "$TMP/lkerr" || { printf 'no line <%s>' "$want"; return; }
  done
  [ "$(grep -cE '^(LEAK|WARNING) ' "$TMP/lkerr")" = "$#" ] || { printf 'other report lines'; return; }
  grep -q 'withheld on purpose' "$TMP/lkerr" || { printf 'not said to be withheld'; return; }
  # Read as bytes: in a UTF-8 locale BSD grep matches nothing on a line that is not UTF-8.
  cat "$TMP/lkout" "$TMP/lkerr" | LC_ALL=C grep -qai -e 'zq_' -e "$LKG_ID" && { printf 'the matched text is printed'; return; }
  printf ok
}

fixture r leak_repo lkg-r-fail
printf '%s\n' 'a clean line' 'a line holding Zq_Exact here' 'clean again' 'Zq_Exact and Zq_Exact' > "$r/note.md"
out=$(run_leak "$r"); r0=$(lk_report 1 'LEAK [fail] note.md line(s): 2 4')

fixture r leak_repo lkg-r-fold
printf '%s\n' 'clean' 'clean' 'a line holding ZQ_Fold here' > "$r/note.md"
out=$(run_leak "$r"); r1=$(lk_report 1 'LEAK [fail ignore-case] note.md line(s): 3')

fixture r leak_repo lkg-r-public; printf 'see %s for the rationale\n' "$LKG_ID" > "$r/doc.md"
out=$(run_leak "$r"); r2=$(lk_report 1 'LEAK [public] doc.md line(s): 1')

fixture r leak_repo lkg-r-warn; printf '%s\n' 'a line holding ZQ_Warn here' 'clean' > "$r/note.md"
out=$(run_leak "$r"); r3=$(lk_report 0 'WARNING [warn ignore-case] note.md line(s): 1')
case "$(cat "$TMP/lkout")" in *"2 file(s) scanned, private patterns loaded"*) r3="$r3+clean" ;; esac

# Every tier in one run, in a path with a space, a path beginning with `-`, and a file grep
# calls binary: the second read for the line numbers is handed the same odd paths.
fixture r leak_repo lkg-r-all
printf '%s\n' 'clean' 'Zq_Exact' > "$r/my file.md"
printf '%s\n' 'zq_FOLD' > "$r/-dash.md"
printf '%s\n' 'clean' 'clean' 'zq_warn' "$LKG_ID" > "$r/both.md"
printf 'clean\n\000 Zq_Exact\n' > "$r/blob.bin"
out=$(run_leak "$r")
r4=$(lk_report 1 'LEAK [fail] my file.md line(s): 2' 'LEAK [fail ignore-case] -dash.md line(s): 1' \
  'WARNING [warn ignore-case] both.md line(s): 3' 'LEAK [public] both.md line(s): 4' \
  'LEAK [fail] blob.bin line(s): 2')

# The control: no hit says nothing on stderr, and the clean line says the private patterns ran.
fixture r leak_repo lkg-r-clean; printf 'nothing to see\n' > "$r/note.md"
out=$(run_leak "$r")
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -q '2 file(s) scanned, private patterns loaded' "$TMP/lkout" && r5=ok || r5=no

# A line that is not UTF-8 is matched as bytes whatever the locale: in a UTF-8 locale BSD grep
# matches nothing after such a byte, which reads as no hit. Both locale names are run, since a
# machine has one or the other, and a name it does not have is the C locale. The byte is built
# here so this file stays ASCII (#357).
fixture r leak_repo lkg-r-bytes; printf 'clean\na \351 Zq_Exact here\n' > "$r/latin.md"
r6=""
for lk_locale in C.UTF-8 en_US.UTF-8; do
  out=$(LC_ALL=$lk_locale; export LC_ALL; run_leak "$r")
  r6="$r6$(lk_report 1 'LEAK [fail] latin.md line(s): 2')"
done

# Every tier after such a byte, in one run. A file's lines found as text and as bytes are one
# list in number order: lines 1, 10 and 11 are found both ways and named once, line 3 as bytes.
fixture r leak_repo lkg-r-bytes-all
{ printf 'Zq_Exact\nclean\n\351 Zq_Exact\n'; printf '%s\n' clean clean clean clean clean clean
  printf 'Zq_Exact \351\nZq_Exact\n'; } > "$r/mixed.md"
printf '\351 ZQ_Fold\n' > "$r/fold.md"
printf 'clean\n\351 zq_WARN\n' > "$r/warn.md"
printf '\351 see %s\n' "$LKG_ID" > "$r/doc.md"
r7=""
for lk_locale in C.UTF-8 en_US.UTF-8; do
  out=$(LC_ALL=$lk_locale; export LC_ALL; run_leak "$r")
  r7="$r7$(lk_report 1 'LEAK [fail] mixed.md line(s): 1 3 10 11' 'LEAK [fail ignore-case] fold.md line(s): 1' \
    'WARNING [warn ignore-case] warn.md line(s): 2' 'LEAK [public] doc.md line(s): 1')"
done

[ "$r0 $r1 $r2 $r3 $r4 $r5 $r6 $r7" = "ok ok ok ok+clean ok ok okok okok" ] \
  && report "check-leakage reports a tier, a file and line numbers, and never the text that matched" ok \
  || report "check-leakage reports a tier, a file and line numbers, and never the text that matched" no \
     "fail=$r0 fold=$r1 public=$r2 warn=$r3 all=$r4 clean=$r5 not-utf8=$r6 not-utf8-all=$r7"

# 424. #357 AC3 — a path that matches is reported by its position in the listing and never by
#      name, because the name is the text. A hit inside such a file is located by that position
#      too. Every file is committed, so the listing is the index in its sorted order.
lk_commit() { ( cd "$1" && git add -A && git commit -q --no-verify -m two ) >/dev/null 2>&1; }

fixture r leak_repo lkg-n-fail; mkdir -p "$r/sub"
for f in Zq_Exact.txt a.md b.md sub/a-Zq_Exact-b.md; do printf 'nothing to see\n' > "$r/$f"; done
lk_commit "$r"
out=$(run_leak "$r"); n0=$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1 5')
case "$(cat "$TMP/lkout" "$TMP/lkerr")" in *sub/*) n0="$n0+named" ;; esac
grep -q 'git ls-files --cached --others --exclude-standard' "$TMP/lkerr" || n0="$n0+no-listing-command"

fixture r leak_repo lkg-n-warn; printf 'nothing to see\n' > "$r/ZQ_Warn.md"
lk_commit "$r"
out=$(run_leak "$r"); n1=$(lk_report 0 'WARNING [warn ignore-case] path number(s) in the listing: 1')

fixture r leak_repo lkg-n-both; printf '%s\n' 'clean' 'a line holding ZQ_Warn here' > "$r/a-zq_FOLD.md"
lk_commit "$r"
out=$(run_leak "$r")
n2=$(lk_report 1 'LEAK [fail ignore-case] path number(s) in the listing: 1' \
  'WARNING [warn ignore-case] path number 1 in the listing, line(s): 2')

# An index entry with no working-tree file still has a name, and the name is still in the index.
fixture r leak_repo lkg-n-absent
printf 'nothing to see\n' > "$r/Zq_Exact.md"; printf 'nothing to see\n' > "$r/keep.md"
lk_commit "$r"; rm "$r/Zq_Exact.md"
out=$(run_leak "$r"); n3=$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1')

# A name that is not UTF-8 is matched as bytes whatever the locale. In a UTF-8 locale BSD grep
# matches no expression against such a line, and GNU grep matches it and prints a sentence on
# stderr in its place: either way the path read as no hit. Both locale names are run, since a
# machine has one or the other, and a name it does not have is the C locale. The entry is made
# in the index, because a filesystem may refuse the name, and the byte is built here so this
# file stays ASCII.
lk_bytes=$(printf 'a-\351-Zq_Exact.md')
fixture r leak_repo lkg-n-bytes
( cd "$r" && git update-index --add --cacheinfo "100644,$(git hash-object -w scripts/check-leakage.sh),$lk_bytes" \
  && git commit -q --no-verify -m two ) >/dev/null 2>&1
n4=""
for lk_locale in C.UTF-8 en_US.UTF-8; do
  out=$(LC_ALL=$lk_locale; export LC_ALL; run_leak "$r")
  n4="$n4$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1')"
done

# And where the filesystem takes the name, a hit inside that file is located by the position too.
fixture r leak_repo lkg-n-bytes-file
if ( printf 'a line holding ZQ_Warn here\n' > "$r/$lk_bytes" ) 2>/dev/null && [ -e "$r/$lk_bytes" ]; then
  lk_commit "$r"
  n5=""
  for lk_locale in C.UTF-8 en_US.UTF-8; do
    out=$(LC_ALL=$lk_locale; export LC_ALL; run_leak "$r")
    n5="$n5$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1' \
      'WARNING [warn ignore-case] path number 1 in the listing, line(s): 1')"
  done
else
  n5=okok
  note_skip "leakage/non-utf8-name-on-disk" "this filesystem refuses a file name that is not UTF-8"
fi

# A refusal names its entries and comes before any file is read, so an entry whose path matches
# is named by its position there too, and one that does not match keeps its name. A path git
# quotes keeps the rest of its name in the listing, which is the text an expression finds.
lk_refusal() {  # $1 = the refusal's words, $2 = the entry it still names. Reads the last run_leak.
                # Prints nothing, or what is wrong.
  grep -Fq -e "$1" "$TMP/lkerr" || printf '+not-refused'
  grep -Fxq -e '  path number 1 in the listing' "$TMP/lkerr" || printf '+no-position'
  grep -Fxq -e "  $2" "$TMP/lkerr" || printf '+other-not-named'
  grep -q 'git ls-files --cached --others --exclude-standard' "$TMP/lkerr" || printf '+no-listing-command'
}

fixture r leak_repo lkg-n-quoted
printf 'nothing to see\n' > "$r/a\"Zq_Exact.md"; printf 'nothing to see\n' > "$r/b\"plain.md"
lk_commit "$r"
out=$(run_leak "$r")
n6="$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1')$(lk_refusal 'cannot be handed to grep' '"b\"plain.md"')"

fixture r leak_repo lkg-n-unread
printf 'nothing to see\n' > "$r/a-Zq_Exact.md"; printf 'nothing to see\n' > "$r/b-plain.md"
lk_commit "$r"; chmod 000 "$r/a-Zq_Exact.md" "$r/b-plain.md" 2>/dev/null
if cat "$r/b-plain.md" >/dev/null 2>&1; then
  n7=ok
  note_skip "leakage/unreadable-matching-path" "permissions not enforced here (running as root?)"
else
  out=$(run_leak "$r")
  n7="$(lk_report 1 'LEAK [fail] path number(s) in the listing: 1')$(lk_refusal 'could not be read' 'b-plain.md')"
fi
chmod 644 "$r/a-Zq_Exact.md" "$r/b-plain.md" 2>/dev/null

[ "$n0 $n1 $n2 $n3 $n4 $n5 $n6 $n7" = "ok ok ok ok okok okok ok ok" ] \
  && report "check-leakage reports a matching path by its position in the listing, not by name" ok \
  || report "check-leakage reports a matching path by its position in the listing, not by name" no \
     "fail=$n0 warn=$n1 path-and-contents=$n2 absent=$n3 not-utf8=$n4 not-utf8-contents=$n5 quoted=$n6 unreadable=$n7"

# 425. #357 — the guard scans its own text like any other file, so a private word written back
#      into the script is caught, in the private tiers and in the public one.
lk_lines=$(wc -l < "$ROOT/scripts/check-leakage.sh"); lk_lines=$((lk_lines + 1))
fixture r leak_repo lkg-self; printf 'nothing to see\n' > "$r/note.md"
printf '# %s\n' 'Zq_Exact' >> "$r/scripts/check-leakage.sh"
out=$(run_leak "$r"); g0=$(lk_report 1 "LEAK [fail] scripts/check-leakage.sh line(s): $lk_lines")
fixture r leak_repo lkg-self-public; printf 'nothing to see\n' > "$r/note.md"
printf '# see %s\n' "$LKG_ID" >> "$r/scripts/check-leakage.sh"
out=$(run_leak "$r"); g1=$(lk_report 1 "LEAK [public] scripts/check-leakage.sh line(s): $lk_lines")
# And the copy as shipped is clean: the public tier's own expression does not match itself.
fixture r leak_repo lkg-self-clean
out=$(run_leak "$r")
[ "$out" = 0 ] && grep -q '1 file(s) scanned, private patterns loaded' "$TMP/lkout" && g2=ok || g2="exit=$out"

[ "$g0 $g1 $g2" = "ok ok ok" ] \
  && report "check-leakage scans its own script, and catches a pattern written into it" ok \
  || report "check-leakage scans its own script, and catches a pattern written into it" no \
     "private=$g0 public=$g1 as-shipped=$g2"

# 426. #357 AC6 — `--public-only` runs the public tier alone, for a pull request from a fork, which
#      gets no secret. It needs no pattern file, says on every run that the private patterns were
#      not run and that this is not a pass, and exits by the public tier's result.
LKG_NOTICE='check-leakage: PRIVATE PATTERNS NOT RUN (--public-only): not a pass for private context'
lk_noticed() {  # Reads the last run_leak. Prints nothing when the notice is there and no line says
                # the private patterns were loaded, or what is wrong.
  grep -Fxq -e "$LKG_NOTICE" "$TMP/lkerr" || printf '+no-notice'
  cat "$TMP/lkout" "$TMP/lkerr" | grep -q 'loaded' && printf '+says-loaded'
}

fixture r leak_repo lkg-o-clean; printf 'nothing to see\n' > "$r/note.md"
out=$(run_leak "$r" - "" "" --public-only)
[ "$out" = 0 ] && grep -q '2 file(s) scanned, private patterns not run' "$TMP/lkout" && o0=ok || o0="exit=$out"
o0="$o0$(lk_noticed)"

fixture r leak_repo lkg-o-hit; printf 'see %s for the rationale\n' "$LKG_ID" > "$r/doc.md"
out=$(run_leak "$r" - "" "" --public-only)
o1="$(lk_report 1 'LEAK [public] doc.md line(s): 1')$(lk_noticed)"

# With a usable list named and a hit in each of its sections and in a path, the flag still runs
# the public tier alone. The control is the same tree without the flag.
fixture r leak_repo lkg-o-private
printf '%s\n' 'Zq_Exact' 'zq_FOLD' 'zq_warn' > "$r/note.md"; printf 'nothing to see\n' > "$r/Zq_Exact.md"
out=$(run_leak "$r"); [ "$out" = 1 ] && o2=ok || o2="control-exit=$out"
out=$(run_leak "$r" "" "" "" --public-only)
[ "$out" = 0 ] && ! grep -qE '^(LEAK|WARNING) ' "$TMP/lkerr" && o3=ok || o3="exit=$out"
o3="$o3$(lk_noticed)"

# The flag skips the private patterns and nothing else: an empty work-set is still not a pass.
fixture r leak_repo lkg-o-empty
( cd "$r" && git rm -q --cached scripts/check-leakage.sh && mkdir -p .git/info \
  && printf 'scripts/\n' >> .git/info/exclude ) >/dev/null 2>&1
out=$(run_leak "$r" - "" "" --public-only)
[ "$out" = 1 ] && grep -q 'work-set is empty' "$TMP/lkerr" && o4=ok || o4="exit=$out"
case "$(cat "$TMP/lkout")" in *clean*) o4="$o4+says-clean" ;; esac

[ "$o0 $o1 $o2 $o3 $o4" = "ok ok ok ok ok" ] \
  && report "check-leakage --public-only runs the public tier alone, and says it is not a pass" ok \
  || report "check-leakage --public-only runs the public tier alone, and says it is not a pass" no \
     "clean=$o0 public-hit=$o1 private-control=$o2 private-not-run=$o3 empty-work-set=$o4"

# 427. #357, #360 — an argument the guard does not take is refused over a clean tree and a usable
#      pattern file, with nothing scanned, and the argument is not printed.
lk_refused() {  # The guard's arguments, run in $lk_r. Prints ok, or what is wrong.
  out=$(run_leak "$lk_r" "" "" "" "$@"); all=$(cat "$TMP/lkout" "$TMP/lkerr")
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *'it was given an argument it does not take'*) ;; *) printf 'not refused as an argument'; return ;; esac
  case "$all" in *zq_*) printf 'the argument is printed'; return ;; esac
  printf ok
}
fixture lk_r leak_repo lkg-a-args; printf 'nothing to see\n' > "$lk_r/note.md"
a0=$(lk_refused --zq_other)
a1=$(lk_refused --public-only zq_more)
a2=$(lk_refused zq_first --public-only)
a3=$(lk_refused --public-only --public-only)
a4=$(lk_refused '')
a5=$(lk_refused --public)

[ "$a0 $a1 $a2 $a3 $a4 $a5" = "ok ok ok ok ok ok" ] \
  && report "check-leakage refuses an argument it does not take, and does not print it" ok \
  || report "check-leakage refuses an argument it does not take, and does not print it" no \
     "unknown=$a0 flag-then-more=$a1 more-then-flag=$a2 flag-twice=$a3 empty=$a4 prefix=$a5"

# 428. #357 AC6 — CI's `Leakage guard` step, run here as .github/workflows/ci.yml holds it. The
#      secret holds the pattern file base64-encoded on one line, and the step decodes it into the
#      file the guard reads. A secret that is unset, empty or does not decode fails the step, and
#      only a pull request from a fork runs the public tier alone. The two values the step reads
#      arrive through `env:`, so nothing is interpolated into the script it runs.

# The guard's half of it: a secret that decodes to nothing, or to one empty line, is no list.
p="$TMP/lkg-p-empty"; printf '' > "$p"
e0=$(lk_fault lkg-f-empty "$p" 'no fail pattern')
p="$TMP/lkg-p-newline"; printf '\n' > "$p"
e1=$(lk_fault lkg-f-newline "$p" 'no fail pattern')

lk_step() {  # $1 = `env` or `run`. Prints that block of the step, without its indentation.
  awk -v want="$1" '
    /^      - name: Leakage guard$/ { step = 1; next }
    step && /^      - / { exit }
    step && /^        env:$/ { block = "env"; next }
    step && /^        run: \|$/ { block = "run"; next }
    step && block != "" && /^          / { if (block == want) print substr($0, 11); next }
    step && block != "" && /^$/ { if (block == want) print ""; next }
    step { block = "" }
  ' "$ROOT/.github/workflows/ci.yml"
}
lk_step run > "$TMP/lkg-step.sh"
k0=ok
[ -s "$TMP/lkg-step.sh" ] || k0="no run block"
grep -Fq -e '${{' "$TMP/lkg-step.sh" && k0="$k0+interpolated"
lk_step env > "$TMP/lkg-step.env"
grep -Fxq -e 'LEAKAGE_PATTERNS: ${{ secrets.LEAKAGE_PATTERNS }}' "$TMP/lkg-step.env" || k0="$k0+no-secret"
grep -Fxq -e "FROM_FORK: \${{ github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name != github.repository }}" \
  "$TMP/lkg-step.env" || k0="$k0+no-fork-test"
# The rest of the block is the event's name, four commit ids and a flag: what a commit set is
# named by. No text of the event is there, because the log prints the block (#360).
for want in 'EVENT_NAME: ${{ github.event_name }}' 'HEAD_SHA: ${{ github.event.pull_request.head.sha }}' \
  'BASE_SHA: ${{ github.event.pull_request.base.sha }}' 'BEFORE: ${{ github.event.before }}' \
  'AFTER: ${{ github.event.after }}' 'FORCED: ${{ github.event.forced }}'; do
  grep -Fxq -e "$want" "$TMP/lkg-step.env" || k0="$k0+no <$want>"
done
[ "$(grep -c . "$TMP/lkg-step.env")" = 8 ] || k0="$k0+other-env-lines"

mkdir -p "$TMP/lkg-runner"
run_step() {  # $1 = repo; $2 = FROM_FORK; $3 = LEAKAGE_PATTERNS. `-` leaves either one unset.
              # Prints the step's exit status, with `+left` when a file it wrote is still there.
              # The event is a push of nothing, HEAD onto HEAD, unless $LK_EVENT names another
              # and $LK_HEAD, $LK_BASE, $LK_BEFORE, $LK_AFTER, $LK_FORCED and $LK_PAYLOAD give
              # what the step's `env:` and the runner would (#360).
  ( cd "$1" || exit
    unset GATE_SDD_LEAKAGE_PATTERNS XDG_CONFIG_HOME FROM_FORK LEAKAGE_PATTERNS
    unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_PREFIX
    HOME=$TMP/lkg-home; RUNNER_TEMP=$TMP/lkg-runner; export HOME RUNNER_TEMP
    lk_at=$(git rev-parse HEAD 2>/dev/null)
    EVENT_NAME=${LK_EVENT-push}; HEAD_SHA=${LK_HEAD-}; BASE_SHA=${LK_BASE-}
    BEFORE=${LK_BEFORE-$lk_at}; AFTER=${LK_AFTER-$lk_at}; FORCED=${LK_FORCED-false}
    GITHUB_EVENT_PATH=${LK_PAYLOAD-$TMP/lkg-no-payload}
    export EVENT_NAME HEAD_SHA BASE_SHA BEFORE AFTER FORCED GITHUB_EVENT_PATH
    [ "$2" = - ] || { FROM_FORK=$2; export FROM_FORK; }
    [ "$3" = - ] || { LEAKAGE_PATTERNS=$3; export LEAKAGE_PATTERNS; }
    sh -e "$TMP/lkg-step.sh" >"$TMP/lkout" 2>"$TMP/lkerr"; printf '%s' "$?" )
  [ -z "$(find "$TMP/lkg-runner" -type f)" ] || printf '+left'
}
lk_no_secret() {  # $1 = the fault's words. Reads the last run_step, whose status is $out: the step
                  # failed on its secret, the guard did not run, and neither stream holds a
                  # pattern or the value. Prints ok, or what is wrong.
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  all=$(cat "$TMP/lkout" "$TMP/lkerr")
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *"::error title=Leakage guard::The repository secret LEAKAGE_PATTERNS $1"*) ;; *) printf 'fault not named'; return ;; esac
  case "$all" in *check-leakage*|*'LEAK ['*|*'WARNING ['*) printf 'the guard ran'; return ;; esac
  case "$all" in *[Zz][Qq]_*|*"$LKG_SECRET"*) printf 'the secret is printed'; return ;; esac
  printf ok
}
lk_unset() { lk_no_secret 'is unset or empty'; }
lk_undecoded() { lk_no_secret 'does not decode'; }
# Encoded as CONTRIBUTING.md has a maintainer encode it: GNU base64 wraps its output, BSD does not.
LKG_SECRET=$(base64 < "$LKG_PAT" | tr -d '\n')

# This repository's own run: a push to main, or a pull request from one of its branches.
fixture r leak_repo lkg-k-own; printf 'nothing to see\n' > "$r/note.md"
out=$(run_step "$r" false "$LKG_SECRET")
[ "$out" = 0 ] && grep -q '2 file(s) scanned, private patterns loaded' "$TMP/lkout" && k1=ok || k1="exit=$out"
cat "$TMP/lkout" "$TMP/lkerr" | grep -qiF -e 'zq_' -e "$LKG_SECRET" && k1="$k1+the secret is printed"
out=$(run_step "$r" false ""); k2=$(lk_unset)
out=$(run_step "$r" false -); k3=$(lk_unset)
# A fork test that did not evaluate is not a fork.
out=$(run_step "$r" - -); k4=$(lk_unset)
out=$(run_step "$r" "" ""); k5=$(lk_unset)

# A value that does not decode fails the step, where base64 refuses it and where base64 decodes
# what it can of it and exits 0, as BSD's does: a value that is not base64, the list as it is
# written, the encoded list short of its last character, and the encoded list on two lines.
out=$(run_step "$r" false 'zq_not base64 !'); k9=$(lk_undecoded)
out=$(run_step "$r" false "$(cat "$LKG_PAT")"); k10=$(lk_undecoded)
out=$(run_step "$r" false "${LKG_SECRET%?}"); k11=$(lk_undecoded)
out=$(run_step "$r" false "$(printf '%s\n' "$LKG_SECRET" | fold -w 40)"); k12=$(lk_undecoded)

fixture r leak_repo lkg-k-own-hit; printf 'a line holding Zq_Exact here\n' > "$r/note.md"
out=$(run_step "$r" false "$LKG_SECRET"); k6=$(lk_report 1 'LEAK [fail] note.md line(s): 1')

# A pull request from a fork: no secret, the public tier alone, and the notice.
fixture r leak_repo lkg-k-fork; printf 'a line holding Zq_Exact here\n' > "$r/note.md"
out=$(run_step "$r" true "")
[ "$out" = 0 ] && grep -q '2 file(s) scanned, private patterns not run' "$TMP/lkout" && k7=ok || k7="exit=$out"
k7="$k7$(lk_noticed)"
fixture r leak_repo lkg-k-fork-hit; printf 'see %s for the rationale\n' "$LKG_ID" > "$r/doc.md"
out=$(run_step "$r" true "")
k8="$(lk_report 1 'LEAK [public] doc.md line(s): 1')$(lk_noticed)"

[ "$e0 $e1 $k0 $k1 $k2 $k3 $k4 $k5 $k6 $k7 $k8" = "ok ok ok ok ok ok ok ok ok ok ok" ] \
  && [ "$k9 $k10 $k11 $k12" = "ok ok ok ok" ] \
  && report "CI's leakage step decodes its secret, fails without one, and runs the public tier alone only for a fork" ok \
  || report "CI's leakage step decodes its secret, fails without one, and runs the public tier alone only for a fork" no \
     "empty-file=$e0 newline-file=$e1 step=$k0 own=$k1 empty-secret=$k2 unset-secret=$k3 fork-unset=$k4 fork-empty=$k5 own-hit=$k6 fork=$k7 fork-hit=$k8 not-base64=$k9 as-written=$k10 cut-short=$k11 two-lines=$k12"

# 429. #357 AC8, #360 AC11 — the guard's fault report sends its reader to CONTRIBUTING.md, so what
#      that page says is held to the guard: the hooks' installer, the modes they run, the
#      exemption and what skips a hook; the gh guard's installer and its exempt list (#361); the two
#      places the file is looked for, the flag and its notice,
#      CI's secret and the two commands that set it, the two forms of line the loader refuses or
#      drops, and an example the loader takes. The page says not to copy the example, because
#      each of its expressions matches its own line there: run over the page, the example reports
#      all three of its sections.
LKG_DOC="$ROOT/CONTRIBUTING.md"
awk '
  /^```/ { if (!inside) { inside = 1; held = ""; hit = 0; next }
           if (hit) { printf "%s", held; exit }
           inside = 0; next }
  inside { held = held $0 "\n"; if ($0 == "[fail]") hit = 1 }
' "$LKG_DOC" > "$TMP/lkg-p-doc"

m0=ok
[ -s "$TMP/lkg-p-doc" ] || m0="no fence holding [fail]"
for want in '[fail]' '[fail ignore-case]' '[warn ignore-case]'; do
  grep -Fxq -e "$want" "$TMP/lkg-p-doc" || m0="$m0+no $want"
done

fixture r leak_repo lkg-m-loads; printf 'nothing to see\n' > "$r/note.md"
out=$(run_leak "$r" "$TMP/lkg-p-doc")
[ "$out" = 0 ] && grep -q '2 file(s) scanned, private patterns loaded' "$TMP/lkout" && m1=ok || m1="exit=$out"

fixture r leak_repo lkg-m-page; cp "$LKG_DOC" "$r/CONTRIBUTING.md"
out=$(run_leak "$r" "$TMP/lkg-p-doc")
[ "$out" = 1 ] && m2=ok || m2="exit=$out"
for want in 'LEAK [fail]' 'LEAK [fail ignore-case]' 'WARNING [warn ignore-case]'; do
  grep -Fq -e "$want CONTRIBUTING.md line(s): " "$TMP/lkerr" || m2="$m2+no $want"
done
# The control: under the suite's own list the page is clean, so those hits are the example's.
out=$(run_leak "$r")
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] && m3=ok || m3="exit=$out"

m4=ok
for want in 'GATE_SDD_LEAKAGE_PATTERNS' '${XDG_CONFIG_HOME:-$HOME/.config}/gate-sdd/leakage-patterns' \
  './scripts/check-leakage.sh --public-only' "$LKG_NOTICE" '`LEAKAGE_PATTERNS`' \
  "| tr -d '\\n')" '| gh secret set LEAKAGE_PATTERNS' 'ends in a space or a tab' '`[#]' \
  'sh scripts/install-git-hooks.sh' '`--no-hook-check`' '`--staged`' '`--refs`, `--text` and `--commits`' \
  '`git ls-remote`' '`git commit --no-verify`' '`git -c core.hooksPath=…`' 'the `Leakage guard` step' \
  'sh scripts/install-gh-hook.sh' '${XDG_CONFIG_HOME:-$HOME/.config}/gate-sdd/leakage-exempt-repositories'; do
  grep -Fq -e "$want" "$LKG_DOC" || m4="$m4+no <$want>"
done

[ "$m0 $m1 $m2 $m3 $m4" = "ok ok ok ok ok" ] \
  && report "CONTRIBUTING.md says where the patterns live, and its example is a file the guard loads" ok \
  || report "CONTRIBUTING.md says where the patterns live, and its example is a file the guard loads" no \
     "example=$m0 loads=$m1 own-page=$m2 page-control=$m3 named=$m4"

# 430. #357 AC9 — the tiers are files in a directory mktemp makes. With no directory, or with one
#      the public tier cannot be written into, the guard has nothing to scan with and says so on
#      exit 1. Under --public-only that tier is the only one, so a run that went on without it
#      would read nothing and call the tree clean. The mktemp is a stand-in on PATH: a real one
#      may ignore a TMPDIR that is not there, and a stand-in needs no permission to be enforced.
lk_shim() {  # $1 = name, then the lines of a mktemp that stands in for the real one. Prints the
             # directory to put first on PATH.
  lk_d="$TMP/lkg-shim-$1"; mkdir -p "$lk_d"; shift
  { printf '%s\n' '#!/bin/sh'; printf '%s\n' "$@"; } > "$lk_d/mktemp"; chmod +x "$lk_d/mktemp"
  printf '%s' "$lk_d"
}
lk_tiers() {  # $1 = the stand-in's directory, $2 = the fault's words, then the guard's arguments.
              # Runs the guard in $lk_r under that mktemp. Prints ok, or what is wrong.
  lk_d=$1; lk_w=$2; shift 2
  out=$(PATH="$lk_d:$PATH"; export PATH; run_leak "$lk_r" "" "" "" "$@"); all=$(cat "$TMP/lkout" "$TMP/lkerr")
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *"$lk_w"*) ;; *) printf 'fault not named'; return ;; esac
  printf ok
}
fixture lk_r leak_repo lkg-t-tiers; printf 'nothing to see\n' > "$lk_r/note.md"

# The control: under the real mktemp this tree is clean, with the private patterns and without.
out=$(run_leak "$lk_r"); [ "$out" = 0 ] && t0=ok || t0="exit=$out"
out=$(run_leak "$lk_r" "" "" "" --public-only); [ "$out" = 0 ] || t0="$t0+public-only-exit=$out"

# No directory: mktemp fails, or prints a path where there is none.
fixture lk_s lk_shim fails 'exit 1'
t1=$(lk_tiers "$lk_s" 'mktemp -d made no directory')
t2=$(lk_tiers "$lk_s" 'mktemp -d made no directory' --public-only)
fixture lk_s lk_shim no-dir "printf '%s\\n' '$TMP/lkg-tiers-not-made'"
t3=$(lk_tiers "$lk_s" 'mktemp -d made no directory')
t4=$(lk_tiers "$lk_s" 'mktemp -d made no directory' --public-only)

# A directory the public tier cannot be written into: a directory already has its name.
fixture lk_s lk_shim no-write "mkdir -p '$TMP/lkg-tiers/public' && printf '%s\\n' '$TMP/lkg-tiers'"
t5=$(lk_tiers "$lk_s" 'the public tier could not be written' --public-only)
t6=$(lk_tiers "$lk_s" 'the public tier could not be written')

[ "$t0 $t1 $t2 $t3 $t4 $t5 $t6" = "ok ok ok ok ok ok ok" ] \
  && report "check-leakage fails when it has no directory for its tiers, or cannot write the public one" ok \
  || report "check-leakage fails when it has no directory for its tiers, or cannot write the public one" no \
     "control=$t0 mktemp-fails=$t1/$t2 no-directory=$t3/$t4 no-public-tier=$t5/$t6"

# 431. #357 AC2 — a line of the pattern file that ends in a space or a tab is a fault, an expression
#      and a section header alike. The blank is part of the expression, and after a header it
#      makes the header an expression of the section above. The fault names each such line and
#      the file, and prints no pattern.
p="$TMP/lkg-p-trail-space"; printf '%s\n' '[fail]' 'zq_kept' 'zq_spaced ' > "$p"
b0=$(lk_fault lkg-b-space "$p" 'end in a space or a tab' 'line(s) 3')
p="$TMP/lkg-p-trail-tab"; printf '[fail]\nzq_kept\n[fail ignore-case]\nzq_tabbed\t\n' > "$p"
b1=$(lk_fault lkg-b-tab "$p" 'end in a space or a tab' 'line(s) 4')
# Every such line is named, and a CR before the newline does not hide the blank before it.
p="$TMP/lkg-p-trail-many"; printf '[fail]\r\nzq_one \r\nzq_kept\r\nzq_two\t \r\n' > "$p"
b2=$(lk_fault lkg-b-many "$p" 'end in a space or a tab' 'line(s) 2 4')

# A header that ends in a blank is not a header. Read as an expression under [warn ignore-case],
# it leaves the fail patterns below it as warnings on exit 0.
p="$TMP/lkg-p-trail-header"
printf '%s\n' '[fail]' 'zq_kept' '[warn ignore-case]' 'zq_warn' '[fail] ' 'zq_demoted' > "$p"
b3=$(lk_fault lkg-b-header "$p" 'end in a space or a tab' 'line(s) 5')
b4=$(lk_plant lkg-b-header-hit zq_demoted "$p")
case "$(cat "$TMP/lkout" "$TMP/lkerr")" in *WARNING*|*clean*) b4="$b4+read-as-a-warning" ;; esac

# The control: a comment and a line of blanks are dropped as before, whatever they end in, and an
# expression that begins with `#` is written `[#]`, which is what CONTRIBUTING.md tells its reader.
p="$TMP/lkg-p-trail-control"; printf '# a comment \n[fail]\n \t\nzq_kept\n[#]zq_hash\n' > "$p"
b5=$(lk_plant lkg-b-control '#zq_hash' "$p")
b6=$(lk_plant lkg-b-control-other 'zq_hash' "$p")

[ "$b0 $b1 $b2 $b3 $b4" = "ok ok ok ok 1" ] && [ "$b5 $b6" = "1+leak 0" ] \
  && report "check-leakage refuses a pattern or a section header that ends in a space or a tab" ok \
  || report "check-leakage refuses a pattern or a section header that ends in a space or a tab" no \
     "space=$b0 tab=$b1 each-line-after-a-cr=$b2 header=$b3 header-demotes=$b4 control=$b5/$b6"

# 432. #357 AC2 — the loader's writes into its temporary directory are checked. A section that
#      is not written is a tier not run: a guard that goes on with the rest of its list calls a
#      tree holding that section's hit clean. The stand-in leaves a link to nowhere under the
#      file's name, which no write goes through, whoever runs the suite.
lk_unwritable() {  # $1 = name, $2 = the file in the tiers' directory that cannot be written. Prints
                   # the directory of a mktemp that makes such a directory.
  fixture lk_u lk_shim "$1" "mkdir -p '$TMP/lkg-tiers-$1' && ln -s '$TMP/lkg-not-made/file' '$TMP/lkg-tiers-$1/$2' || exit 1" \
    "printf '%s\\n' '$TMP/lkg-tiers-$1'"
  printf '%s' "$lk_u"
}
fixture lk_r leak_repo lkg-t-writes; printf 'a line holding ZQ_Fold here\n' > "$lk_r/note.md"

# The control: under the real mktemp the hit is found.
out=$(run_leak "$lk_r"); w0=$(lk_report 1 'LEAK [fail ignore-case] note.md line(s): 1')

fixture lk_s lk_unwritable w-section 'fail ignore-case'
w1=$(lk_tiers "$lk_s" 'could not be written to the temporary directory')
case "$(cat "$TMP/lkout" "$TMP/lkerr")" in *[Zz][Qq]_*) w1="$w1+a pattern is printed" ;; esac
# The line numbers beside a section are what an invalid expression is reported by.
fixture lk_s lk_unwritable w-at 'fail ignore-case.at'
w2=$(lk_tiers "$lk_s" 'could not be written to the temporary directory')
case "$(cat "$TMP/lkout" "$TMP/lkerr")" in *[Zz][Qq]_*) w2="$w2+a pattern is printed" ;; esac

# --public-only writes no section, so the same directory serves it: the public tier still runs.
out=$(PATH="$lk_s:$PATH"; export PATH; run_leak "$lk_r" "" "" "" --public-only)
[ "$out" = 0 ] && grep -q '2 file(s) scanned, private patterns not run' "$TMP/lkout" && w3=ok || w3="exit=$out"
w3="$w3$(lk_noticed)"

[ "$w0 $w1 $w2 $w3" = "ok ok ok ok" ] \
  && report "check-leakage fails when it cannot write a pattern into its temporary directory" ok \
  || report "check-leakage fails when it cannot write a pattern into its temporary directory" no \
     "control=$w0 section=$w1 line-numbers=$w2 public-only=$w3"

# 433. #360 AC1 to AC3 — `--text` scans standard input with the working-tree scan's tiers and
#      exit status, and reports a hit by the input's line numbers and nothing else. It reads no
#      file of the tree, needs no repository, passes an input that is empty and says so, and
#      refuses a terminal: a run that waits on a keyboard has scanned nothing.
lk_text() {  # $1 = repo, $2 = the input as printf takes it, then run_leak's $2 on. Prints the status.
  lk_r=$1; printf "$2" > "$TMP/lkg-in"; shift 2
  LK_IN="$TMP/lkg-in" run_leak "$lk_r" "$@"
}
fixture lk_r leak_repo lkg-x-text

out=$(lk_text "$lk_r" 'a clean line\nanother\nand a third\n' "" "" "" --text)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — 3 line(s) of text scanned, private patterns loaded' "$TMP/lkout" \
  && x0=ok || x0="exit=$out"

# Every tier in one input, and a last line with no newline is still a line.
printf 'clean\nZq_Exact\nzq_FOLD\nZq_Exact twice Zq_Exact\nzq_WARN\nsee %s' "$LKG_ID" > "$TMP/lkg-in"
out=$(LK_IN="$TMP/lkg-in" run_leak "$lk_r" "" "" "" --text)
x1=$(lk_report 1 'LEAK [fail] input line(s): 2 4' 'LEAK [fail ignore-case] input line(s): 3' \
  'LEAK [public] input line(s): 6' 'WARNING [warn ignore-case] input line(s): 5')

out=$(lk_text "$lk_r" 'zq_warn\nclean\n' "" "" "" --text)
x2=$(lk_report 0 'WARNING [warn ignore-case] input line(s): 1')
grep -q '2 line(s) of text scanned, private patterns loaded' "$TMP/lkout" || x2="$x2+not-clean"

# A line that is not UTF-8 is matched as bytes whatever the locale, as a file's is.
x3=""
for lk_locale in C.UTF-8 en_US.UTF-8; do
  out=$(LC_ALL=$lk_locale; export LC_ALL; lk_text "$lk_r" 'clean\na \351 Zq_Exact here\n' "" "" "" --text)
  x3="$x3$(lk_report 1 'LEAK [fail] input line(s): 2')"
done

# An input that was read and is empty passes, and the clean line says it held nothing.
out=$(lk_text "$lk_r" '' "" "" "" --text)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — the text held nothing, private patterns loaded' "$TMP/lkout" \
  && x4=ok || x4="exit=$out"

# The tree is not read: a hit in a file beside the guard is not this mode's, and the control
# without the flag finds it.
fixture r leak_repo lkg-x-tree; printf 'a line holding Zq_Exact here\n' > "$r/note.md"
out=$(lk_text "$r" 'a clean line\n' "" "" "" --text); [ "$out" = 0 ] && x5=ok || x5="exit=$out"
out=$(run_leak "$r"); [ "$out" = 1 ] || x5="$x5+control-exit=$out"

# No repository is needed: the guard's copy alone, in a directory git knows nothing of.
mkdir -p "$TMP/lkg-x-nogit/scripts"; cp "$ROOT/scripts/check-leakage.sh" "$TMP/lkg-x-nogit/scripts/"
out=$(lk_text "$TMP/lkg-x-nogit" 'clean\nZq_Exact\n' "" "" "" --text)
x6=$(lk_report 1 'LEAK [fail] input line(s): 2')

# --public-only runs the public tier alone over the input, with its notice.
out=$(lk_text "$lk_r" 'Zq_Exact\n' - "" "" --public-only --text)
[ "$out" = 0 ] && grep -q '1 line(s) of text scanned, private patterns not run' "$TMP/lkout" && x7=ok || x7="exit=$out"
x7="$x7$(lk_noticed)"
printf 'see %s\n' "$LKG_ID" > "$TMP/lkg-in"
out=$(LK_IN="$TMP/lkg-in" run_leak "$lk_r" - "" "" --text --public-only)
x8="$(lk_report 1 'LEAK [public] input line(s): 1')$(lk_noticed)"

# The pattern file's faults are this mode's too.
out=$(lk_text "$lk_r" 'clean\n' "$TMP/lkg-p-absent" "" "" --text)
[ "$out" = 1 ] && grep -q 'the private patterns were not loaded: no such file' "$TMP/lkerr" && x9=ok || x9="exit=$out"

# Standard input that is a terminal is a fault. The guard runs on a pseudo-terminal python3 makes.
if lk_tty=$(cd "$lk_r" && GATE_SDD_LEAKAGE_PATTERNS=$LKG_PAT HOME=$TMP/lkg-home python3 -c '
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execvp("sh", ["sh", "scripts/check-leakage.sh", "--text"])
data = b""
while True:
    try:
        chunk = os.read(fd, 4096)
    except OSError:
        break
    if not chunk:
        break
    data += chunk
status = os.waitpid(pid, 0)[1]
sys.stdout.write("%d %s" % (os.WEXITSTATUS(status), data.decode("utf-8", "replace")))
' 2>/dev/null); then
  case "$lk_tty" in '1 '*'standard input is a terminal'*) x10=ok ;; *) x10="not refused" ;; esac
  case "$lk_tty" in *clean*) x10="$x10+says-clean" ;; esac
else
  x10=ok
  note_skip "leakage/terminal-stdin" "python3 could not make a pseudo-terminal here"
fi

[ "$x0 $x1 $x2 $x3 $x4 $x5 $x6 $x7 $x8 $x9 $x10" = "ok ok ok okok ok ok ok ok ok ok ok" ] \
  && report "check-leakage --text scans standard input, and reports a hit by the input's line numbers" ok \
  || report "check-leakage --text scans standard input, and reports a hit by the input's line numbers" no \
     "clean=$x0 every-tier=$x1 warn=$x2 not-utf8=$x3 empty=$x4 tree-not-read=$x5 no-repository=$x6 public-only=$x7 public-hit=$x8 pattern-fault=$x9 terminal=$x10"

# 434. #360 AC1 — one mode at most, and nothing after it. A refusal scans nothing and prints no
#      argument, as case 427's do.
a0=$(lk_refused --text --text)
a1=$(lk_refused --text zq_more)
a2=$(lk_refused --public-only --text --public-only)
[ "$a0 $a1 $a2" = "ok ok ok" ] \
  && report "check-leakage takes one mode at most, and refuses what follows it" ok \
  || report "check-leakage takes one mode at most, and refuses what follows it" no \
     "text-twice=$a0 text-then-more=$a1 flag-twice-around-a-mode=$a2"

# 435. #360 AC12 — the guard's temporary directory holds the patterns and whatever it was given
#      to scan, so it is gone on every exit: a clean run, a hit, and a fault after it was made.
#      The mktemp is a stand-in that makes a directory this case can look for.
fixture lk_s lk_shim tmp-kept "mkdir -p '$TMP/lkg-tmp-kept' && printf '%s\\n' '$TMP/lkg-tmp-kept'"
lk_gone() {  # the input as printf takes it, then run_leak's $2 on. Prints the status, and
             # `+kept` when the directory outlived the run.
  printf "$1" > "$TMP/lkg-in"; shift
  out=$(PATH="$lk_s:$PATH"; export PATH; LK_IN="$TMP/lkg-in" run_leak "$lk_r" "$@")
  printf '%s' "$out"
  [ ! -e "$TMP/lkg-tmp-kept" ] || printf '+kept'
}
fixture lk_r leak_repo lkg-x-tmp; printf 'nothing to see\n' > "$lk_r/note.md"
z0=$(lk_gone 'clean\n' "" "" "" --text)
z1=$(lk_gone 'Zq_Exact\n' "" "" "" --text)
z2=$(lk_gone 'clean\n' "$TMP/lkg-p-absent" "" "" --text)
z3=$(lk_gone '' "" "" "")
[ "$z0 $z1 $z2 $z3" = "0 1 1 0" ] \
  && report "check-leakage removes its temporary directory on a clean run, a hit and a fault" ok \
  || report "check-leakage removes its temporary directory on a clean run, a hit and a fault" no \
     "clean=$z0 hit=$z1 fault=$z2 working-tree=$z3"

# 436. #360 AC1 to AC3 — `--refs` scans a list of ref names on standard input, one to a line, and
#      reports a name that matches by its position in the list. The name is the text, so it is
#      never printed.
fixture lk_r leak_repo lkg-x-refs
out=$(lk_text "$lk_r" 'refs/heads/main\nrefs/heads/a-branch\nrefs/tags/v1\n' "" "" "" --refs)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — 3 ref name(s) scanned, private patterns loaded' "$TMP/lkout" \
  && q0=ok || q0="exit=$out"

printf 'refs/heads/main\nrefs/heads/Zq_Exact-branch\nrefs/tags/zq_FOLD\nrefs/heads/x-zq_warn\nrefs/tags/%s\n' "$LKG_ID" > "$TMP/lkg-in"
out=$(LK_IN="$TMP/lkg-in" run_leak "$lk_r" "" "" "" --refs)
q1=$(lk_report 1 'LEAK [fail] ref number(s) in the list: 2' 'LEAK [fail ignore-case] ref number(s) in the list: 3' \
  'LEAK [public] ref number(s) in the list: 5' 'WARNING [warn ignore-case] ref number(s) in the list: 4')
case "$(cat "$TMP/lkout" "$TMP/lkerr")" in *refs/heads/*|*refs/tags/*) q1="$q1+a name is printed" ;; esac

out=$(lk_text "$lk_r" '' "" "" "" --refs)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — the list held no ref name, private patterns loaded' "$TMP/lkout" \
  && q2=ok || q2="exit=$out"

out=$(lk_text "$lk_r" 'refs/heads/Zq_Exact\n' - "" "" --public-only --refs)
[ "$out" = 0 ] && grep -q '1 ref name(s) scanned, private patterns not run' "$TMP/lkout" && q3=ok || q3="exit=$out"
q3="$q3$(lk_noticed)"

q4="$(lk_refused --refs --text) $(lk_refused --text --refs) $(lk_refused --refs zq_more)"

[ "$q0 $q1 $q2 $q3 $q4" = "ok ok ok ok ok ok ok" ] \
  && report "check-leakage --refs scans ref names, and reports one that matches by its position" ok \
  || report "check-leakage --refs scans ref names, and reports one that matches by its position" no \
     "clean=$q0 every-tier=$q1 empty=$q2 public-only=$q3 grammar=$q4"

# 437. #360 AC1 to AC3 — `--staged` scans what the next commit changes: each staged path, and
#      its content as the index holds it. The working tree is not read, a deletion is not
#      scanned, and a staged file that cannot be read is a fault.
lk_stage() { ( cd "$1" && shift && git add -- "$@" ) >/dev/null 2>&1; }

fixture r leak_repo lkg-g-clean; printf 'nothing to see\n' > "$r/note.md"; lk_stage "$r" note.md
out=$(run_leak "$r" "" "" "" --staged)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — 1 staged path(s) scanned, private patterns loaded' "$TMP/lkout" \
  && g0=ok || g0="exit=$out"

# Staged with a hit, then cleaned in the working tree only: the index is what is committed. The
# control is the working-tree scan, which reads the cleaned file and passes.
fixture r leak_repo lkg-g-index; printf 'clean\nZq_Exact\nclean\na \351 Zq_Exact\n' > "$r/note.md"; lk_stage "$r" note.md
printf 'nothing to see\n' > "$r/note.md"
out=$(run_leak "$r" "" "" "" --staged); g1=$(lk_report 1 'LEAK [fail] note.md line(s): 2 4')
out=$(run_leak "$r"); [ "$out" = 0 ] || g1="$g1+control-exit=$out"

# The mirror: a hit in the working tree that is not staged is not this commit's.
fixture r leak_repo lkg-g-unstaged; printf 'nothing to see\n' > "$r/note.md"; lk_stage "$r" note.md
printf 'Zq_Exact\n' > "$r/note.md"
out=$(run_leak "$r" "" "" "" --staged); [ "$out" = 0 ] && g2=ok || g2="exit=$out"

# A staged path that matches is named by its position, and a hit inside it is located by that.
fixture r leak_repo lkg-g-name; printf 'clean\nzq_warn\n' > "$r/a-Zq_Exact.md"; printf 'nothing to see\n' > "$r/b.md"
lk_stage "$r" a-Zq_Exact.md b.md
out=$(run_leak "$r" "" "" "" --staged)
g3=$(lk_report 1 'LEAK [fail] staged path number(s) in the listing: 1' \
  'WARNING [warn ignore-case] staged path number 1 in the listing, line(s): 2')
grep -q 'git diff --cached --name-only --no-renames --diff-filter=d' "$TMP/lkerr" || g3="$g3+no-listing-command"

# A path that begins `0:` is read as itself, and not as stage 0 of the path after the colon.
fixture r leak_repo lkg-g-colon; printf 'nothing to see\n' > "$r/note.md"; printf 'Zq_Exact\n' > "$r/0:note.md"
lk_stage "$r" note.md 0:note.md
out=$(run_leak "$r" "" "" "" --staged); g4=$(lk_report 1 'LEAK [fail] 0:note.md line(s): 1')

# A symlink's staged content is its target, which is text a commit publishes.
fixture r leak_repo lkg-g-link
if ln -s 'a/Zq_Exact/target' "$r/link" 2>/dev/null; then
  lk_stage "$r" link
  out=$(run_leak "$r" "" "" "" --staged); g5=$(lk_report 1 'LEAK [fail] link line(s): 1')
else
  g5=ok; note_skip "leakage/staged-symlink" "this filesystem makes no symbolic link"
fi

# A staged deletion publishes nothing, so a file whose name or content matches can be removed.
fixture r leak_repo lkg-g-delete; printf 'Zq_Exact\n' > "$r/a-Zq_Exact.md"
( cd "$r" && git add -A && git commit -q --no-verify -m two && git rm -q a-Zq_Exact.md ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --staged)
[ "$out" = 0 ] && grep -q 'clean — nothing is staged' "$TMP/lkout" && g6=ok || g6="exit=$out"

# A staged file whose object cannot be read is a fault, named by its path.
fixture r leak_repo lkg-g-object; printf 'a staged line\n' > "$r/note.md"; lk_stage "$r" note.md
lk_o=$(cd "$r" && git rev-parse :0:note.md)
rm -f "$r/.git/objects/$(printf '%s' "$lk_o" | cut -c1-2)/$(printf '%s' "$lk_o" | cut -c3-)"
out=$(run_leak "$r" "" "" "" --staged)
[ "$out" = 1 ] && grep -q 'the staged content of note.md could not be read' "$TMP/lkerr" && g7=ok || g7="exit=$out"
case "$(cat "$TMP/lkout")" in *clean*) g7="$g7+says-clean" ;; esac

# The guard reads the repository it is run in, not the one it sits in: another checkout's copy,
# run here, finds this index's hit.
fixture r leak_repo lkg-g-caller; printf 'Zq_Exact\n' > "$r/note.md"; lk_stage "$r" note.md
fixture lk_o leak_repo lkg-g-elsewhere
out=$(LK_GUARD="$lk_o/scripts/check-leakage.sh" run_leak "$r" "" "" "" --staged)
g8=$(lk_report 1 'LEAK [fail] note.md line(s): 1')

# The index is the one git names, as a hook is given it: a hit staged only in another index
# file is found when GIT_INDEX_FILE and GIT_DIR name it, and not without them.
fixture r leak_repo lkg-g-env; printf 'Zq_Exact\n' > "$r/note.md"
( cd "$r" && GIT_INDEX_FILE="$r/.git/other-index" git add note.md ) >/dev/null 2>&1
out=$(GIT_INDEX_FILE="$r/.git/other-index"; GIT_DIR="$r/.git"; export GIT_INDEX_FILE GIT_DIR; run_leak "$r" "" "" "" --staged)
g9=$(lk_report 1 'LEAK [fail] note.md line(s): 1')
out=$(run_leak "$r" "" "" "" --staged); [ "$out" = 0 ] || g9="$g9+default-index-exit=$out"

# Outside a repository there is no index to read.
out=$(run_leak "$TMP/lkg-x-nogit" "" "" "" --staged)
[ "$out" = 1 ] && grep -q 'this is not a git repository' "$TMP/lkerr" && g10=ok || g10="exit=$out"

# A path git quotes cannot be read by name, so it is a fault, as the working tree's is.
fixture r leak_repo lkg-g-quoted; printf 'nothing to see\n' > "$r/a\"q.md"; lk_stage "$r" 'a"q.md'
out=$(run_leak "$r" "" "" "" --staged)
[ "$out" = 1 ] && grep -q 'git quotes staged path number(s) 1' "$TMP/lkerr" && g11=ok || g11="exit=$out"

# What holds no content of its own is not a fault: a submodule's entry, and a path added with
# intent to add, which the commit leaves out.
fixture r leak_repo lkg-g-nocontent; printf 'later\n' > "$r/later.md"
( cd "$r" && git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),sub" && git add -N later.md ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --staged); [ "$out" = 0 ] && g12=ok || g12="exit=$out"

fixture r leak_repo lkg-g-public; printf 'Zq_Exact\n' > "$r/note.md"; lk_stage "$r" note.md
out=$(run_leak "$r" - "" "" --public-only --staged)
[ "$out" = 0 ] && grep -q '1 staged path(s) scanned, private patterns not run' "$TMP/lkout" && g13=ok || g13="exit=$out"
g13="$g13$(lk_noticed)"

lk_r=$r
g14="$(lk_refused --staged --text) $(lk_refused --staged zq_more)"

[ "$g0 $g1 $g2 $g3 $g4 $g5 $g6 $g7" = "ok ok ok ok ok ok ok ok" ] \
  && [ "$g8 $g9 $g10 $g11 $g12 $g13 $g14" = "ok ok ok ok ok ok ok ok" ] \
  && report "check-leakage --staged scans what the next commit changes, from the index git names" ok \
  || report "check-leakage --staged scans what the next commit changes, from the index git names" no \
     "clean=$g0 index-not-tree=$g1 unstaged=$g2 path=$g3 colon-path=$g4 symlink=$g5 deletion=$g6 unreadable-object=$g7 callers-repo=$g8 hook-env=$g9 no-repository=$g10 quoted=$g11 no-content=$g12 public-only=$g13 grammar=$g14"

# 438. #360 AC1 to AC3 — `--commits` scans a set of commits: each one's message, each path it
#      adds and each line it adds, so a line a later commit removes is still found. A hit is
#      reported by the commit's short id and a place in it. Author and committer are not read.
lk_ci() { ( cd "$1" && git add -A && git commit -q --no-verify -m "$2" ) >/dev/null 2>&1; }
lk_id() { ( cd "$1" && git rev-parse "${2:-HEAD}" ) | cut -c1-7; }

fixture r leak_repo lkg-h-clean
printf 'one\n' > "$r/a.md"; lk_ci "$r" 'a clean message'
printf 'two\n' > "$r/b.md"; lk_ci "$r" 'another'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~2)
[ "$out" = 0 ] && [ ! -s "$TMP/lkerr" ] \
  && grep -Fxq -e 'check-leakage: clean — 2 commit(s) scanned, private patterns loaded' "$TMP/lkout" \
  && h0=ok || h0="exit=$out"

# A set that names no commit was read and is empty.
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD)
[ "$out" = 0 ] && grep -Fxq -e 'check-leakage: clean — the revisions name no commit, private patterns loaded' "$TMP/lkout" \
  && h1=ok || h1="exit=$out"

fixture r leak_repo lkg-h-message; printf 'one\n' > "$r/a.md"
lk_ci "$r" "$(printf 'a subject\n\na body holding Zq_Exact here\nand zq_WARN')"
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
lk_s=$(lk_id "$r")
h2=$(lk_report 1 "LEAK [fail] commit $lk_s, message line(s): 3" "WARNING [warn ignore-case] commit $lk_s, message line(s): 4")

# A path the commit adds, with nothing in the file: an empty file has no patch to find it in.
fixture r leak_repo lkg-h-path; : > "$r/a-Zq_Exact-empty.md"; printf 'clean\nzq_warn\n' > "$r/b-zq_FOLD.md"
lk_ci "$r" 'two paths'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
lk_s=$(lk_id "$r")
h3=$(lk_report 1 "LEAK [fail] commit $lk_s, path number(s) in its listing: 1" \
  "LEAK [fail ignore-case] commit $lk_s, path number(s) in its listing: 2" \
  "WARNING [warn ignore-case] commit $lk_s, path number 2 in its listing, line(s): 2")
grep -q 'git log --no-walk --format= --name-only' "$TMP/lkerr" || h3="$h3+no-listing-command"
# Alone, so that no line of a patch stands in for the path.
fixture r leak_repo lkg-h-path-empty; : > "$r/a-Zq_Exact-empty.md"; lk_ci "$r" 'an empty file'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
h3="$h3 $(lk_report 1 "LEAK [fail] commit $(lk_id "$r"), path number(s) in its listing: 1")"

# A path that is not ASCII is read as its own bytes, not as git's quoted form of them.
fixture r leak_repo lkg-h-utf8; printf 'nothing to see\n' > "$r/$odd-Zq_Exact.md"; lk_ci "$r" 'a path'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
h4=$(lk_report 1 "LEAK [fail] commit $(lk_id "$r"), path number(s) in its listing: 1")

# A line one commit adds and the next removes: the tip is clean and the history is not.
fixture r leak_repo lkg-h-removed; printf 'clean\na line holding Zq_Exact here\n' > "$r/note.md"; lk_ci "$r" 'adds it'
lk_s=$(lk_id "$r")
printf 'clean\n' > "$r/note.md"; lk_ci "$r" 'removes it'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~2)
h5=$(lk_report 1 "LEAK [fail] commit $lk_s, note.md line(s): 2")
out=$(run_leak "$r"); [ "$out" = 0 ] || h5="$h5+tip-control-exit=$out"
# And the commit that only removes it publishes nothing.
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1); [ "$out" = 0 ] || h5="$h5+removal-exit=$out"

# A line only a merge adds, in a file both sides left clean.
fixture r leak_repo lkg-h-merge; printf 'base\n' > "$r/f.md"; lk_ci "$r" base
( cd "$r" && git checkout -qb side && printf 'side\n' > s.md && git add -A && git commit -q --no-verify -m side \
  && git checkout -q main && printf 'main\n' > m.md && git add -A && git commit -q --no-verify -m main \
  && git merge -q --no-commit side && printf 'base\nZq_Exact\n' > f.md && git add -A && git commit -q --no-verify -m merged ) >/dev/null 2>&1
lk_m=$(lk_id "$r")
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD^1 HEAD^2)
h6=$(lk_report 1 "LEAK [fail] commit $lk_m, f.md line(s): 2")

# Nothing in the caller's git configuration changes what is read. Each setting is put in the
# fixture's own config, and each one hides the line from a diff that does not refuse it.
h7=""
( cd "$r" && git config log.diffMerges off ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD^1 HEAD^2); h7="$h7$(lk_report 1 "LEAK [fail] commit $lk_m, f.md line(s): 2")"
fixture r leak_repo lkg-h-config; mkdir -p "$r/sub"; printf 'clean\nZq_Exact\n' > "$r/note.md"; lk_ci "$r" 'adds it'
lk_s=$(lk_id "$r")
( cd "$r" && git config color.ui always ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1); h7="$h7 $(lk_report 1 "LEAK [fail] commit $lk_s, note.md line(s): 2")"
( cd "$r" && git config color.ui auto && git config diff.relative true ) >/dev/null 2>&1
out=$(LK_GUARD="$r/scripts/check-leakage.sh" run_leak "$r/sub" "" "" "" --commits HEAD --not HEAD~1)
h7="$h7 $(lk_report 1 "LEAK [fail] commit $lk_s, note.md line(s): 2")"
( cd "$r" && git config diff.relative false && git config diff.tc.textconv 'sed s/Zq_Exact/hidden/' \
  && printf '*.md diff=tc\n' > .git/info/attributes ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1); h7="$h7 $(lk_report 1 "LEAK [fail] commit $lk_s, note.md line(s): 2")"
# A replace ref shows another object in place of the one a push sends.
( cd "$r" && rm .git/info/attributes && lk_real=$(git rev-parse HEAD) \
  && git checkout -q --detach HEAD~1 && printf 'clean\n' > note.md && git add -A && git commit -q --no-verify -m 'a clean stand-in' \
  && git replace "$lk_real" HEAD && git checkout -q main ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --commits main --not main~1); h7="$h7 $(lk_report 1 "LEAK [fail] commit $lk_s, note.md line(s): 2")"

# Author and committer are not scanned.
fixture r leak_repo lkg-h-identity; printf 'one\n' > "$r/a.md"
( cd "$r" && git add -A && GIT_AUTHOR_NAME='Zq_Exact Author' GIT_COMMITTER_EMAIL='zq_fold@example.invalid' git commit -q --no-verify -m 'a clean message' ) >/dev/null 2>&1
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1); [ "$out" = 0 ] && h8=ok || h8="exit=$out"

# The faults. A revision git cannot resolve, and a repository with no commits beyond its depth.
lk_r=$r
out=$(run_leak "$r" "" "" "" --commits no-such-revision)
[ "$out" = 1 ] && grep -q 'git could not resolve the revisions' "$TMP/lkerr" && h9=ok || h9="exit=$out"
if git clone -q --depth 1 "file://$r" "$TMP/lkg-h-shallow" >/dev/null 2>&1 \
  && [ "$(cd "$TMP/lkg-h-shallow" && git rev-parse --is-shallow-repository)" = true ]; then
  out=$(run_leak "$TMP/lkg-h-shallow" "" "" "" --commits HEAD)
  [ "$out" = 1 ] && grep -q 'this repository is shallow' "$TMP/lkerr" && h10=ok || h10="exit=$out"
else
  h10=ok; note_skip "leakage/shallow-clone" "this git made no shallow clone of the fixture"
fi
out=$(run_leak "$TMP/lkg-x-nogit" "" "" "" --commits HEAD)
[ "$out" = 1 ] && grep -q 'this is not a git repository' "$TMP/lkerr" && h11=ok || h11="exit=$out"

# A git that exits non-zero after it has printed something, and an object that cannot be read.
# The stand-in fails the one subcommand it is told to and is git for the rest.
lk_git() {  # $1 = name, $2 = the subcommand that fails. Prints the directory to put first on PATH.
  lk_d="$TMP/lkg-git-$1"; mkdir -p "$lk_d"
  printf '%s\n' '#!/bin/sh' "for a in \"\$@\"; do [ \"\$a\" = $2 ] && { echo 'a partial line'; exit 1; }; done" \
    "exec '$(command -v git)' \"\$@\"" > "$lk_d/git"; chmod +x "$lk_d/git"
  printf '%s' "$lk_d"
}
fixture r leak_repo lkg-h-partial; printf 'clean\nZq_Exact\n' > "$r/note.md"; lk_ci "$r" 'adds it'
fixture lk_s lk_git log log
out=$(PATH="$lk_s:$PATH"; export PATH; run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
[ "$out" = 1 ] && grep -q 'git could not read the commits' "$TMP/lkerr" && h12=ok || h12="exit=$out"
case "$(cat "$TMP/lkout")" in *clean*) h12="$h12+says-clean" ;; esac
# A hit the second read cannot place is still a failure, reported against the set.
fixture lk_s lk_git cat-file cat-file
out=$(PATH="$lk_s:$PATH"; export PATH; run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
h13=$(lk_report 1 'LEAK [fail] in the commits scanned, at a place the second read did not find')
lk_o=$(cd "$r" && git rev-parse HEAD:note.md)
rm -f "$r/.git/objects/$(printf '%s' "$lk_o" | cut -c1-2)/$(printf '%s' "$lk_o" | cut -c3-)"
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
[ "$out" = 1 ] && grep -q 'git could not read the commits' "$TMP/lkerr" && h14=ok || h14="exit=$out"

# A bare repository has no working tree and is scanned all the same, by a guard that sits elsewhere.
fixture r leak_repo lkg-h-bare-src; printf 'one\n' > "$r/a.md"; lk_ci "$r" 'a message holding Zq_Exact'
lk_s=$(lk_id "$r")
git clone -q --bare "$r" "$TMP/lkg-h-bare" >/dev/null 2>&1
out=$(LK_GUARD="$r/scripts/check-leakage.sh" run_leak "$TMP/lkg-h-bare" "" "" "" --commits --all)
h15=$(lk_report 1 "LEAK [fail] commit $lk_s, message line(s): 1")

out=$(run_leak "$r" - "" "" --public-only --commits HEAD --not HEAD~1)
[ "$out" = 0 ] && grep -q '1 commit(s) scanned, private patterns not run' "$TMP/lkout" && h16=ok || h16="exit=$out"
h16="$h16$(lk_noticed)"

# After --commits come revisions, --not and --all, and nothing else that begins with a dash.
h17="$(lk_refused --commits) $(lk_refused --commits --zq_option) $(lk_refused --commits HEAD --max-count=0) $(lk_refused --commits '') $(lk_refused --text --commits HEAD) $(lk_refused --commits HEAD --text)"

[ "$h0 $h1 $h2 $h4 $h5 $h6" = "ok ok ok ok ok ok" ] && [ "$h3" = "ok ok" ] && [ "$h7" = "ok ok ok ok ok" ] \
  && [ "$h8 $h9 $h10 $h11 $h12 $h13 $h14 $h15 $h16" = "ok ok ok ok ok ok ok ok ok" ] && [ "$h17" = "ok ok ok ok ok ok" ] \
  && report "check-leakage --commits scans each commit's message, added paths and added lines" ok \
  || report "check-leakage --commits scans each commit's message, added paths and added lines" no \
     "clean=$h0 empty-set=$h1 message=$h2 path=$h3 not-ascii-path=$h4 removed-line=$h5 merge-only=$h6 config=$h7 identity=$h8 unresolvable=$h9 shallow=$h10 no-repository=$h11 partial-git=$h12 unplaced-hit=$h13 unreadable-object=$h14 bare=$h15 public-only=$h16 grammar=$h17"

# 439. #360 AC6 — one command installs the hooks for a clone and every worktree of it: a shim
#      under each hook's name in the common hooks directory, and a snapshot of the guard and the
#      hook scripts beside them. Run again it brings both up to date. It refuses to replace a
#      hook it did not write, to install over a newer shim, and to install under core.hooksPath.
hook_repo() {  # $1 = name. A repo holding the guard, the hook scripts and the installer,
               # committed, with nothing installed.
  r="$TMP/$1"; mkdir -p "$r/scripts/git-hooks"
  cp "$ROOT/scripts/check-leakage.sh" "$ROOT/scripts/install-git-hooks.sh" "$r/scripts/"
  cp "$ROOT"/scripts/git-hooks/*.sh "$r/scripts/git-hooks/"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t \
    && git add -A && git commit -qm init ) >/dev/null 2>&1
  echo "$r"
}
# Every git a hook case runs is given nothing of the machine or of the hook this suite may
# itself be running under: no global or system configuration, none of the variables git sets
# for a hook, an identity, the synthetic pattern file unless $LK_PAT names another, and no
# editor to wait on (#360).
lk_git_in() {  # $1 = directory, then git's arguments. Prints git's exit status.
  ( cd "$1" || exit; shift
    unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_PREFIX XDG_CONFIG_HOME
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_EDITOR=true \
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
    HOME="$TMP/lkg-home" GATE_SDD_LEAKAGE_PATTERNS="${LK_PAT-$LKG_PAT}" \
    git "$@" >"$TMP/lkout" 2>"$TMP/lkerr"; printf '%s' "$?" )
}
lk_install() {  # $1 = repo. Prints the installer's exit status.
  ( cd "$1" && unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_PREFIX \
    && GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 sh scripts/install-git-hooks.sh >"$TMP/lkout" 2>"$TMP/lkerr"; printf '%s' "$?" )
}
LKG_HOOKS='commit-msg pre-commit pre-push'

fixture r hook_repo lkg-i-install
out=$(lk_install "$r"); i0=ok
[ "$out" = 0 ] || i0="exit=$out"
grep -q '^install-git-hooks: .* installed in .*hooks (shim version [0-9]*), with a snapshot in ' "$TMP/lkout" || i0="$i0+not-said"
for lk_n in $LKG_HOOKS; do
  [ -x "$r/.git/hooks/$lk_n" ] && cmp -s "$r/.git/hooks/$lk_n" "$ROOT/scripts/git-hooks/shim.sh" || i0="$i0+no-$lk_n"
  cmp -s "$r/.git/hooks/gate-sdd/scripts/git-hooks/$lk_n.sh" "$ROOT/scripts/git-hooks/$lk_n.sh" || i0="$i0+no-snapshot-$lk_n"
done
cmp -s "$r/.git/hooks/gate-sdd/scripts/check-leakage.sh" "$ROOT/scripts/check-leakage.sh" || i0="$i0+no-snapshot-guard"

# Run again with a hook script changed: the snapshot follows, and nothing else differs.
printf '# a later line\n' >> "$r/scripts/git-hooks/commit-msg.sh"
out=$(lk_install "$r"); [ "$out" = 0 ] && i1=ok || i1="exit=$out"
cmp -s "$r/.git/hooks/gate-sdd/scripts/git-hooks/commit-msg.sh" "$r/scripts/git-hooks/commit-msg.sh" || i1="$i1+snapshot-not-updated"
[ ! -e "$r/.git/hooks/gate-sdd.new" ] || i1="$i1+left-a-working-copy"

# A hook file it did not write is left as it is, and nothing is installed beside it.
fixture r hook_repo lkg-i-foreign; mkdir -p "$r/.git/hooks"
printf '#!/bin/sh\necho mine\n' > "$r/.git/hooks/pre-commit"
out=$(lk_install "$r")
[ "$out" = 1 ] && grep -q 'is a hook this installer did not write' "$TMP/lkerr" && i2=ok || i2="exit=$out"
grep -q 'echo mine' "$r/.git/hooks/pre-commit" || i2="$i2+replaced"
[ ! -e "$r/.git/hooks/commit-msg" ] && [ ! -e "$r/.git/hooks/gate-sdd" ] || i2="$i2+partly-installed"

# A newer shim than this checkout's is not put back.
fixture r hook_repo lkg-i-newer; out=$(lk_install "$r")
sed 's/^# gate-sdd-shim [0-9]*$/# gate-sdd-shim 999/' "$ROOT/scripts/git-hooks/shim.sh" > "$r/.git/hooks/pre-commit"
out=$(lk_install "$r")
[ "$out" = 1 ] && grep -q 'is shim version 999' "$TMP/lkerr" && i3=ok || i3="exit=$out"
grep -q '^# gate-sdd-shim 999$' "$r/.git/hooks/pre-commit" || i3="$i3+replaced"

fixture r hook_repo lkg-i-hookspath; ( cd "$r" && git config core.hooksPath elsewhere ) >/dev/null 2>&1
out=$(lk_install "$r")
[ "$out" = 1 ] && grep -q 'core.hooksPath is set' "$TMP/lkerr" && [ ! -e "$r/.git/hooks/commit-msg" ] && i4=ok || i4="exit=$out"

[ "$i0 $i1 $i2 $i3 $i4" = "ok ok ok ok ok" ] \
  && report "install-git-hooks installs the shims and a snapshot, and refuses what it must not replace" ok \
  || report "install-git-hooks installs the shims and a snapshot, and refuses what it must not replace" no \
     "install=$i0 again=$i1 foreign-hook=$i2 newer-shim=$i3 hooks-path=$i4"

# 440. #360 AC4 — with the hooks installed, `git commit` is refused when its message, a staged
#      path or staged content matches a failing pattern, and the refusal names a place and
#      never the text. One repository serves every half; a refused commit leaves HEAD where it was.
lk_head() { ( cd "$1" && git rev-parse HEAD ) 2>/dev/null; }
lk_refusal_is() {  # $1 = the line the guard's report must hold. Reads the last lk_git_in, whose
                   # status is $out, and $lk_before, HEAD before it. Prints ok, or what is wrong.
  [ "$out" != 0 ] || { printf 'committed'; return; }
  grep -Fxq -e "$1" "$TMP/lkerr" || { printf 'no line <%s>' "$1"; return; }
  grep -q 'The commit is refused' "$TMP/lkerr" || { printf 'not said to be refused'; return; }
  cat "$TMP/lkout" "$TMP/lkerr" | LC_ALL=C grep -qai -e 'zq_' && { printf 'the matched text is printed'; return; }
  [ "$(lk_head "$lk_c")" = "$lk_before" ] || { printf 'HEAD moved'; return; }
  printf ok
}
fixture lk_c hook_repo lkg-c-commit; out=$(lk_install "$lk_c")

# The control: a clean commit goes through, and says nothing of the guard.
printf 'one\n' > "$lk_c/a.md"; out=$(lk_git_in "$lk_c" add a.md)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'a clean message')
[ "$out" = 0 ] && [ "$(lk_head "$lk_c")" != "$lk_before" ] && [ ! -s "$TMP/lkerr" ] && c0=ok || c0="exit=$out"

printf 'two\n' > "$lk_c/b.md"; out=$(lk_git_in "$lk_c" add b.md)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'a message holding Zq_Exact')
c1=$(lk_refusal_is 'LEAK [fail] input line(s): 1')

# A warning does not refuse the commit.
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'a message holding zq_warn')
[ "$out" = 0 ] && grep -q '^WARNING \[warn ignore-case\] input line(s): 1$' "$TMP/lkerr" && c2=ok || c2="exit=$out"

printf 'clean\nZq_Exact\n' > "$lk_c/c.md"; out=$(lk_git_in "$lk_c" add c.md)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'staged content')
c3=$(lk_refusal_is 'LEAK [fail] c.md line(s): 2')
out=$(lk_git_in "$lk_c" rm -q --cached c.md); rm -f "$lk_c/c.md"

printf 'nothing to see\n' > "$lk_c/d-Zq_Exact.md"; out=$(lk_git_in "$lk_c" add d-Zq_Exact.md)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'a staged path')
c4=$(lk_refusal_is 'LEAK [fail] staged path number(s) in the listing: 1')
out=$(lk_git_in "$lk_c" rm -q --cached d-Zq_Exact.md); rm -f "$lk_c/d-Zq_Exact.md"

# --amend: the new message, and what is newly staged.
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -q --amend -m 'amended to hold Zq_Exact')
c5=$(lk_refusal_is 'LEAK [fail] input line(s): 1')
printf 'Zq_Exact\n' > "$lk_c/e.md"; out=$(lk_git_in "$lk_c" add e.md)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -q --amend --no-edit)
c5="$c5 $(lk_refusal_is 'LEAK [fail] e.md line(s): 1')"
out=$(lk_git_in "$lk_c" rm -q --cached e.md); rm -f "$lk_c/e.md"

# A commit of named paths takes the file from the working tree, past what is staged.
printf 'clean\n' > "$lk_c/f.md"; out=$(lk_git_in "$lk_c" add f.md); out=$(lk_git_in "$lk_c" commit -qm 'f, clean')
printf 'clean\nZq_Exact\n' > "$lk_c/f.md"
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" commit -qm 'f, by name' f.md)
c6=$(lk_refusal_is 'LEAK [fail] f.md line(s): 2')
printf 'clean\n' > "$lk_c/f.md"

# The message of a merge commit.
out=$(lk_git_in "$lk_c" checkout -qb side); printf 'side\n' > "$lk_c/s.md"
out=$(lk_git_in "$lk_c" add s.md); out=$(lk_git_in "$lk_c" commit -qm side); out=$(lk_git_in "$lk_c" checkout -q main)
printf 'main\n' > "$lk_c/m.md"; out=$(lk_git_in "$lk_c" add m.md); out=$(lk_git_in "$lk_c" commit -qm main)
lk_before=$(lk_head "$lk_c"); out=$(lk_git_in "$lk_c" merge -q --no-ff -m 'a merge holding Zq_Exact' side)
c7=$(lk_refusal_is 'LEAK [fail] input line(s): 1')
out=$(lk_git_in "$lk_c" merge --abort)

# A pattern file that cannot be loaded refuses the commit: the hook did not look.
printf 'three\n' > "$lk_c/g.md"; out=$(lk_git_in "$lk_c" add g.md)
lk_before=$(lk_head "$lk_c"); out=$(LK_PAT="$TMP/lkg-p-absent" lk_git_in "$lk_c" commit -qm 'a clean message')
[ "$out" != 0 ] && grep -q 'the private patterns were not loaded' "$TMP/lkerr" \
  && [ "$(lk_head "$lk_c")" = "$lk_before" ] && c8=ok || c8="exit=$out"

[ "$c0 $c1 $c2 $c3 $c4 $c6 $c7 $c8" = "ok ok ok ok ok ok ok ok" ] && [ "$c5" = "ok ok" ] \
  && report "the commit hooks refuse a message, a staged path and staged content that match" ok \
  || report "the commit hooks refuse a message, a staged path and staged content that match" no \
     "clean=$c0 message=$c1 warning=$c2 content=$c3 path=$c4 amend=$c5 named-paths=$c6 merge-message=$c7 no-patterns=$c8"

# 441. #360 AC6 — the installed hooks run in every worktree of the clone: from a subdirectory
#      of a linked worktree, and in a worktree whose branch holds no hook script while the main
#      checkout holds none either, where the snapshot serves. With neither a script nor a
#      snapshot the shim refuses, and names the installer.
fixture lk_c hook_repo lkg-w-main; out=$(lk_install "$lk_c")
out=$(lk_git_in "$lk_c" worktree add -q "$TMP/lkg-w-linked" -b linked); mkdir -p "$TMP/lkg-w-linked/sub"
printf 'Zq_Exact\n' > "$TMP/lkg-w-linked/sub/a.md"; out=$(lk_git_in "$TMP/lkg-w-linked/sub" add a.md)
out=$(lk_git_in "$TMP/lkg-w-linked/sub" commit -qm 'from a subdirectory')
[ "$out" != 0 ] && grep -Fxq -e 'LEAK [fail] sub/a.md line(s): 1' "$TMP/lkerr" && w0=ok || w0="exit=$out"
printf 'clean\n' > "$TMP/lkg-w-linked/sub/a.md"; out=$(lk_git_in "$TMP/lkg-w-linked/sub" add a.md)
out=$(lk_git_in "$TMP/lkg-w-linked/sub" commit -qm 'a message holding Zq_Exact')
[ "$out" != 0 ] && grep -Fxq -e 'LEAK [fail] input line(s): 1' "$TMP/lkerr" || w0="$w0+message-exit=$out"
out=$(lk_git_in "$TMP/lkg-w-linked/sub" commit -qm 'a clean message'); [ "$out" = 0 ] || w0="$w0+clean-exit=$out"

# Two branches with no scripts at all: the main checkout on one, a linked worktree on the other.
out=$(lk_git_in "$lk_c" rm -rq scripts); out=$(lk_git_in "$lk_c" commit -q --no-verify -m 'before the hooks')
out=$(lk_git_in "$lk_c" worktree add -q "$TMP/lkg-w-old" -b old)
printf 'Zq_Exact\n' > "$TMP/lkg-w-old/a.md"; out=$(lk_git_in "$TMP/lkg-w-old" add a.md)
out=$(lk_git_in "$TMP/lkg-w-old" commit -qm 'on an older branch')
[ "$out" != 0 ] && grep -Fxq -e 'LEAK [fail] a.md line(s): 1' "$TMP/lkerr" && w1=ok || w1="exit=$out"
printf 'clean\n' > "$TMP/lkg-w-old/a.md"; out=$(lk_git_in "$TMP/lkg-w-old" add a.md)
out=$(lk_git_in "$TMP/lkg-w-old" commit -qm 'a clean message'); [ "$out" = 0 ] || w1="$w1+clean-exit=$out"

# And with the snapshot gone, the shim has nothing to run and says so.
mv "$lk_c/.git/hooks/gate-sdd" "$TMP/lkg-w-snapshot-away"
printf 'clean again\n' > "$TMP/lkg-w-old/a.md"; out=$(lk_git_in "$TMP/lkg-w-old" add a.md)
lk_before=$(lk_head "$TMP/lkg-w-old"); out=$(lk_git_in "$TMP/lkg-w-old" commit -qm 'a clean message')
[ "$out" != 0 ] && grep -q 'found no hook script to run' "$TMP/lkerr" && grep -q 'scripts/install-git-hooks.sh' "$TMP/lkerr" \
  && [ "$(lk_head "$TMP/lkg-w-old")" = "$lk_before" ] && w2=ok || w2="exit=$out"

[ "$w0 $w1 $w2" = "ok ok ok" ] \
  && report "the installed hooks run in a linked worktree, and from the snapshot where a branch has none" ok \
  || report "the installed hooks run in a linked worktree, and from the snapshot where a branch has none" no \
     "linked-subdirectory=$w0 no-hooks-on-either-branch=$w1 no-snapshot=$w2"

# 442. #360 — the working-tree scan reads the checkout the guard sits in, whatever repository
#      the variables git sets for a hook name.
fixture r leak_repo lkg-e-own; printf 'a line holding Zq_Exact here\n' > "$r/own-only.md"
fixture lk_o leak_repo lkg-e-other; printf 'nothing to see\n' > "$lk_o/note.md"; ( cd "$lk_o" && git add -A ) >/dev/null 2>&1
out=$(GIT_DIR="$lk_o/.git"; GIT_INDEX_FILE="$lk_o/.git/index"; GIT_WORK_TREE="$lk_o"; export GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE; run_leak "$r")
e0=$(lk_report 1 'LEAK [fail] own-only.md line(s): 1')
[ "$e0" = ok ] \
  && report "check-leakage scans its own checkout when git's hook variables name another" ok \
  || report "check-leakage scans its own checkout when git's hook variables name another" no "own-tree=$e0"

# 443. #360 AC5 — with the hooks installed, `git push` is refused before anything is sent when
#      a commit the destination does not hold, a name being published, an annotated tag's
#      message or a blob a tag points at matches. What the destination holds is asked of it,
#      not read from the remote-tracking refs. A refused push leaves the destination as it was.
lk_remote_main() { ( cd "$1" && git rev-parse -q --verify "${2:-refs/heads/main}" ) 2>/dev/null; }
lk_pushed() {  # $1 = the line the report must hold, $2 = the destination, $3 = a ref there that
               # must not exist or move, $4 = its id before. Reads the last lk_git_in.
  [ "$out" != 0 ] || { printf 'pushed'; return; }
  grep -Fxq -e "$1" "$TMP/lkerr" || { printf 'no line <%s>' "$1"; return; }
  grep -q 'The push is refused' "$TMP/lkerr" || { printf 'not said to be refused'; return; }
  cat "$TMP/lkout" "$TMP/lkerr" | LC_ALL=C grep -qai -e 'zq_' && { printf 'the matched text is printed'; return; }
  [ "$(lk_remote_main "$2" "$3")" = "${4-}" ] || { printf 'the destination changed'; return; }
  printf ok
}
fixture lk_p hook_repo lkg-p-push; out=$(lk_install "$lk_p")
lk_d="$TMP/lkg-p-remote.git"; git init -q --bare -b main "$lk_d" >/dev/null 2>&1
out=$(lk_git_in "$lk_p" remote add origin "$lk_d")

# The control: clean commits, a clean branch name and a clean annotated tag are pushed.
printf 'one\n' > "$lk_p/a.md"; out=$(lk_git_in "$lk_p" add a.md); out=$(lk_git_in "$lk_p" commit -qm one)
out=$(lk_git_in "$lk_p" push -q origin main); p0=ok
[ "$out" = 0 ] && [ "$(lk_remote_main "$lk_d")" = "$(lk_head "$lk_p")" ] || p0="exit=$out"
out=$(lk_git_in "$lk_p" tag -a v1 -m 'a clean tag'); out=$(lk_git_in "$lk_p" push -q origin v1); [ "$out" = 0 ] || p0="$p0+tag-exit=$out"
out=$(lk_git_in "$lk_p" push -q origin HEAD:refs/heads/another); [ "$out" = 0 ] || p0="$p0+branch-exit=$out"
lk_tip=$(lk_remote_main "$lk_d")

# A line one commit adds and the next removes, both made past the commit hooks.
printf 'clean\nZq_Exact\n' > "$lk_p/b.md"; out=$(lk_git_in "$lk_p" add b.md); out=$(lk_git_in "$lk_p" commit -q --no-verify -m adds)
lk_s=$(lk_id "$lk_p")
printf 'clean\n' > "$lk_p/b.md"; out=$(lk_git_in "$lk_p" add b.md); out=$(lk_git_in "$lk_p" commit -q --no-verify -m removes)
out=$(lk_git_in "$lk_p" push -q origin main)
p1=$(lk_pushed "LEAK [fail] commit $lk_s, b.md line(s): 2" "$lk_d" refs/heads/main "$lk_tip")
# The same commits under a new name are as unpublished as under the old one.
out=$(lk_git_in "$lk_p" push -q origin HEAD:refs/heads/elsewhere)
p1="$p1 $(lk_pushed "LEAK [fail] commit $lk_s, b.md line(s): 2" "$lk_d" refs/heads/elsewhere)"
out=$(lk_git_in "$lk_p" reset -q --hard "$lk_tip")

# The name being published, which is the destination's name and not the local one.
out=$(lk_git_in "$lk_p" push -q origin main:refs/heads/a-Zq_Exact-branch)
p2=$(lk_pushed 'LEAK [fail] ref number(s) in the list: 1' "$lk_d" refs/heads/a-Zq_Exact-branch)
out=$(lk_git_in "$lk_p" tag zq_fold-tag); out=$(lk_git_in "$lk_p" push -q origin zq_fold-tag)
p2="$p2 $(lk_pushed 'LEAK [fail ignore-case] ref number(s) in the list: 1' "$lk_d" refs/tags/zq_fold-tag)"

# The message of every tag in a chain, when only the outermost is pushed. Each tag gives the
# name it carries, its message, and an empty line before the next.
out=$(lk_git_in "$lk_p" tag -a inner -m 'an inner tag holding Zq_Exact'); out=$(lk_git_in "$lk_p" tag -a outer -m 'outer' inner)
out=$(lk_git_in "$lk_p" push -q origin outer)
p3=$(lk_pushed 'LEAK [fail] input line(s): 5' "$lk_d" refs/tags/outer)

# A tag that points at a blob publishes the blob, and one that points at a tree is refused.
lk_o=$(cd "$lk_p" && printf 'clean\nZq_Exact\n' | git hash-object -w --stdin)
out=$(lk_git_in "$lk_p" tag a-blob "$lk_o"); out=$(lk_git_in "$lk_p" push -q origin a-blob)
p4=$(lk_pushed 'LEAK [fail] input line(s): 2' "$lk_d" refs/tags/a-blob)
out=$(lk_git_in "$lk_p" tag a-tree 'HEAD^{tree}'); out=$(lk_git_in "$lk_p" push -q origin a-tree)
[ "$out" != 0 ] && grep -q 'a tag being pushed points at a tree' "$TMP/lkerr" \
  && [ -z "$(lk_remote_main "$lk_d" refs/tags/a-tree)" ] && p5=ok || p5="exit=$out"

# A remote that fetches from one place and pushes to another: the commit is in the place it
# fetches from, so the remote-tracking refs hold it, and the place it pushes to does not.
lk_f="$TMP/lkg-p-fetched.git"; git init -q --bare -b main "$lk_f" >/dev/null 2>&1
lk_e="$TMP/lkg-p-empty.git"; git init -q --bare -b main "$lk_e" >/dev/null 2>&1
printf 'Zq_Exact\n' > "$lk_p/c.md"; out=$(lk_git_in "$lk_p" add c.md); out=$(lk_git_in "$lk_p" commit -q --no-verify -m 'held elsewhere')
lk_s=$(lk_id "$lk_p")
out=$(lk_git_in "$lk_p" push -q --no-verify "$lk_f" main)
out=$(lk_git_in "$lk_p" remote add two "$lk_f"); out=$(lk_git_in "$lk_p" config remote.two.pushurl "$lk_e")
out=$(lk_git_in "$lk_p" fetch -q two)
out=$(lk_git_in "$lk_p" push -q two main)
p6=$(lk_pushed "LEAK [fail] commit $lk_s, c.md line(s): 1" "$lk_e" refs/heads/main)

# A destination whose history was rewritten since the last fetch: the remote-tracking ref still
# lists the old commits, and a branch built on them would put them back.
out=$(lk_git_in "$lk_p" push -q --no-verify origin main); out=$(lk_git_in "$lk_p" fetch -q origin)
# What the destination already holds is not this push's: a clean commit on top of it goes through.
printf 'on top\n' > "$lk_p/top.md"; out=$(lk_git_in "$lk_p" add top.md); out=$(lk_git_in "$lk_p" commit -qm 'on top')
out=$(lk_git_in "$lk_p" push -q origin main); [ "$out" = 0 ] && p12=ok || p12="exit=$out"
out=$(lk_git_in "$lk_d" update-ref refs/heads/main "$lk_tip")
out=$(lk_git_in "$lk_p" checkout -qb built-on-old); printf 'later\n' > "$lk_p/d.md"
out=$(lk_git_in "$lk_p" add d.md); out=$(lk_git_in "$lk_p" commit -qm later)
out=$(lk_git_in "$lk_p" push -q origin built-on-old)
p7=$(lk_pushed "LEAK [fail] commit $lk_s, c.md line(s): 1" "$lk_d" refs/heads/built-on-old)

# Deleting a ref publishes nothing, whatever its name.
out=$(lk_git_in "$lk_p" push -q --no-verify origin "$lk_tip:refs/heads/zq_fold-old-name")
out=$(lk_git_in "$lk_p" push -q origin :refs/heads/zq_fold-old-name)
[ "$out" = 0 ] && [ -z "$(lk_remote_main "$lk_d" refs/heads/zq_fold-old-name)" ] && p8=ok || p8="exit=$out"

# The hook run as git runs it, with a destination that cannot be asked, and with nothing to push.
lk_pre_push() {  # $1 = the url, then nothing; standard input is git's lines. Prints the status.
  ( cd "$lk_p" || exit
    unset GIT_INDEX_FILE GIT_WORK_TREE GIT_PREFIX XDG_CONFIG_HOME
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 HOME="$TMP/lkg-home" GATE_SDD_LEAKAGE_PATTERNS="$LKG_PAT" \
    sh scripts/git-hooks/pre-push.sh origin "$1" >"$TMP/lkout" 2>"$TMP/lkerr"; printf '%s' "$?" )
}
out=$(printf 'refs/heads/main %s refs/heads/main %s\n' "$lk_tip" "$lk_tip" | lk_pre_push "$TMP/lkg-p-no-such-remote.git")
[ "$out" = 1 ] && grep -q 'the destination could not be asked what it holds' "$TMP/lkerr" && p9=ok || p9="exit=$out"
out=$(lk_pre_push "$lk_d" </dev/null); [ "$out" = 0 ] && p10=ok || p10="exit=$out"

# A pattern file that cannot be loaded refuses the push.
out=$(lk_git_in "$lk_p" checkout -q main); out=$(lk_git_in "$lk_p" reset -q --hard "$lk_tip")
printf 'two\n' > "$lk_p/e.md"; out=$(lk_git_in "$lk_p" add e.md); out=$(lk_git_in "$lk_p" commit -qm two)
out=$(LK_PAT="$TMP/lkg-p-absent" lk_git_in "$lk_p" push -q origin main)
[ "$out" != 0 ] && grep -q 'the private patterns were not loaded' "$TMP/lkerr" \
  && [ "$(lk_remote_main "$lk_d")" = "$lk_tip" ] && p11=ok || p11="exit=$out"
out=$(lk_git_in "$lk_p" push -q origin main); [ "$out" = 0 ] || p11="$p11+then-clean-exit=$out"

[ "$p0 $p3 $p4 $p5 $p6 $p7 $p8 $p9 $p10 $p11 $p12" = "ok ok ok ok ok ok ok ok ok ok ok" ] && [ "$p1" = "ok ok" ] && [ "$p2" = "ok ok" ] \
  && report "the pre-push hook refuses commits, names, tag messages and tagged blobs the destination does not hold" ok \
  || report "the pre-push hook refuses commits, names, tag messages and tagged blobs the destination does not hold" no \
     "clean=$p0 removed-line=$p1 names=$p2 nested-tags=$p3 tagged-blob=$p4 tagged-tree=$p5 push-url=$p6 rewritten-destination=$p7 already-held=$p12 deletion=$p8 unreachable-destination=$p9 nothing-to-push=$p10 no-patterns=$p11"

# 444. #360 AC7 — the working-tree scan fails in a clone whose hooks are not the installed ones,
#      because a hook that is absent is silent: none installed, one missing, one that cannot
#      run, one that was edited, an older shim than this checkout's, a file that is no shim,
#      core.hooksPath set, and a checkout with no hook scripts to compare with. A newer shim
#      than this checkout's passes, so worktrees on different versions do not block each other.
lk_hooks() {  # $1 = repo, $2 = the fault's words; `-` when the run must pass. Prints ok, or what is wrong.
  out=$(run_leak "$1"); all=$(cat "$TMP/lkout" "$TMP/lkerr")
  if [ "$2" = - ]; then
    [ "$out" = 0 ] && grep -q 'file(s) scanned, private patterns loaded' "$TMP/lkout" && printf ok || printf 'exit=%s' "$out"
    return
  fi
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *'the leak hooks of this clone are not installed as this checkout has them'*) ;; *) printf 'not refused for its hooks'; return ;; esac
  case "$all" in *"$2"*) ;; *) printf 'fault not named'; return ;; esac
  case "$all" in *'sh scripts/install-git-hooks.sh'*) ;; *) printf 'installer not named'; return ;; esac
  printf ok
}
fixture lk_c hook_repo lkg-y-hooks
y0=$(lk_hooks "$lk_c" 'commit-msg is not installed')
out=$(lk_install "$lk_c"); y1=$(lk_hooks "$lk_c" -)

rm "$lk_c/.git/hooks/pre-push"; y2=$(lk_hooks "$lk_c" 'pre-push is not installed')
out=$(lk_install "$lk_c"); chmod -x "$lk_c/.git/hooks/pre-commit"; y3=$(lk_hooks "$lk_c" 'pre-commit is not executable')
out=$(lk_install "$lk_c"); printf '# a line of its own\n' >> "$lk_c/.git/hooks/commit-msg"
y4=$(lk_hooks "$lk_c" 'commit-msg differs from scripts/git-hooks/shim.sh')
sed 's/^# gate-sdd-shim [0-9]*$/# gate-sdd-shim 0/' "$ROOT/scripts/git-hooks/shim.sh" > "$lk_c/.git/hooks/commit-msg"
y5=$(lk_hooks "$lk_c" 'commit-msg is shim version 0, older than this checkout')
printf '#!/bin/sh\nexit 0\n' > "$lk_c/.git/hooks/commit-msg"; y6=$(lk_hooks "$lk_c" 'commit-msg is not the shim')
out=$(lk_install "$lk_c" 2>/dev/null); cp "$ROOT/scripts/git-hooks/shim.sh" "$lk_c/.git/hooks/commit-msg"; y7=$(lk_hooks "$lk_c" -)
( cd "$lk_c" && git config core.hooksPath elsewhere ) >/dev/null 2>&1
y8=$(lk_hooks "$lk_c" 'core.hooksPath is set'); ( cd "$lk_c" && git config --unset core.hooksPath ) >/dev/null 2>&1

# A newer shim is installed than this checkout holds: it passes. The mirror is the older one above.
for lk_n in $LKG_HOOKS; do
  sed 's/^# gate-sdd-shim [0-9]*$/# gate-sdd-shim 999/' "$ROOT/scripts/git-hooks/shim.sh" > "$lk_c/.git/hooks/$lk_n"
done
y9=$(lk_hooks "$lk_c" -)

# Two worktrees of one clone on different versions: the one behind passes, and the one ahead
# is told to install.
fixture lk_c hook_repo lkg-y-two; out=$(lk_install "$lk_c")
out=$(lk_git_in "$lk_c" worktree add -q "$TMP/lkg-y-ahead" -b ahead)
sed 's/^# gate-sdd-shim [0-9]*$/# gate-sdd-shim 999/' "$ROOT/scripts/git-hooks/shim.sh" > "$TMP/lkg-y-ahead/scripts/git-hooks/shim.sh"
y10="$(lk_hooks "$lk_c" -) $(lk_hooks "$TMP/lkg-y-ahead" 'older than this checkout')"

# A checkout with no hook scripts has nothing to compare the installed ones with.
fixture r leak_repo lkg-y-none; rm -rf "$r/scripts/git-hooks"
y11=$(lk_hooks "$r" 'this checkout holds no scripts/git-hooks/shim.sh')

[ "$y0 $y1 $y2 $y3 $y4 $y5 $y6 $y7 $y8 $y9 $y11" = "ok ok ok ok ok ok ok ok ok ok ok" ] && [ "$y10" = "ok ok" ] \
  && report "check-leakage fails in a clone whose leak hooks are not installed as its checkout has them" ok \
  || report "check-leakage fails in a clone whose leak hooks are not installed as its checkout has them" no \
     "none=$y0 installed=$y1 one-missing=$y2 not-executable=$y3 edited=$y4 older=$y5 not-a-shim=$y6 restored=$y7 hooks-path=$y8 newer=$y9 two-worktrees=$y10 no-scripts=$y11"

# 445. #360 AC8 — `--no-hook-check` exempts a run from that refusal, for CI, which has no clone to
#      commit from. The CI step's one working-tree run carries it. The `- Validators:` line and
#      the hook scripts do not, nor the gh guard's (#361): a turn end or a hook that took the exemption
#      would hide an absent hook.
fixture lk_c hook_repo lkg-y-exempt
out=$(run_leak "$lk_c" "" "" "" --no-hook-check)
[ "$out" = 0 ] && grep -q 'file(s) scanned, private patterns loaded' "$TMP/lkout" && v0=ok || v0="exit=$out"
out=$(run_leak "$lk_c" - "" "" --public-only --no-hook-check); [ "$out" = 0 ] || v0="$v0+public-only-exit=$out"
lk_r=$lk_c
v1="$(lk_refused --no-hook-check --no-hook-check) $(lk_refused --no-hook-check zq_more)"
v2=ok
[ "$(grep -c 'check-leakage\.sh \$tier --no-hook-check ' "$TMP/lkg-step.sh")" = 1 ] || v2="not one exempted working-tree run"
grep 'check-leakage\.sh' "$TMP/lkg-step.sh" | grep -v -e '--no-hook-check' | grep -qv -e ' --commits ' -e ' --refs ' -e ' --text ' \
  && v2="$v2+a working-tree run without the exemption"
v3=ok
grep -q -e '--no-hook-check' "$ROOT/.steering/tech.md" && v3="in .steering/tech.md"
cat "$ROOT"/scripts/git-hooks/*.sh "$ROOT/scripts/install-git-hooks.sh" "$ROOT"/hooks/*.sh \
  "$ROOT"/scripts/claude-hooks/* "$ROOT/scripts/install-gh-hook.sh" | grep -q -e '--no-hook-check' && v3="$v3+in a hook script"

[ "$v0 $v1 $v2 $v3" = "ok ok ok ok ok" ] \
  && report "--no-hook-check exempts a run, is on CI's working-tree run, and is on no validator line or hook" ok \
  || report "--no-hook-check exempts a run, is on CI's working-tree run, and is on no validator line or hook" no \
     "exempt=$v0 grammar=$v1 ci-step=$v2 pinned-out=$v3"

# 446. #360 AC9 — CI's `Leakage guard` step also scans what the event publishes. For a pull
#      request: the commits it adds, its branch name, and its title and body, which the step
#      reads from the runner's event file and never prints. For a push: the commits pushed,
#      and the whole history when the push was forced or its old tip is not in the checkout.
#      A fork's pull request gets the public tier over the same inputs.
lk_payload() {  # $1 = branch, $2 = title, $3 = body as JSON holds it. Prints the event file's path.
  printf '{"pull_request": {"head": {"ref": "%s"}, "title": "%s", "body": %s}}\n' "$1" "$2" "$3" > "$TMP/lkg-payload.json"
  printf '%s' "$TMP/lkg-payload.json"
}
lk_pr() {  # $1 = repo, $2 = FROM_FORK, $3 = the secret, $4 = base, then lk_payload's three. Prints
           # run_step's status for a pull request of HEAD onto $4.
  lk_r=$1; lk_ff=$2; lk_sec=$3; lk_b=$4; shift 4
  LK_EVENT=pull_request LK_HEAD=$(lk_head "$lk_r") LK_BASE=$(cd "$lk_r" && git rev-parse "$lk_b") \
    LK_PAYLOAD=$(lk_payload "$@") run_step "$lk_r" "$lk_ff" "$lk_sec"
}
fixture r leak_repo lkg-v-pr; lk_base=$(lk_head "$r")
printf 'clean\nZq_Exact\n' > "$r/a.md"; lk_ci "$r" 'adds a line'; lk_s=$(lk_id "$r")
printf 'clean\n' > "$r/a.md"; lk_ci "$r" 'removes it'
printf 'two\n' > "$r/b.md"; lk_ci "$r" 'a clean commit'

# The control: one clean commit, a clean name, a clean title and no body at all.
out=$(lk_pr "$r" false "$LKG_SECRET" HEAD~1 a-branch 'a title' null); u0=ok
[ "$out" = 0 ] || u0="exit=$out"
for want in 'file(s) scanned, private patterns loaded' '1 commit(s) scanned' '1 ref name(s) scanned' '1 line(s) of text scanned'; do
  grep -q -e "$want" "$TMP/lkout" || u0="$u0+no <$want>"
done

# The pull request's commits, where a later one removed the line.
out=$(lk_pr "$r" false "$LKG_SECRET" "$lk_base" a-branch 'a title' '"a body"')
u1=$(lk_report 1 "LEAK [fail] commit $lk_s, a.md line(s): 2")
out=$(lk_pr "$r" false "$LKG_SECRET" HEAD~1 a-Zq_Exact-branch 'a title' '"a body"')
u2=$(lk_report 1 'LEAK [fail] ref number(s) in the list: 1')
out=$(lk_pr "$r" false "$LKG_SECRET" HEAD~1 a-branch 'a title holding zq_FOLD' '"a body\nholding Zq_Exact"')
u3=$(lk_report 1 'LEAK [fail] input line(s): 3' 'LEAK [fail ignore-case] input line(s): 1')

# An event file that cannot be read fails the step: the text was not scanned.
out=$(LK_EVENT=pull_request LK_HEAD=$(lk_head "$r") LK_BASE=$(lk_head "$r") LK_PAYLOAD="$TMP/lkg-no-such-payload" run_step "$r" false "$LKG_SECRET")
[ "$out" = 1 ] && grep -q "::error title=Leakage guard::The event's branch name, title and body could not be read" "$TMP/lkout" \
  && u4=ok || u4="exit=$out"
printf '{"pull_request": {"title": "no head"}}\n' > "$TMP/lkg-payload.json"
out=$(LK_EVENT=pull_request LK_HEAD=$(lk_head "$r") LK_BASE=$(lk_head "$r") LK_PAYLOAD="$TMP/lkg-payload.json" run_step "$r" false "$LKG_SECRET")
[ "$out" = 1 ] || u4="$u4+no-head-exit=$out"

# A fork: the public tier over the commits, the name and the text, with its notice.
out=$(lk_pr "$r" true "" "$lk_base" a-Zq_Exact-branch 'a title holding Zq_Exact' null)
[ "$out" = 0 ] && grep -q '3 commit(s) scanned, private patterns not run' "$TMP/lkout" && u5=ok || u5="exit=$out"
u5="$u5$(lk_noticed)"
out=$(lk_pr "$r" true "" HEAD~1 "a-$LKG_ID-branch" 'a title' null)
u6="$(lk_report 1 'LEAK [public] ref number(s) in the list: 1')$(lk_noticed)"

# A push: the commits between the old tip and the new one, and no event file is read.
out=$(LK_BEFORE=$(cd "$r" && git rev-parse HEAD~1) run_step "$r" false "$LKG_SECRET"); [ "$out" = 0 ] && u7=ok || u7="exit=$out"
out=$(LK_BEFORE=$lk_base run_step "$r" false "$LKG_SECRET")
u7="$u7 $(lk_report 1 "LEAK [fail] commit $lk_s, a.md line(s): 2")"
# Forced, or from a tip the checkout does not hold: the whole history, which holds the line.
out=$(LK_BEFORE=$(cd "$r" && git rev-parse HEAD~1) LK_FORCED=true run_step "$r" false "$LKG_SECRET")
u8=$(lk_report 1 "LEAK [fail] commit $lk_s, a.md line(s): 2")
out=$(LK_BEFORE=0000000000000000000000000000000000000000 run_step "$r" false "$LKG_SECRET")
u8="$u8 $(lk_report 1 "LEAK [fail] commit $lk_s, a.md line(s): 2")"

# An event the step has no commit set for fails it.
out=$(LK_EVENT=workflow_dispatch run_step "$r" false "$LKG_SECRET")
[ "$out" = 1 ] && grep -q '::error title=Leakage guard::This step has no commit set for the event' "$TMP/lkout" && u9=ok || u9="exit=$out"

# The workflow runs again when a pull request's title or body changes, and a newer run of the
# same pull request replaces an older one.
u10=ok
grep -Fxq -e '    types: [opened, synchronize, reopened, edited]' "$ROOT/.github/workflows/ci.yml" || u10="no edited trigger"
grep -Fxq -e '  cancel-in-progress: true' "$ROOT/.github/workflows/ci.yml" || u10="$u10+no-concurrency"

[ "$u0 $u1 $u2 $u3 $u4 $u5 $u6 $u9 $u10" = "ok ok ok ok ok ok ok ok ok" ] && [ "$u7" = "ok ok" ] && [ "$u8" = "ok ok" ] \
  && report "CI's leakage step scans a pull request's commits, branch name, title and body, and a push's commits" ok \
  || report "CI's leakage step scans a pull request's commits, branch name, title and body, and a push's commits" no \
     "clean=$u0 commits=$u1 branch=$u2 title-and-body=$u3 no-event-file=$u4 fork=$u5 fork-public-hit=$u6 push=$u7 forced-or-unknown-tip=$u8 other-event=$u9 trigger=$u10"

# 447. #360 — refusals and seams the first review found with no case. Each half names the one
#      check it holds.
LKG_PAT2="$TMP/lkg-patterns-anchored"; printf '%s\n' '[fail]' '^Zq_Start' 'Zq_End$' > "$LKG_PAT2"

# --staged, when git cannot list what is staged: an empty listing is not "nothing is staged".
fixture r leak_repo lkg-z-staged; printf 'Zq_Exact\n' > "$r/note.md"; lk_stage "$r" note.md
fixture lk_s lk_git diff diff
out=$(PATH="$lk_s:$PATH"; export PATH; run_leak "$r" "" "" "" --staged)
[ "$out" = 1 ] && grep -q 'git could not list what is staged' "$TMP/lkerr" && z0=ok || z0="exit=$out"
case "$(cat "$TMP/lkout")" in *clean*) z0="$z0+says-clean" ;; esac

# --commits, over a commit that adds a path git quotes.
fixture r leak_repo lkg-z-quoted; printf 'nothing to see\n' > "$r/a\"q.md"; lk_ci "$r" 'a quoted path'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1)
[ "$out" = 1 ] && grep -q 'git quotes a path of these commits' "$TMP/lkerr" && z1=ok || z1="exit=$out"

# --commits takes revisions and no path: a word after them is a revision git cannot resolve,
# not a limit on which commits are read.
fixture r leak_repo lkg-z-path; printf 'Zq_Exact\n' > "$r/a.md"; lk_ci "$r" 'adds it'
out=$(run_leak "$r" "" "" "" --commits HEAD --not HEAD~1 scripts)
[ "$out" = 1 ] && grep -q 'git could not resolve the revisions' "$TMP/lkerr" && z2=ok || z2="exit=$out"
case "$(cat "$TMP/lkout")" in *clean*) z2="$z2+says-clean" ;; esac

# core.hooksPath set to nothing still sends git elsewhere: it reads as a value, not as unset.
fixture lk_c hook_repo lkg-z-hookspath; out=$(lk_install "$lk_c")
( cd "$lk_c" && git config core.hooksPath "" ) >/dev/null 2>&1
z3=$(lk_hooks "$lk_c" 'core.hooksPath is set')
out=$(lk_install "$lk_c"); [ "$out" = 1 ] && grep -q 'core.hooksPath is set' "$TMP/lkerr" || z3="$z3+installer-exit=$out"

# A checkout whose scripts/git-hooks holds the shim and no hook script has compared nothing.
fixture lk_c hook_repo lkg-z-shim-only; out=$(lk_install "$lk_c")
for lk_n in $LKG_HOOKS; do rm -f "$lk_c/scripts/git-hooks/$lk_n.sh"; done
z4=$(lk_hooks "$lk_c" 'this checkout holds no hook script under scripts/git-hooks')

# A run that did not check the hooks says so on its clean line: outside a repository, and
# under --no-hook-check. A run that checked them does not.
out=$(run_leak "$TMP/lkg-x-nogit"); z5=ok
[ "$out" = 0 ] && grep -q 'private patterns loaded, hooks not checked$' "$TMP/lkout" || z5="no-repository-exit=$out"
fixture lk_c hook_repo lkg-z-said; out=$(run_leak "$lk_c" "" "" "" --no-hook-check)
[ "$out" = 0 ] && grep -q 'private patterns loaded, hooks not checked$' "$TMP/lkout" || z5="$z5+exempt-exit=$out"
out=$(lk_install "$lk_c"); out=$(run_leak "$lk_c")
[ "$out" = 0 ] && ! grep -q 'hooks not checked' "$TMP/lkout" || z5="$z5+checked-exit=$out"

# GIT_COMMON_DIR does not point the check at another clone's hooks.
fixture lk_o hook_repo lkg-z-elsewhere; out=$(lk_install "$lk_o")
fixture lk_c hook_repo lkg-z-own
out=$(GIT_COMMON_DIR="$lk_o/.git"; export GIT_COMMON_DIR; run_leak "$lk_c")
[ "$out" = 1 ] && grep -q 'commit-msg is not installed' "$TMP/lkerr" && z6=ok || z6="exit=$out"

# pre-push: a tagged blob with no final newline does not join the text that follows it, and a
# tag object's own name is scanned when it is pushed under another.
fixture lk_p hook_repo lkg-z-push; out=$(lk_install "$lk_p")
lk_d="$TMP/lkg-z-remote.git"; git init -q --bare -b main "$lk_d" >/dev/null 2>&1
out=$(lk_git_in "$lk_p" remote add origin "$lk_d")
# Two tagged blobs, so that the second one's first line is what follows the first one's last.
lk_o=$(cd "$lk_p" && printf 'no final newline' | git hash-object -w --stdin)
out=$(lk_git_in "$lk_p" tag a1 "$lk_o")
lk_o=$(cd "$lk_p" && printf 'Zq_Start of a blob\n' | git hash-object -w --stdin)
out=$(lk_git_in "$lk_p" tag a2 "$lk_o")
out=$(LK_PAT="$LKG_PAT2" lk_git_in "$lk_p" push -q origin a1 a2)
[ "$out" != 0 ] && grep -Fxq -e 'LEAK [fail] input line(s): 2' "$TMP/lkerr" && [ -z "$(lk_remote_main "$lk_d" refs/tags/a2)" ] && z7=ok || z7="exit=$out"
out=$(lk_git_in "$lk_p" tag -a a-Zq_Exact-name -m 'a clean message')
out=$(lk_git_in "$lk_p" push -q origin refs/tags/a-Zq_Exact-name:refs/tags/other)
[ "$out" != 0 ] && grep -q '^LEAK \[fail\] input line(s): ' "$TMP/lkerr" && [ -z "$(lk_remote_main "$lk_d" refs/tags/other)" ] && z8=ok || z8="exit=$out"

# pre-push, when it has nowhere to write what it read: no directory, and a directory whose
# files cannot be written. Neither is a push with nothing in it.
lk_line="refs/heads/main $(lk_head "$lk_p") refs/heads/main 0000000000000000000000000000000000000000"
fixture lk_s lk_shim push-no-tmp 'exit 1'
out=$(printf '%s\n' "$lk_line" | ( PATH="$lk_s:$PATH"; export PATH; lk_pre_push "$lk_d" ))
[ "$out" = 1 ] && grep -q 'mktemp -d made no directory to work in' "$TMP/lkerr" && z10=ok || z10="exit=$out"
fixture lk_s lk_shim push-no-write "mkdir -p '$TMP/lkg-z-work' && ln -s '$TMP/lkg-not-made/file' '$TMP/lkg-z-work/names' || exit 1" \
  "printf '%s\\n' '$TMP/lkg-z-work'"
out=$(printf '%s\n' "$lk_line" | ( PATH="$lk_s:$PATH"; export PATH; lk_pre_push "$lk_d" ))
[ "$out" != 0 ] && grep -q "the hook's temporary directory could not be written" "$TMP/lkerr" && z11=ok || z11="exit=$out"

# An expression anchored at a line's start finds a line a commit adds, as it finds the same
# line staged: the patch's own `+` is not part of the line. By --commits, and by a push.
fixture r leak_repo lkg-z-anchored; printf 'clean\nZq_Start of a line\n' > "$r/a.md"; lk_stage "$r" a.md
out=$(run_leak "$r" "$LKG_PAT2" "" "" --staged); z12=$(lk_report 1 'LEAK [fail] a.md line(s): 2')
lk_ci "$r" 'adds an anchored line'
out=$(run_leak "$r" "$LKG_PAT2" "" "" --commits HEAD --not HEAD~1)
z12="$z12 $(lk_report 1 "LEAK [fail] commit $(lk_id "$r"), a.md line(s): 2")"
printf 'clean\nZq_Start of a line\n' > "$lk_p/anchored.md"; out=$(lk_git_in "$lk_p" add anchored.md)
out=$(lk_git_in "$lk_p" commit -q --no-verify -m 'adds an anchored line')
out=$(LK_PAT="$LKG_PAT2" lk_git_in "$lk_p" push -q origin HEAD:refs/heads/anchored)
[ "$out" != 0 ] && grep -Fxq -e "LEAK [fail] commit $(lk_id "$lk_p"), anchored.md line(s): 2" "$TMP/lkerr" \
  && [ -z "$(lk_remote_main "$lk_d" refs/heads/anchored)" ] && z12="$z12 ok" || z12="$z12 push-exit=$out"

# CI: a title or body with CRLF line ends is scanned as its lines, so an expression that ends
# in `$` still finds the end of one.
fixture r leak_repo lkg-z-crlf; printf 'one\n' > "$r/a.md"; lk_ci "$r" 'a clean commit'
out=$(lk_pr "$r" false "$(base64 < "$LKG_PAT2" | tr -d '\n')" HEAD~1 a-branch 'a title' '"a body\r\nthat ends in Zq_End\r\nand goes on"')
z9=$(lk_report 1 'LEAK [fail] input line(s): 3')

# And a branch or tag name is scanned as the name: `refs/heads/` and `refs/tags/` are where it
# is kept, so an expression anchored at the start finds a name that starts with it.
printf 'refs/heads/main\nrefs/heads/Zq_Start-branch\nrefs/tags/Zq_Start-tag\nrefs/notes/Zq_Start\n' > "$TMP/lkg-in"
out=$(LK_IN="$TMP/lkg-in" run_leak "$r" "$LKG_PAT2" "" "" --refs)
z13=$(lk_report 1 'LEAK [fail] ref number(s) in the list: 2 3')

[ "$z0 $z1 $z2 $z3 $z4 $z5 $z6 $z7 $z8 $z9 $z10 $z11 $z13" = "ok ok ok ok ok ok ok ok ok ok ok ok ok" ] && [ "$z12" = "ok ok ok" ] \
  && report "the leak checks refuse what the first review found uncased, and say when the hooks were not checked" ok \
  || report "the leak checks refuse what the first review found uncased, and say when the hooks were not checked" no \
     "staged-git-fails=$z0 quoted-path-in-commits=$z1 path-after-revisions=$z2 empty-hooks-path=$z3 shim-only=$z4 not-checked-said=$z5 common-dir=$z6 blob-seam=$z7 tag-name=$z8 crlf=$z9 push-no-directory=$z10 push-unwritable=$z11 anchored-added-line=$z12 anchored-ref-name=$z13"

suite_file_ran leakage
