# --- assets: whether the hook files can honour `- Validator budget:` (#304, AC10) ---------------
#
# The quality gate bounds itself by the shortest `timeout` it can see (AC9), so a line above what a
# hook file allows is lowered at run time without a word. A check on the `- Validators:` line
# cannot report that from inside the gate run it is meant to protect, so the anchor check says it,
# in CI and by hand, through the gates' own two functions. Its file set is every tracked
# `.claude/settings.json`, `.claude/settings.local.json` and `.agents/hooks.json` in the tree, plus
# the git root's untracked local file, wherever the library came from. So these fixtures are under
# `git init`, and a hook file counts once `git add` has run.
anc_git() { # anc_git <name> [<extra tech.md line>] — anchor_repo under `git init`, nothing tracked yet
  fixture _r anchor_repo "$1" '- Owns: x'
  [ -n "${2:-}" ] && printf '%s\n' "$2" >> "$_r/.steering/tech.md"
  git -C "$_r" init -q >/dev/null 2>&1
  echo "$_r"
}
agy_stop() { # agy_stop <quality timeout> <review timeout> — an .agents/hooks.json in the shape `init` renders
  printf '{"gate-sdd":{"enabled":true,"Stop":[{"type":"command","command":"sh .agents/hooks/quality-gate.sh","timeout":%s},{"type":"command","command":"sh .agents/hooks/review-gate.sh","timeout":%s}]}}\n' "$1" "$2"
}

# 327. #304 AC10 — a `- Validator budget:` line holding a value AC7 rejects fails, naming the value
#      and the range: a unit, and one past the maximum. The loop above judges presence only, and
#      both lines have a value, so on `main` each passed. RED-CAPABLE under "leave the line to the
#      loop's empty-value test".
bad=""
for v in 12s 591; do
  fixture r anc_git "anc-vb-$v" "- Validator budget: $v"; git -C "$r" add -A
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  [ "$out" = 1 ] || bad="$bad[$v: exit=$out] "
  case "$err" in *"reads '$v'"*"from 1 to 590"*) ;; *) bad="$bad[$v: no value or range: $(printf '%s' "$err" | head -c 200)] " ;; esac
done
[ -z "$bad" ] && report "the anchor check fails a budget line the gate rejects, naming the value and the range" ok \
  || report "the anchor check fails a budget line the gate rejects, naming the value and the range" no "$bad"

# 328. #304 AC10 — a line of 300 against a tracked `.agents/hooks.json` that gives the quality gate
#      180: the gate would bound itself to 170 and say nothing, so the check fails, naming the file,
#      its timeout and the line. It still fails with GATE_SDD_HOOKS pointing at a plugin checkout
#      with no hook file of its own, and the fixture's copy removed, which is CI's shape. RED-CAPABLE
#      under "take the file set from the library's directory".
fixture r anc_git anc-vb-agy '- Validator budget: 300'; mkdir -p "$r/.agents"; agy_stop 180 30 > "$r/.agents/hooks.json"; git -C "$r" add -A
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = 1 ] && a=ok || a="no(exit=$out)"
case "$err" in *".agents/hooks.json"*'"timeout" of 180'*"300"*) a2=ok ;; *) a2="no($(printf '%s' "$err" | head -c 300))" ;; esac
rm -f "$r/hooks/gate-lib.sh"
out=$( cd "$r" && GATE_SDD_HOOKS="$L/hooks" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" ); err=$(cat "$TMP/aerr")
[ "$out" = 1 ] && b=ok || b="no(exit=$out)"
case "$err" in *".agents/hooks.json"*) b2=ok ;; *) b2="no($(printf '%s' "$err" | head -c 200))" ;; esac
[ "$a$a2$b$b2" = "okokokok" ] && report "the anchor check fails a budget line above a tracked .agents/hooks.json, wherever its library is" ok \
  || report "the anchor check fails a budget line above a tracked .agents/hooks.json, wherever its library is" no "fails=$a names=$a2 hooks-env=$b hooks-env-names=$b2"

# 329. #304 AC10 — the same against a tracked `sub/.claude/settings.json` at 100, a stand-down launched
#      below the root: AC9 reads it when Claude Code is launched there, so the check reads it at any
#      depth. And the root's `.claude/settings.local.json`, which is untracked by design, at 100 with
#      no tracked file at all. RED-CAPABLE under "read the root's files only" and under "read tracked
#      files only".
fixture r anc_git anc-vb-sub '- Validator budget: 300'; mkdir -p "$r/sub/.claude"; ht_stop 100 30 > "$r/sub/.claude/settings.json"; git -C "$r" add -A
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = 1 ] && a=ok || a="no(exit=$out)"
case "$err" in *"sub/.claude/settings.json"*'"timeout" of 100'*) a2=ok ;; *) a2="no($(printf '%s' "$err" | head -c 300))" ;; esac
fixture r anc_git anc-vb-local '- Validator budget: 300'; git -C "$r" add -A; mkdir -p "$r/.claude"; ht_stop 100 30 > "$r/.claude/settings.local.json"
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
[ "$out" = 1 ] && b=ok || b="no(exit=$out)"
case "$err" in *".claude/settings.local.json"*) b2=ok ;; *) b2="no($(printf '%s' "$err" | head -c 300))" ;; esac
[ "$a$a2$b$b2" = "okokokok" ] && report "the anchor check reads a tracked hook file at any depth, and the root's untracked local file" ok \
  || report "the anchor check reads a tracked hook file at any depth, and the root's untracked local file" no "sub=$a sub-names=$a2 local=$b local-names=$b2"

# 337. #304 AC10 — the root's `.claude/settings.json` and `.agents/hooks.json` are read whether or not
#      git tracks them, as the gate reads them: a project that gitignores `.claude/` or `.agents/`,
#      or has not committed since `init`. Each at 180 against a line of 300, untracked, fails naming
#      the file. And a tracked file whose path git would quote (`q"d/.claude/settings.json`) is read,
#      not skipped. RED-CAPABLE under "read tracked files only" and under "list them without -z".
bad=""
for f in .claude/settings.json .agents/hooks.json; do
  fixture r anc_git "anc-untracked-${f%%/*}" '- Validator budget: 300'; git -C "$r" add -A; mkdir -p "$r/${f%/*}"
  case "$f" in .agents/*) agy_stop 180 30 ;; *) ht_stop 180 30 ;; esac > "$r/$f"
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  case "$out:$err" in "1:"*"$f"*'"timeout" of 180'*) ;; *) bad="$bad[untracked $f: exit=$out $(printf '%s' "$err" | head -c 200)] " ;; esac
done
fixture r anc_git anc-quoted '- Validator budget: 300'; mkdir -p "$r/q\"d/.claude"; ht_stop 100 30 > "$r/q\"d/.claude/settings.json"; git -C "$r" add -A
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in "1:"*'q"d/.claude/settings.json'*) ;; *) bad="$bad[quoted path: exit=$out $(printf '%s' "$err" | head -c 200)] " ;; esac
[ -z "$bad" ] && report "the anchor check reads the root's hook files tracked or not, and a path git would quote" ok \
  || report "the anchor check reads the root's hook files tracked or not, and a path git would quote" no "$bad"

# 339. #304 AC10 — a tracked hook-file path holding a glob character is read as itself: with
#      `g[x]/.claude/settings.json` at 100 beside `gx/.claude/settings.json` at 600, a split with
#      globbing on turns the first into the second, and the 100 s file goes unchecked. RED-CAPABLE
#      under "split the file list without set -f", which passes a line of 300.
fixture r anc_git anc-glob '- Validator budget: 300'; mkdir -p "$r/g[x]/.claude" "$r/gx/.claude"
ht_stop 100 30 > "$r/g[x]/.claude/settings.json"; ht_stop 600 120 > "$r/gx/.claude/settings.json"; git -C "$r" add -A
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in "1:"*'g[x]/.claude/settings.json'*'"timeout" of 100'*) a=ok ;; *) a="no(exit=$out: $(printf '%s' "$err" | head -c 200))" ;; esac
[ "$a" = ok ] && report "the anchor check reads a tracked hook-file path holding a glob character as itself" ok \
  || report "the anchor check reads a tracked hook-file path holding a glob character as itself" no "$a"

# 330. #304 AC10 — a hook file the gate would block on fails here too, with no budget line at all:
#      one that does not parse, an entry naming the quality gate with no `timeout`, and a review
#      gate `timeout` of 10, which leaves it no time once the margin is kept back. RED-CAPABLE under
#      "skip a file that does not parse" and under "ask for the quality gate only".
bad=""
for k in parse notime review; do
  fixture r anc_git "anc-hf-$k"; mkdir -p "$r/.agents"
  case $k in
    parse) printf '{"gate-sdd":{"Stop":[\n' > "$r/.agents/hooks.json"; want="does not parse" ;;
    notime) printf '%s\n' '{"gate-sdd":{"Stop":[{"type":"command","command":"sh .agents/hooks/quality-gate.sh"}]}}' > "$r/.agents/hooks.json"; want='no integer "timeout"' ;;
    review) agy_stop 600 10 > "$r/.agents/hooks.json"; want='review-gate.sh a "timeout" of 10' ;;
  esac
  git -C "$r" add -A
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  [ "$out" = 1 ] || bad="$bad[$k: exit=$out] "
  case "$err" in *".agents/hooks.json"*"$want"*) ;; *) bad="$bad[$k: $(printf '%s' "$err" | head -c 200)] " ;; esac
done
[ -z "$bad" ] && report "the anchor check fails a hook file the gates would block on" ok \
  || report "the anchor check fails a hook file the gates would block on" no "$bad"

# 331. #304 AC10 — a library that predates either function the check now calls fails with that
#      diagnosis, naming the function, and does not report a correctly written budget line as
#      broken. The library is the fixture's own, with the definition renamed away. RED-CAPABLE under
#      "check gate_steering_read alone", where the call fails as an unknown command.
bad=""
for fn in gate_validator_budget gate_hook_timeout; do
  fixture r anc_git "anc-stale-$fn" '- Validator budget: 300'; git -C "$r" add -A
  python3 - "$r/hooks/gate-lib.sh" "$fn" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1]); fn = sys.argv[2]
src = p.read_text(); assert f"\n{fn}() {{" in src
p.write_text(src.replace(f"\n{fn}() {{", f"\n_gone_{fn}() {{"))
PYEOF
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  [ "$out" = 1 ] || bad="$bad[$fn: exit=$out] "
  case "$err" in *"no $fn"*"predates"*) ;; *) bad="$bad[$fn: $(printf '%s' "$err" | head -c 200)] " ;; esac
  case "$err" in *"Validator budget"*"cannot parse"*|*"reads '300'"*) bad="$bad[$fn: blames the line] " ;; esac
done
[ -z "$bad" ] && report "a library predating the budget readers fails the anchor check with that diagnosis" ok \
  || report "a library predating the budget readers fails the anchor check with that diagnosis" no "$bad"

# 332. #304 AC10 — a stand-down `.claude/settings.json` at the shipped 600/120 with a line of 300
#      passes: the file allows 590. RED-CAPABLE under "compare against the default, not the file",
#      which reads 300 as over 170.
fixture r anc_git anc-vb-600 '- Validator budget: 300'; mkdir -p "$r/.claude"; ht_stop 600 120 > "$r/.claude/settings.json"; git -C "$r" add -A
out=$(run_anchors "$r")
[ "$out" = 0 ] && report "the anchor check passes a budget line a 600 s hook file can honour" ok \
  || report "the anchor check passes a budget line a 600 s hook file can honour" no "exit=$out: $(head -c 300 "$TMP/aerr")"

# 333. #304 AC10 — no hook file passes, with a line of 300: the gates then run from the plugin, at
#      their ceilings. The same outside any git repository, where the working directory stands in
#      for the root (AC9): with nothing there it passes, and an `.agents/hooks.json` at 180 there
#      fails. RED-CAPABLE under "fail when no hook file exists" and under "read nothing outside git".
fixture r anc_git anc-vb-none '- Validator budget: 300'; git -C "$r" add -A
out=$(run_anchors "$r"); [ "$out" = 0 ] && a=ok || a="no(exit=$out: $(head -c 200 "$TMP/aerr"))"
fixture r anchor_repo anc-vb-nogit '- Owns: x'; printf -- '- Validator budget: 300\n' >> "$r/.steering/tech.md"
out=$(run_anchors "$r"); [ "$out" = 0 ] && b=ok || b="no(exit=$out: $(head -c 200 "$TMP/aerr"))"
mkdir -p "$r/.agents"; agy_stop 180 30 > "$r/.agents/hooks.json"
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*".agents/hooks.json"*) c=ok ;; *) c="no(exit=$out: $(printf '%s' "$err" | head -c 200))" ;; esac
[ "$a$b$c" = "okokok" ] && report "the anchor check passes with no hook file, and reads the working directory's outside git" ok \
  || report "the anchor check passes with no hook file, and reads the working directory's outside git" no "none=$a nogit-none=$b nogit-agy=$c"

suite_file_ran assets-validator-budget
