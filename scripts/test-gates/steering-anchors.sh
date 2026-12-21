# --- guards: assets/check-steering-anchors.sh --------------------------------------
#
# Steering carries five machine-read lines. Each is read by a hook with a `sed` whose
# anchor is exact, and a value that fails that anchor produces nothing and no complaint —
# the file still looks right to a human. This repo's own `- Owns:` line was bolded and
# therefore unreadable for a week (#34). These fixtures pin the difference between a line
# that is ABSENT, which is legitimate, and one that is PRESENT and unparseable, which is not.

# $1 = repo name, $2 = the literal Owns line to write (or empty to omit it)
anchor_repo() {
  r="$TMP/$1"; mkdir -p "$r/.steering" "$r/hooks" "$r/assets"
  cp "$ROOT/hooks/gate-lib.sh" "$r/hooks/"
  cp "$ROOT/assets/check-steering-anchors.sh" "$r/assets/"
  printf -- '- Validators: true\n- Reviewer: r\n- Source globs: :(glob)**/*.txt\n- Docs: docs/\n' > "$r/.steering/tech.md"
  printf '# Product\n\n' > "$r/.steering/product.md"
  [ -n "$2" ] && printf '%s\n' "$2" >> "$r/.steering/product.md"
  echo "$r"
}
# Prints the bare exit code, NOT "exit=$?". A case glob of *"exit=1"* also matches
# "exit=127" — what sh returns for a missing script — so the first draft of case 23 reported
# ok while the script did not exist.
#
# THREE older uses of that glob remain, at :372, :384 and :436. They are safe, but not for the
# reason first written here: "the subject always exists" does not hold, since a python3 that
# is missing (127) or that dies on a traceback (1) both satisfy the glob. What saves them is
# that each is corroborated by an assertion a crash cannot satisfy — a stderr substring, or a
# paired *"exit=0"* test. Copy the glob into a case with no corroborator and it breaks again.
# stdout is discarded as well as captured stderr: the success line would otherwise be
# concatenated with the exit code, so `out` read "…all readable0" and every equality test
# failed. Case 23 hid it, because a failing run prints nothing to stdout.
run_anchors() { ( cd "$1" && sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" ) }

# 23. A bolded anchor is present and unparseable -> fail, naming anchor and file.
fixture r anchor_repo anc-bold '- **Owns: gates never fail open.**'
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"Owns"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"product.md"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a bolded steering anchor fails, naming anchor and file" ok \
  || report "a bolded steering anchor fails, naming anchor and file" no "exit=$c1 anchor=$c2 file=$c3"

# 24. A correctly written anchor passes, and an absent optional one does not fail.
#
# Absence is legitimate — a project may have no `Docs` line at all — so failing on it would
# fire on a configuration the harness supports, which is how a guard earns being deleted.
fixture r anchor_repo anc-ok '- Owns: gates never fail open.'
out=$(run_anchors "$r")
[ "$out" = "0" ] && c1=ok || c1=no
fixture r anchor_repo anc-absent ''          # no Owns line at all
out=$(run_anchors "$r")
[ "$out" = "0" ] && c2=ok || c2=no
[ "$c1$c2" = "okok" ] && report "a readable anchor passes and an absent one is not a failure" ok \
  || report "a readable anchor passes and an absent one is not a failure" no "readable=$c1 absent=$c2"

# 25. The check must FAIL, not skip, when it cannot find gate-lib.sh.
#
# AC7, and the reason it is a criterion: locating gate-lib.sh is the problem that produced
# #16, and this script ships into every project. A guard that reports success because it
# could not find its own dependency is the exact bug it exists to prevent.
fixture r anchor_repo anc-nolib '- **Owns: bolded.**'
rm -f "$r/hooks/gate-lib.sh"
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"cannot find gate-lib.sh"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "missing gate-lib.sh fails rather than skipping" ok \
  || report "missing gate-lib.sh fails rather than skipping" no "exit=$c1 msg=$c2"

# 26. The digest emits the quality anchor, and emits nothing on stderr.
#
# There was no case for steering-digest.sh at all, which is why migrating its reader to
# gate_steering_value broke it invisibly: the file did not source gate-lib.sh, so the call
# was to an undefined function and the anchor silently vanished — the exact failure #34 is
# about, reintroduced by #34's own fix. The case-list diff could not catch it because the
# suite had nothing to say about this hook.
fixture r anchor_repo dg-anchor '- Owns: gates never fail open'
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"owns gates never fail open"*) c1=ok ;; *) c1=no ;; esac
[ -s "$TMP/dgerr" ] && c2=no || c2=ok
[ "$c1$c2" = "okok" ] && report "the digest emits the quality anchor, with clean stderr" ok \
  || report "the digest emits the quality anchor, with clean stderr" no "anchor=$c1 clean-stderr=$c2"

# 27. An absent optional anchor must stay silent even when the file mentions the key in prose.
#
# The loose match has to be sloppier than the reader — it must still see `- **Owns:` — but not
# so sloppy that ordinary prose trips it. Unanchored, `Docs *:` matched "docs:" inside this
# repo's own commit-convention paragraph, so deleting a legitimately optional `- Docs:` line
# would have failed the guard while pointing at prose. There was no case for that.
fixture r anchor_repo anc-prose '- Owns: gates never fail open'
printf -- '- Validators: true\n- Reviewer: r\n\nConventional commits — `feat:`, `docs:`, `chore:` — imperative.\n' > "$r/.steering/tech.md"
out=$(run_anchors "$r")
[ "$out" = "0" ] && report "prose containing an anchor key does not false-block" ok \
  || report "prose containing an anchor key does not false-block" no "exit=$out"

# 28. No steering at all -> pass, but NOT in the wording of a run that checked something.
#
# #16's exact shape, in the guard whose own AC7 exists because of #16. Exit 0 is right — the
# guard may be installed before init writes steering — but a success-shaped sentence
# is a sentence that cannot be told apart from a real verification.
fixture r anchor_repo anc-nosteering ''; rm -rf "$r/.steering"
out=$(run_anchors "$r")
o=$( cd "$r" && sh assets/check-steering-anchors.sh 2>/dev/null )
[ "$out" = "0" ] && c1=ok || c1=no
case "$o" in *"nothing was checked"*) c2=ok ;; *) c2=no ;; esac
case "$o" in *"anchor(s) resolved"*) c3=no ;; *) c3=ok ;; esac   # the wording the success path uses TODAY
[ "$c1$c2$c3" = "okokok" ] && report "no steering passes with wording distinct from a real check" ok \
  || report "no steering passes with wording distinct from a real check" no "exit=$c1 distinct=$c2 not-success-wording=$c3"

# 29. A gate-lib.sh that predates the shared reader must fail with the RIGHT diagnosis.
#
# init copies this asset into projects whose gate-lib.sh may be older. Without this the script
# fails closed — correct — while reporting every correctly written anchor as unparseable, which
# sends the author to edit steering that is fine. A guard with a wrong diagnosis gets removed.
fixture r anchor_repo anc-stalelib '- Owns: x'
python3 - "$r" <<'PYEOF'
import pathlib, sys
src = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").read_text()  # the fixture's own copy, not cwd's
i = src.index("# Read one machine-read value out of a steering file.")
j = src.index("\n}\n", src.index("gate_steering_value()")) + 3
pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").write_text(src[:i] + src[j:])
PYEOF
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"predates the shared reader"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a stale gate-lib.sh fails with the right diagnosis" ok \
  || report "a stale gate-lib.sh fails with the right diagnosis" no "exit=$c1 msg=$c2"

# 29b. `- Target:` joins the anchors, because it is read with the same exact expression.
#
# #141 AC10. The table is hand-maintained, so a new machine-read line that is not added to it
# is unguarded: `- **Target: full**` yields nothing, `check-document-set.py` sees no target and
# falls back to the generic wording, and the operator's answer is silently discarded. That is
# #34 exactly, reached through the line added to prevent a different silent discard.
fixture r anchor_repo anc-tgt-bold '- Owns: x'
printf -- '- **Target: full**\n' >> "$r/.steering/tech.md"
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"Target"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"tech.md"*) c3=ok ;; *) c3=no ;; esac

# Correctly written passes — otherwise "bolded fails" is satisfiable by a row that rejects the
# key outright, and every project writing the line properly would be blocked by it.
fixture r anchor_repo anc-tgt-ok '- Owns: x'
printf -- '- Target: full\n' >> "$r/.steering/tech.md"
out=$(run_anchors "$r"); [ "$out" = "0" ] && c4=ok || c4=no

# Absent stays legitimate. The line is optional by design — it is meaningless outside the
# bootstrap window — and a guard that demanded it would fire on every settled project.
fixture r anchor_repo anc-tgt-absent '- Owns: x'
out=$(run_anchors "$r"); [ "$out" = "0" ] && c5=ok || c5=no

[ "$c1$c2$c3$c4$c5" = "okokokokok" ] \
  && report "a bolded Target fails the anchor guard, a plain one passes, an absent one is silent" ok \
  || report "a bolded Target fails the anchor guard, a plain one passes, an absent one is silent" no \
     "bold-red=$c1 names-key=$c2 names-file=$c3 plain-green=$c4 absent-green=$c5"

# 30. ANCHORS must not fall behind the hooks it mirrors.
#
# G-8: a guard's list is part of the guard, and "N of M anchor(s) resolved" reads the
# same whether the hooks have five anchors or six. Deriving the table would be worse; detecting
# drift is not. Every call site passes literal arguments, so they can be compared.
declared=$(sed -n 's/^\.steering\/[a-z]*\.md|//p' "$ROOT/assets/check-steering-anchors.sh" | sort -u)
# The `s/"\$1"//` clause that used to be here could never match — grep's [A-Za-z ] class
# excludes the quote — so it read as though the steer() wrapper were handled while the wrapper
# was silently dropped instead. The wrapper is gone; every call site is literal.
# `gate_steering_[a-z]*`, not the one function: quality-gate.sh reads Validators through
# gate_steering_read since #39, and a pattern naming only gate_steering_value silently shrank
# the population this case compares — the detector stopping detecting, which is #39's own
# subject. The glob also covers the next sibling reader without anyone remembering to add it.
# Comments stripped first, so prose naming a reader is not mistaken for a call site.
used=$(sed 's/#.*//' "$ROOT"/hooks/*.sh \
       | grep -ho "gate_steering_[a-z]* [^ ]* '\?[A-Za-z ]*'\?" \
       | sed "s/.*gate_steering_[a-z]* [^ ]* //; s/'//g" | grep -v '^$' | sort -u)
# The relation is containment, not equality. ANCHORS may legitimately hold more than the hooks
# read — `Docs` is consumed by skills and no hook touches it — and that is not drift. Drift is
# a hook reading an anchor the table does not cover, which is the direction that makes
# the success line certify something unchecked. Asserting equality here failed on `Docs` and
# would have taught the next person to delete it.
# `|| true` only, and no fallback. The first version had `|| comm -23 <(...) <(...)` as a
# defensive alternative; process substitution is not POSIX, and under `sh` it made the whole
# substitution yield nothing — so the case could not fail, and a mutation adding an uncovered
# anchor still reported ok. An untested fallback disabled the test it was guarding.
missing=$(echo "$used" | grep -vxF "$declared" || true)
# An empty `used` makes the comparison vacuous: `echo "" | grep -vxF` emits nothing, `missing`
# is empty, and the case reports ok having compared nothing. Any reformatting of the call sites
# — a variable key, a line break, a rename — would turn this detector off silently rather than
# red. That is the same shape as the untested fallback removed from this case last round.
if [ -z "$used" ]; then
  report "every anchor a hook reads is covered by the ANCHORS table" no "call-site extraction matched nothing"
elif [ -z "$missing" ]; then report "every anchor a hook reads is covered by the ANCHORS table" ok
else report "every anchor a hook reads is covered by the ANCHORS table" no "uncovered: $(echo "$missing" | tr '\n' ',')"; fi

# 31. A gate-lib.sh predating the shared reader must BLOCK the quality gate, not pass it.
#
# The migration to gate_steering_value created this: `set -u` does not catch an undefined
# FUNCTION, so a stale library made the validator read return empty, the "nothing configured"
# branch fire, and the gate exit 0 having run nothing. A fail-open introduced by the change
# that centralised the reader — and the asset already guarded itself against the same skew,
# which made the gate the unguarded half and the one whose failure is silent.
fixture r qg_repo qg-stalelib
python3 - "$r" <<'PYEOF'
import pathlib, sys
src = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").read_text()
i = src.index("# Read one machine-read value out of a steering file.")
j = src.index("\n}\n", src.index("gate_steering_value()")) + 3
pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").write_text(src[:i] + src[j:])
PYEOF
echo more >> "$r/src.txt"
out=$(run_qg "$r"); err=$(cat "$TMP/qerr")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"predates the shared steering reader"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a stale gate-lib blocks the quality gate rather than passing it" ok \
  || report "a stale gate-lib blocks the quality gate rather than passing it" no "exit=$c1 msg=$c2"

# 32. A steering file that exists but cannot be READ must fail, not read as "anchor absent".
#
# `[ -f ]` tests existence. For a mode-000 file gate_steering_value returns empty (its own
# 2>/dev/null eats the sed error) and the loose grep exits 2 — an ERROR, which `&&` cannot
# distinguish from a non-match — so the anchor was classified absent and the run went on to
# claim "none unreadable" about a file it could not read. Third state, same exit code, same
# sentence, in the guard that exists to keep those apart.
#
# Skipped where chmod does not actually deny access (root, or a filesystem without POSIX
# permissions). A case that cannot fail is worse than no case.
fixture r anchor_repo anc-unreadable '- Owns: x'
chmod 000 "$r/.steering/product.md" 2>/dev/null
if cat "$r/.steering/product.md" >/dev/null 2>&1; then
  chmod 644 "$r/.steering/product.md" 2>/dev/null
  note_skip "anchors/unreadable-product-md" "permissions not enforced here (running as root?)"
else
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  chmod 644 "$r/.steering/product.md" 2>/dev/null
  [ "$out" = "1" ] && c1=ok || c1=no
  case "$err" in *"cannot be read"*) c2=ok ;; *) c2=no ;; esac
  [ "$c1$c2" = "okok" ] && report "an unreadable steering file fails rather than reading as absent" ok \
    || report "an unreadable steering file fails rather than reading as absent" no "exit=$c1 msg=$c2"
fi

# Captures stdout as well, because two of the cases below are about a sentence printed on it.
run_anchors_out() { ( cd "$1" && sh assets/check-steering-anchors.sh >"$TMP/aout" 2>"$TMP/aerr"; printf '%s' "$?" ) }

# 152. An unreadable file is reported once, not once per anchor it carries.
#
# The unreadable-file block sat inside the row loop, so a mode-000 tech.md printed the same
# two lines once for each of its SIX anchors. #34's own review called it right diagnosis,
# buried by volume; it has got worse since, because `- Mode:` and `- Target:` joined the table
# after it was filed. Case 32 cannot see this — product.md carries one anchor, so its block is
# correct by accident. #39.
fixture r anchor_repo anc-unread-once '- Owns: x'
chmod 000 "$r/.steering/tech.md" 2>/dev/null
if cat "$r/.steering/tech.md" >/dev/null 2>&1; then
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  note_skip "anchors/unreadable-tech-md-once" "permissions not enforced here (running as root?)"
else
  out=$(run_anchors "$r")
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  n=$(grep -c "cannot be read" "$TMP/aerr")
  [ "$out" = "1" ] && c1=ok || c1=no
  [ "$n" -eq 1 ] && c2=ok || c2=no
  case "$(cat "$TMP/aerr")" in *"tech.md"*) c3=ok ;; *) c3=no ;; esac
  [ "$c1$c2$c3" = "okokok" ] \
    && report "an unreadable steering file is reported once, not once per anchor" ok \
    || report "an unreadable steering file is reported once, not once per anchor" no \
       "exit=$c1 count=$c2(saw $n) names-file=$c3"
fi

# 153. A .steering/ that cannot be traversed is not a project without steering.
#
# `[ -f ]` needs to stat through the directory, so under a mode-000 .steering/ EVERY anchor
# was classified absent, `present` stayed 0, and the run ended on "no steering files found —
# nothing was checked" at exit 0. A sentence about having looked, printed by a check that
# could not look, in the guard whose whole subject is keeping those apart — and this one is on
# the `- Validators:` line, so it is the turn's own verdict. #39.
#
# The second half is what stops the fix being "fail whenever present is 0": an ABSENT
# .steering/ stays silent and green, because this asset may legitimately be installed before
# init writes steering. Both halves or neither.
fixture r anchor_repo anc-unreach '- Owns: x'
chmod 000 "$r/.steering" 2>/dev/null
if cat "$r/.steering/tech.md" >/dev/null 2>&1; then
  chmod 755 "$r/.steering" 2>/dev/null
  note_skip "anchors/unreachable-steering-dir" "permissions not enforced here (running as root?)"
else
  out=$(run_anchors_out "$r")
  chmod 755 "$r/.steering" 2>/dev/null
  [ "$out" = "1" ] && c1=ok || c1=no
  case "$(cat "$TMP/aout")" in *"nothing was checked"*) c2=no ;; *) c2=ok ;; esac
  case "$(cat "$TMP/aerr")" in *".steering"*) c3=ok ;; *) c3=no ;; esac
  n=$(grep -c "never reached" "$TMP/aerr")
  [ "$n" -eq 1 ] && c4=ok || c4=no

  fixture r anchor_repo anc-absent-steering '- Owns: x'; rm -rf "$r/.steering"
  out=$(run_anchors_out "$r")
  [ "$out" = "0" ] && c5=ok || c5=no
  case "$(cat "$TMP/aout")" in *"nothing was checked"*) c6=ok ;; *) c6=no ;; esac

  [ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] \
    && report "an unreachable .steering/ fails, and an absent one stays silent" ok \
    || report "an unreachable .steering/ fails, and an absent one stays silent" no \
       "unreach-exit=$c1 not-claimed=$c2 names-dir=$c3 once=$c4(saw $n) absent-exit=$c5 absent-msg=$c6"
fi

# 33. A stale gate-lib.sh must degrade the digest visibly, not silently.
#
# The digest has no blocking channel, so it cannot be made loud — but omitting Owns,
# Validators and Reviewer while printing "not found" to stderr is #34's symptom reintroduced
# by #34's fix. A visible line in the digest is the right register for a hook that cannot block.
fixture r anchor_repo dg-stalelib '- Owns: x'
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
python3 - "$r" <<'PYEOF'
import pathlib, sys
src = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").read_text()
i = src.index("# Read one machine-read value out of a steering file.")
j = src.index("\n}\n", src.index("gate_steering_value()")) + 3
pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh").write_text(src[:i] + src[j:])
PYEOF
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"degraded"*) c1=ok ;; *) c1=no ;; esac
[ -s "$TMP/dgerr" ] && c2=no || c2=ok
[ "$c1$c2" = "okok" ] && report "a stale gate-lib degrades the digest visibly, not silently" ok \
  || report "a stale gate-lib degrades the digest visibly, not silently" no "visible=$c1 clean-stderr=$c2"

suite_file_ran steering-anchors
