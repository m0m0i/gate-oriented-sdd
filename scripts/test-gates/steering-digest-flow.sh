# --- hooks/steering-digest.sh: the flow it announces ---------------------------------
#
# 40. The digest names the per-issue chain, and keeps archive out of it.
#
# Every cold session reads this line, which makes it the one description of the flow that is
# guaranteed to be acted on rather than merely read. #30 folded the spec's own pull request
# away and this line went on announcing it until a human happened to notice — prose drifting
# where no case could see it, in the one hook whose whole job is to state facts.
#
# The negative half cannot stand alone: a digest that printed nothing at all would satisfy
# "no archive in the chain". Two positive assertions and a clean stderr corroborate it, so a
# run that checked nothing cannot report ok. See #16 for why that is written down.
fixture r anchor_repo dg-flow '- Owns: gates never fail open'
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
flow=$(grep -F 'The flow is' "$TMP/dgout")
sweep=$(grep -F 'Archiving' "$TMP/dgout")
case "$flow" in *"spec -> clarify -> implement -> reviewer -> worklog"*) c1=ok ;; *) c1=no ;; esac
case "$flow" in *archive*) c2=no ;; *) c2=ok ;; esac
case "$sweep" in *"on request"*) c3=ok ;; *) c3=no ;; esac
[ -s "$TMP/dgerr" ] && c4=no || c4=ok
[ "$c1$c2$c3$c4" = "okokokok" ] && report "the digest names the chain and keeps archive out of it" ok \
  || report "the digest names the chain and keeps archive out of it" no \
     "chain=$c1 no-archive=$c2 sweep-on-request=$c3 clean-stderr=$c4"

# 186. #233 — the digest on a branch a tag shadows. It named the branch with `rev-parse
#      --abbrev-ref HEAD`, which lengthens to `heads/12-parked`, and told the session that branch
#      had no spec directory — at the start of the session about to implement that spec.
fixture r make_repo dg-tagshadow 1; park_spec "$r" 12-parked 0
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && git tag 12-parked 12-parked && git checkout -q 12-parked ) >/dev/null 2>&1
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"The active branch 12-parked has spec .specs/12-parked/spec.md"*) c1=ok ;; *) c1=no ;; esac
[ -s "$TMP/dgerr" ] && c2=no || c2=ok
[ "$c1$c2" = "okok" ] && report "the digest names a branch a tag shadows, and finds its spec" ok \
  || report "the digest names a branch a tag shadows, and finds its spec" no "names-and-finds=$c1 clean-stderr=$c2 ($(grep -F 'active branch' "$TMP/dgout"))"

# 371. #316 — the digest is a reader of the branch name too. On `feature/12-x` it told the session
#      the branch had no spec directory under `.specs/`, while the review gate blocked on
#      `.specs/12-x/spec.md`: a false fact at the start of the session about to work on that spec.
fixture r make_repo dg-offname 1; spec_off_name "$r" feature/12-x 12-x
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"The active branch feature/12-x has spec .specs/12-x/spec.md (Status: approved, 0 task(s) still open)."*) c1=ok ;; *) c1=no ;; esac
case "$(cat "$TMP/dgout")" in *"has no spec directory"*) c2=no ;; *) c2=ok ;; esac
[ -s "$TMP/dgerr" ] && c3=no || c3=ok
[ "$c1$c2$c3" = "okokok" ] && report "the digest names the spec a prefixed branch carries" ok \
  || report "the digest names the spec a prefixed branch carries" no "names=$c1 no-denial=$c2 clean-stderr=$c3 ($(grep -F 'active branch' "$TMP/dgout"))"

# 187. #233 — an unborn branch is named too, where `rev-parse` echoed its argument and the digest
#      printed the literal `HEAD`. A detached HEAD still prints `HEAD`, unchanged: it has no
#      branch to name, and this spec moves no line it does not have to.
fixture r make_repo dg-unborn 1
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && git checkout -q main && git checkout -q --orphan 13-unborn && mkdir -p .specs/13-unborn \
  && printf '# Spec: unborn\n- Slug: 13-unborn   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [ ] T1: todo\n' \
       > .specs/13-unborn/spec.md ) >/dev/null 2>&1
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"The active branch 13-unborn has spec .specs/13-unborn/spec.md"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && rm -rf .specs/13-unborn && git checkout -q -f main && git checkout -q "$(git rev-parse HEAD)" ) >/dev/null 2>&1
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"The active branch HEAD has no spec directory under .specs/."*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "the digest names an unborn branch, and a detached HEAD as before" ok \
  || report "the digest names an unborn branch, and a detached HEAD as before" no "unborn-named=$c1 detached-unchanged=$c2 ($(grep -F 'active branch' "$TMP/dgout"))"

# 188. #233 — case 33's guard, for the reader this spec added. A gate-lib.sh that predates
#      gate_head_branch degrades the digest visibly, as one that predates gate_steering_value does,
#      rather than leaving the branch line to a function that is not there.
fixture r make_repo dg-nohb 1
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh")
src = p.read_text()
i = src.index("gate_head_branch() {")
j = src.index("\n}\n", i) + 3
p.write_text(src[:i] + src[j:])
PYEOF
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"degraded"*) c1=ok ;; *) c1=no ;; esac
[ -s "$TMP/dgerr" ] && c2=no || c2=ok
[ "$c1$c2" = "okok" ] && report "a gate-lib without gate_head_branch degrades the digest visibly" ok \
  || report "a gate-lib without gate_head_branch degrades the digest visibly" no "visible=$c1 clean-stderr=$c2"

suite_file_ran steering-digest-flow
