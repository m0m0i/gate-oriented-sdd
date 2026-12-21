# --- both gates: the library they block through ----------------------------------------
#
# Every case above runs these gates with a whole gate-lib.sh. The three states below are the
# ones where there is no whole library to run with, and until #194 all three ended the turn
# with an empty stdout: Antigravity reads {"decision":"continue"} and finds nothing, so the
# turn ends with no sign anything happened, and Claude Code reads a status the SHELL chose —
# 1 under bash 3.2, which is `sh` on macOS, and 2 under dash, which it DOES read as a block.
# One condition, two verdicts, neither of them the gate's.
#
# The fixture is deliberately one where both gates are SILENT when the library is whole: the
# branch it stands on has no spec, and its single validator passes. A case built on a
# repository the gate was going to block anyway cannot tell a guard that fired from a gate
# that was going to speak regardless.
#
# One list, read by all three cases and by the drift pin below. A gate joins by being added
# here, which is how the review gate arrived a commit after the quality gate.
BS_GATES="quality-gate.sh review-gate.sh"

bs_repo() { # bs_repo <name>
  r="$TMP/$1"; mkdir -p "$r/hooks" "$r/.steering"
  cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"; harness_stubs "$r/hooks"
  printf -- '- Validators: true\n- Reviewer: test-reviewer\n' > "$r/.steering/tech.md"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t \
    && echo one > src.txt && git add -A && git commit -qm init ) >/dev/null 2>&1
  echo "$r"
}
run_bs() { ( cd "$1" && sh "hooks/$2" >"$TMP/bsout" 2>"$TMP/bserr"; echo "exit=$?" ) }

# Both channels and the diagnosis, asked the same way of all three states. The stdout is
# PARSED rather than grepped: the guard cannot call _gate_json_escape, which lives in the
# library it is reporting on, so what keeps its hand-written messages JSON-safe is these
# cases reading each of them back.
bs_assert() { # bs_assert <repo> <gate> <report name>
  _out=$(run_bs "$1" "$2")
  case "$_out" in *"exit=2"*) _b1=ok ;; *) _b1=no ;; esac
  if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("decision")=="continue" and "gate-lib.sh" in d.get("reason","") else 1)' \
       "$TMP/bsout" 2>/dev/null; then _b2=ok; else _b2=no; fi
  case "$(cat "$TMP/bserr")" in *gate-lib.sh*) _b3=ok ;; *) _b3=no ;; esac
  [ "$_b1$_b2$_b3" = "okokok" ] && report "$3" ok \
    || report "$3" no "exit=$_b1 json=$_b2 stderr=$_b3 ($_out)"
}

# 156. A gate whose library is not there must block, rather than abort at the source line.
for gate in $BS_GATES; do
  fixture r bs_repo "bs-absent-${gate%.sh}"; rm -f "$r/hooks/gate-lib.sh"
  bs_assert "$r" "$gate" "$gate blocks when gate-lib.sh is absent"
done

# 157. Present and unreadable is the same abort reached differently, and it gets its own
#      sentence because it gets its own remedy — fix a mode, rather than re-copy the hooks.
#      That is #39's finding one file along: the states are distinct where the answers are.
for gate in $BS_GATES; do
  fixture r bs_repo "bs-unreadable-${gate%.sh}"
  chmod 000 "$r/hooks/gate-lib.sh" 2>/dev/null
  if cat "$r/hooks/gate-lib.sh" >/dev/null 2>&1; then
    chmod 644 "$r/hooks/gate-lib.sh" 2>/dev/null
    note_skip "gate-lib/unreadable" "permissions not enforced here (running as root?)"
  else
    bs_assert "$r" "$gate" "$gate blocks when gate-lib.sh cannot be read"
    chmod 644 "$r/hooks/gate-lib.sh" 2>/dev/null
  fi
done

# 158. A library that loads and defines nothing — an empty or truncated copy — does not abort
#      the caller at all. Every function is undefined, the script runs to its last line, and
#      each call is answered by `command not found`, which is 127 and keeps going. The guard
#      the quality gate already carries for a library that PREDATES the shared reader is
#      written `... || gate_block`, so in this state its own remedy is the missing function.
for gate in $BS_GATES; do
  fixture r bs_repo "bs-empty-${gate%.sh}"; : > "$r/hooks/gate-lib.sh"
  bs_assert "$r" "$gate" "$gate blocks when gate-lib.sh defines nothing"
done


# 159. The copy must not drift — from the other copy, or from what it is a copy of.
#
# The guard above is a hand-written gate_block sitting where gate_block cannot be called,
# which is the #14/#23 shape gate-lib.sh exists to prevent: two sites that can come to
# disagree with their subject, and the way that is normally discovered is by one of them
# being wrong in production. Clarify accepted the duplication on the condition that it is
# pinned, so this is the pin.
#
# It DISCOVERS its subjects rather than naming them: every hooks/*.sh that sources the
# library AND calls gate_block or gate_pass. That predicate is what separates a gate from
# steering-digest.sh, which sources the library and has no blocking channel, so a third gate
# added later cannot be added without the guard — where a hardcoded pair would simply not
# mention it. Discovering fewer than two is a FAILURE and not a quiet pass: a detector that
# matches nothing and reports agreement is G-8, case 35's subject, and the one bug this
# repository has shipped most often.
#
# The channel comparison is behavioural rather than textual. Both are asked to block with the
# same message and their stdout, stderr and exit status are compared byte for byte, so a
# change to either channel IN THE LIBRARY goes red here rather than leaving two hand-written
# copies faithfully describing the channels it used to have.
#
# Named mutations, all three run rather than reasoned about (#185):
#   - `s/blocks through/blocks via/` in ONE region      -> c2 ok -> no
#   - `"decision":"continue"` -> `"stop"` in gate-lib   -> c3 ok -> no
#   - the source-line predicate changed to match nothing -> c1 ok -> no, discovered 0,
#     and c3 with it, there being no region left to extract the emitter from
bs_regions=0
bs_ident=ok
for f in "$ROOT"/hooks/*.sh; do
  grep -qE '^\. "\$DIR/gate-lib\.sh"$' "$f" || continue                      # sources the library
  grep -qE '(^|[^_[:alnum:]])gate_(block|pass)($|[^_[:alnum:]])' "$f" || continue   # and blocks through it
  bs_regions=$((bs_regions+1))
  sed -n '/^# --- bootstrap guard:/,/^# --- end bootstrap guard/p' "$f" > "$TMP/bs-region-$bs_regions"
  # Empty is not agreement. Without this a hook carrying no region at all would compare equal
  # to another carrying none, and the case would pass over two gates with no guard between
  # them.
  [ -s "$TMP/bs-region-$bs_regions" ] || bs_ident=no
  cmp -s "$TMP/bs-region-1" "$TMP/bs-region-$bs_regions" || bs_ident=no
done
[ "$bs_regions" -ge 2 ] && c1=ok || c1=no
c2=$bs_ident

( . "$ROOT/hooks/gate-lib.sh"; gate_block 'bootstrap drift probe' ) \
  >"$TMP/bs-lib-out" 2>"$TMP/bs-lib-err"; bs_libexit=$?
sed -n '/^_gate_bootstrap_block() {/,/^}$/p' "$TMP/bs-region-1" > "$TMP/bs-fn.sh" 2>/dev/null
( . "$TMP/bs-fn.sh"; _gate_bootstrap_block 'bootstrap drift probe' ) \
  >"$TMP/bs-cp-out" 2>"$TMP/bs-cp-err"; bs_cpexit=$?
if [ -s "$TMP/bs-fn.sh" ] && cmp -s "$TMP/bs-lib-out" "$TMP/bs-cp-out" \
     && cmp -s "$TMP/bs-lib-err" "$TMP/bs-cp-err" && [ "$bs_libexit" = "$bs_cpexit" ] && [ "$bs_libexit" -eq 2 ]; then c3=ok; else c3=no; fi

( export ANTIGRAVITY_AGENT=1; . "$ROOT/hooks/gate-lib.sh"; gate_block 'bootstrap drift probe' ) \
  >"$TMP/bs-agy-lib-out" 2>"$TMP/bs-agy-lib-err"; bs_agy_libexit=$?
( export ANTIGRAVITY_AGENT=1; . "$TMP/bs-fn.sh"; _gate_bootstrap_block 'bootstrap drift probe' ) \
  >"$TMP/bs-agy-cp-out" 2>"$TMP/bs-agy-cp-err"; bs_agy_cpexit=$?
if [ -s "$TMP/bs-fn.sh" ] && cmp -s "$TMP/bs-agy-lib-out" "$TMP/bs-agy-cp-out" \
     && cmp -s "$TMP/bs-agy-lib-err" "$TMP/bs-agy-cp-err" \
     && [ "$bs_agy_libexit" = "$bs_agy_cpexit" ] && [ "$bs_agy_libexit" -eq 0 ]; then c4=ok; else c4=no; fi

# And under the harness marker (#302), which wins over the inherited variable on both sides.
( export GATE_SDD_HARNESS=claude-code ANTIGRAVITY_AGENT=1; . "$ROOT/hooks/gate-lib.sh"; gate_block 'bootstrap drift probe' ) \
  >"$TMP/bs-mk-lib-out" 2>"$TMP/bs-mk-lib-err"; bs_mk_libexit=$?
( export GATE_SDD_HARNESS=claude-code ANTIGRAVITY_AGENT=1; . "$TMP/bs-fn.sh"; _gate_bootstrap_block 'bootstrap drift probe' ) \
  >"$TMP/bs-mk-cp-out" 2>"$TMP/bs-mk-cp-err"; bs_mk_cpexit=$?
if [ -s "$TMP/bs-fn.sh" ] && cmp -s "$TMP/bs-mk-lib-out" "$TMP/bs-mk-cp-out" \
     && cmp -s "$TMP/bs-mk-lib-err" "$TMP/bs-mk-cp-err" \
     && [ "$bs_mk_libexit" = "$bs_mk_cpexit" ] && [ "$bs_mk_libexit" -eq 2 ]; then c5=ok; else c5=no; fi

[ "$c1$c2$c3$c4$c5" = "okokokokok" ] && report "the bootstrap guard is one copy, and it still matches gate_block" ok \
  || report "the bootstrap guard is one copy, and it still matches gate_block" no \
     "discovered=$bs_regions/$c1 identical=$c2 cc-channels=$c3 agy-channels=$c4 marker-channels=$c5 (cc-exit=$bs_libexit/$bs_cpexit, agy-exit=$bs_agy_libexit/$bs_agy_cpexit, marker-exit=$bs_mk_libexit/$bs_mk_cpexit)"


suite_file_ran gates-shared-library
