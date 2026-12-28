# --- Hooks invoked directly from a subdirectory (defense in depth) ----------------
#
# #143. If a gate script is invoked directly from a subdirectory (such as .agents/),
# relative references to .steering/ and .specs/ must still resolve against the
# git repository root rather than failing open.

# 1. Quality gate blocks when invoked directly from .agents/ with a failing validator
fixture r antigravity_repo agy-direct-qg 1
echo '- Validators: false' >> "$r/.steering/tech.md"
( cd "$r" && git commit -qam "add failing validator" ) >/dev/null 2>&1
echo dirty >> "$r/src/main.txt"
out=$( ( cd "$r/.agents" && sh hooks/quality-gate.sh 2>"$TMP/agy_direct_qg_err"; echo "exit=$?" ) )
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac

# 2. Review gate blocks when invoked directly from .agents/ without a receipt
fixture r antigravity_repo agy-direct-rv 0
out=$( ( cd "$r/.agents" && sh hooks/review-gate.sh 2>"$TMP/agy_direct_rv_err"; echo "exit=$?" ) )
case "$out" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
case "$out" in *'"decision":"continue"'*) c4=ok ;; *) c4=no ;; esac

# 3. Clean repo passes both gates when invoked directly from .agents/
fixture r antigravity_repo agy-direct-clean 0
echo '- Validators: true' >> "$r/.steering/tech.md"
head=$(git -C "$r" rev-parse HEAD)
printf 'verdict=CLEAN\nreviewed_sha=%s\nreviewed_by=inline\n' "$head" > "$r/.specs/9-feature/.review-receipt"
( cd "$r" && git add -A && git commit -qm "clean" ) >/dev/null 2>&1
out_qg=$( ( cd "$r/.agents" && sh hooks/quality-gate.sh; echo "exit=$?" ) )
out_rv=$( ( cd "$r/.agents" && sh hooks/review-gate.sh; echo "exit=$?" ) )
case "$out_qg" in *"exit=0"*) c5=ok ;; *) c5=no ;; esac
case "$out_rv" in *"exit=0"*) c6=ok ;; *) c6=no ;; esac

[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] && report "quality-gate.sh and review-gate.sh anchor to repo root when invoked from a subdirectory" ok \
  || report "quality-gate.sh and review-gate.sh anchor to repo root when invoked from a subdirectory" no \
     "qg-exit=$c1 qg-json=$c2 rv-exit=$c3 rv-json=$c4 clean-qg-exit=$c5 clean-rv-exit=$c6"


suite_file_ran hooks-from-a-subdirectory
