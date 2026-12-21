# --- quality-gate.sh -------------------------------------------------------------
#
# It reads its commands from the `- Validators:` line rather than carrying them, so the
# thing worth testing is that the line is honoured: a failing command must block, a
# passing one must not, and a project with no such line must not be gated on nothing.

qg_repo() { # qg_repo <name> <validators line, or empty to omit it>
  r="$TMP/$1"; mkdir -p "$r/hooks" "$r/.steering"
  cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$r/hooks/"; harness_stubs "$r/hooks"
  if [ -n "$2" ]; then printf -- '- Validators: %s\n' "$2" > "$r/.steering/tech.md"
  else printf -- '- Reviewer: test-reviewer\n' > "$r/.steering/tech.md"; fi
  echo "$r"
}
run_qg() { ( cd "$1" && sh hooks/quality-gate.sh 2>"$TMP/err" ; echo "exit=$?" ) }

# 15. A passing validator -> silent
fixture r qg_repo qgpass "true"; out=$(run_qg "$r")
case "$out" in *"exit=0"*) report "passing validator stays silent" ok ;;
                        *) report "passing validator stays silent" no "$out" ;; esac

# 16. A failing validator -> blocks, on BOTH channels, naming the command
fixture r qg_repo qgfail "true, sh -c 'echo boom >&2; exit 1'"; out=$(run_qg "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *boom*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "failing validator blocks on both channels" ok \
  || report "failing validator blocks on both channels" no "exit=$c1 json=$c2 stderr=$c3"

# 17. Every validator runs. Stopping at the first failure would report one problem per
#     turn and make a broken tree take as many turns to fix as it has broken validators.
fixture r qg_repo qgboth "sh -c 'echo alpha >&2; exit 1', sh -c 'echo omega >&2; exit 1'"
out=$(run_qg "$r"); err=$(cat "$TMP/err")
case "$err" in *alpha*) c1=ok ;; *) c1=no ;; esac
case "$err" in *omega*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a failure does not stop later validators running" ok \
  || report "a failure does not stop later validators running" no "first=$c1 second=$c2"

# 18. No Validators line -> silent. A project that has not declared its validators is not
#     one whose turns should be blocked by a gate with nothing to run.
fixture r qg_repo qgnone ""; out=$(run_qg "$r")
case "$out" in *"exit=0"*) report "absent Validators line stays silent" ok ;;
                        *) report "absent Validators line stays silent" no "$out" ;; esac

# 151. A tech.md that is there and cannot be read is not a project with no validators.
#
# `[ -f ]` passes for a mode-000 file, the reader's own 2>/dev/null eats the EACCES, and
# `[ -n "$validators" ] || gate_pass` fires: the gate exits 0 with `{}` having run nothing,
# printing the two characters it prints for a clean turn. That is .steering/product.md's own
# BLOCKER wording — a gate that silently stops checking — inside the gate .steering/tech.md
# calls the one guarantee. Case 18 locks the door beside it and must stay locked: an ABSENT
# line still passes, because a project that has not declared validators is not one whose
# turns should be blocked. #39.
# The door beside it, and the one this widening could break: absence still passes. That test
# used to be `[ -f .steering/tech.md ]` inside this file and is now gate_steering_read's
# return of 1, in another — so nothing here pinned it, and flipping that arm to gate_block
# would leave the suite green while every install without steering had every turn blocked.
fixture r qg_repo qgnotech "true"; rm -f "$r/.steering/tech.md"
out=$(run_qg "$r")
case "$out" in *"exit=0"*) report "an absent tech.md still passes" ok ;;
                        *) report "an absent tech.md still passes" no "$out" ;; esac

fixture r qg_repo qgunread "true"
chmod 000 "$r/.steering/tech.md" 2>/dev/null
if cat "$r/.steering/tech.md" >/dev/null 2>&1; then
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  note_skip "qg/unreadable-tech-md" "permissions not enforced here (running as root?)"
else
  out=$(run_qg "$r"); err=$(cat "$TMP/err")
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
  case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
  case "$err" in *"cannot be read"*) c3=ok ;; *) c3=no ;; esac
  case "$err" in *tech.md*) c4=ok ;; *) c4=no ;; esac
  [ "$c1$c2$c3$c4" = "okokokok" ] \
    && report "an unreadable tech.md blocks rather than passing as no validators" ok \
    || report "an unreadable tech.md blocks rather than passing as no validators" no \
       "exit=$c1 json=$c2 msg=$c3 names-file=$c4"
fi

suite_file_ran quality-gate-basics
