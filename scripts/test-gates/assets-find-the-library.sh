# --- assets: where the library is, once the gates ship from the plugin (#256) -----------
#
# Both shipped checks source gate-lib.sh to ask the gates' own question. Until #256 they looked
# in hooks/, .claude/hooks/ and .agents/hooks/, which are where a copy lived. A Claude Code
# project migrated by `init` has no copy, so the checks learn two more places: GATE_SDD_HOOKS,
# the explicit answer for CI and a by-hand run, first; and $CLAUDE_PLUGIN_ROOT/hooks, which the
# plugin's own gate puts in every validator's environment at turn end, LAST. Last, because this
# repository's turn-end validators run with the installed plugin's root in their environment
# too, and a dogfood run must read hooks/ from source, not an installed copy. The order is the
# whole point of these cases.

# 215. #256 AC5 — GATE_SDD_HOOKS, then the plugin root, in a project with no copy. The error
#      names both variables when neither is set and no copy exists, so a by-hand run in a
#      migrated project is told what to set rather than told to re-copy a file that should not
#      exist.
lib_elsewhere() { # lib_elsewhere <name> — a directory holding only the plugin's gate-lib.sh
  mkdir -p "$TMP/$1/hooks"
  cp "$ROOT/hooks/gate-lib.sh" "$TMP/$1/hooks/"
  echo "$TMP/$1"
}
fixture L lib_elsewhere lib-plugin
fixture r anchor_repo anc-env-var '- Owns: x'; rm -f "$r/hooks/gate-lib.sh"
out=$( cd "$r" && GATE_SDD_HOOKS="$L/hooks" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" )
[ "$out" = "0" ] && a=ok || a="no(exit=$out: $(head -c 120 "$TMP/aerr"))"
fixture r anchor_repo anc-plugin-root '- Owns: x'; rm -f "$r/hooks/gate-lib.sh"
out=$( cd "$r" && CLAUDE_PLUGIN_ROOT="$L" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" )
[ "$out" = "0" ] && b=ok || b="no(exit=$out: $(head -c 120 "$TMP/aerr"))"
fixture r anchor_repo anc-nowhere '- Owns: x'; rm -f "$r/hooks/gate-lib.sh"
out=$( cd "$r" && env -u GATE_SDD_HOOKS -u CLAUDE_PLUGIN_ROOT sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" ); err=$(cat "$TMP/aerr")
[ "$out" = "1" ] && c=ok || c="no(exit=$out)"
case "$err" in *GATE_SDD_HOOKS*) c2=ok ;; *) c2=no ;; esac
case "$err" in *CLAUDE_PLUGIN_ROOT*) c3=ok ;; *) c3=no ;; esac
# The pin: a copy beside the check wins over a plugin root whose library is broken.
fixture B lib_elsewhere lib-broken; : > "$B/hooks/gate-lib.sh"
fixture r anchor_repo anc-local-wins '- Owns: x'
out=$( cd "$r" && CLAUDE_PLUGIN_ROOT="$B" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" )
[ "$out" = "0" ] && d=ok || d="no(exit=$out: $(head -c 120 "$TMP/aerr"))"
# The variable set and pointing at a directory with no library is an answer that is wrong, not
# an answer that is missing: it fails naming the path, rather than reading whatever copy is
# beside the check while the workflow says it reads the plugin. Review round 1's LOW.
fixture r anchor_repo anc-env-wrong '- Owns: x'
out=$( cd "$r" && GATE_SDD_HOOKS="$TMP/no-such-dir/hooks" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" ); err=$(cat "$TMP/aerr")
[ "$out" = "1" ] && e=ok || e="no(exit=$out)"
case "$err" in *"no-such-dir"*) e2=ok ;; *) e2=no ;; esac
[ "$a$b$c$c2$c3$d$e$e2" = "okokokokokokokok" ] && report "check-steering-anchors finds the library by GATE_SDD_HOOKS, then a copy, then the plugin root" ok \
  || report "check-steering-anchors finds the library by GATE_SDD_HOOKS, then a copy, then the plugin root" no "env=$a plugin=$b nowhere=$c names-env=$c2 names-root=$c3 local-wins=$d env-wrong=$e names-path=$e2"

# 216. #256 AC5 — the same four for check-unreviewed-work.sh, which runs in a consumer's CI
#      where `init` has the workflow check the plugin out and set GATE_SDD_HOOKS. The branch
#      under test is `main`, which carries no spec, so a found library answers exit 0 and says
#      so; a library not found is exit 1 before any branch is examined.
fixture r uw_repo uw-env-var; rm -f "$r/hooks/gate-lib.sh"; tip=$(git -C "$r" rev-parse main)
out=$( cd "$r" && GATE_SDD_HOOKS="$L/hooks" sh scripts/check-unreviewed-work.sh main "$tip" 2>"$TMP/uwerr"; echo "exit=$?" )
case "$out" in *"exit=0"*) a=ok ;; *) a="no($out: $(head -c 120 "$TMP/uwerr"))" ;; esac
fixture r uw_repo uw-plugin-root; rm -f "$r/hooks/gate-lib.sh"; tip=$(git -C "$r" rev-parse main)
out=$( cd "$r" && CLAUDE_PLUGIN_ROOT="$L" sh scripts/check-unreviewed-work.sh main "$tip" 2>"$TMP/uwerr"; echo "exit=$?" )
case "$out" in *"exit=0"*) b=ok ;; *) b="no($out: $(head -c 120 "$TMP/uwerr"))" ;; esac
fixture r uw_repo uw-nowhere; rm -f "$r/hooks/gate-lib.sh"; tip=$(git -C "$r" rev-parse main)
out=$( cd "$r" && env -u GATE_SDD_HOOKS -u CLAUDE_PLUGIN_ROOT sh scripts/check-unreviewed-work.sh main "$tip" 2>"$TMP/uwerr"; echo "exit=$?" ); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c=ok ;; *) c="no($out)" ;; esac
case "$err" in *GATE_SDD_HOOKS*) c2=ok ;; *) c2=no ;; esac
case "$err" in *CLAUDE_PLUGIN_ROOT*) c3=ok ;; *) c3=no ;; esac
fixture r uw_repo uw-local-wins; tip=$(git -C "$r" rev-parse main)
out=$( cd "$r" && CLAUDE_PLUGIN_ROOT="$B" sh scripts/check-unreviewed-work.sh main "$tip" 2>"$TMP/uwerr"; echo "exit=$?" )
case "$out" in *"exit=0"*) d=ok ;; *) d="no($out: $(head -c 120 "$TMP/uwerr"))" ;; esac
fixture r uw_repo uw-env-wrong; tip=$(git -C "$r" rev-parse main)
out=$( cd "$r" && GATE_SDD_HOOKS="$TMP/no-such-dir/hooks" sh scripts/check-unreviewed-work.sh main "$tip" 2>"$TMP/uwerr"; echo "exit=$?" ); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) e=ok ;; *) e="no($out)" ;; esac
case "$err" in *"no-such-dir"*) e2=ok ;; *) e2=no ;; esac
[ "$a$b$c$c2$c3$d$e$e2" = "okokokokokokokok" ] && report "check-unreviewed-work finds the library by GATE_SDD_HOOKS, then a copy, then the plugin root" ok \
  || report "check-unreviewed-work finds the library by GATE_SDD_HOOKS, then a copy, then the plugin root" no "env=$a plugin=$b nowhere=$c names-env=$c2 names-root=$c3 local-wins=$d env-wrong=$e names-path=$e2"

# 218. #264 AC1–AC3 — the session's own shell. CLAUDE_PLUGIN_ROOT reaches the plugin's hooks and,
#      by Claude Code's documentation, never the Bash tool, so `implement` and a reviewer ran the
#      anchor check in a migrated project and got exit 1 for a tree the gate passed. The plugin's
#      SessionStart hook now writes GATE_SDD_PLUGIN_ROOT into the session's env file (case 220),
#      and both checks read it LAST, at the plugin's rank. Six halves per check:
#      (a) no copy, only GATE_SDD_PLUGIN_ROOT — found;
#      (b) a copy beside the check wins over a broken GATE_SDD_PLUGIN_ROOT — this repository's
#          own runs, and every project with a copy, read the copy;
#      (c) GATE_SDD_HOOKS still wins over it — CI and an explicit export;
#      (d) set, and no library there — exit 1 naming the value, which is what a session sees
#          after its plugin's cache directory is removed;
#      (e) nothing set, no copy — exit 1, naming the new place beside the five old ones;
#      (f) the same error says what to do outside a Claude Code session, where nothing sets it.
anc_218() { # anc_218 <name> <env assignments...> — runs the anchor check in a fixture with no copy
  _n=$1; shift; fixture _r anchor_repo "$_n" '- Owns: x'; rm -f "$_r/hooks/gate-lib.sh"
  ( cd "$_r" && env "$@" sh assets/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" )
}
uw_218() { # uw_218 <name> <env assignments...> — the same for check-unreviewed-work.sh, on main
  _n=$1; shift; fixture _r uw_repo "$_n"; rm -f "$_r/hooks/gate-lib.sh"; _t=$(git -C "$_r" rev-parse main)
  ( cd "$_r" && env "$@" sh scripts/check-unreviewed-work.sh main "$_t" >/dev/null 2>"$TMP/uwerr"; printf '%s' "$?" )
}
for chk in anc uw; do
  [ "$chk" = anc ] && errf="$TMP/aerr" || errf="$TMP/uwerr"
  out=$("${chk}_218" "$chk-218-a" GATE_SDD_PLUGIN_ROOT="$L"); [ "$out" = 0 ] && a=ok || a="no(exit=$out: $(head -c 120 "$errf"))"
  # (b) keeps its copy: the fixture is built again without the rm.
  if [ "$chk" = anc ]; then fixture _r anchor_repo "$chk-218-b" '- Owns: x'
    out=$( cd "$_r" && GATE_SDD_PLUGIN_ROOT="$B" sh assets/check-steering-anchors.sh >/dev/null 2>"$errf"; printf '%s' "$?" )
  else fixture _r uw_repo "$chk-218-b"; _t=$(git -C "$_r" rev-parse main)
    out=$( cd "$_r" && GATE_SDD_PLUGIN_ROOT="$B" sh scripts/check-unreviewed-work.sh main "$_t" >/dev/null 2>"$errf"; printf '%s' "$?" )
  fi
  [ "$out" = 0 ] && b=ok || b="no(exit=$out: $(head -c 120 "$errf"))"
  out=$("${chk}_218" "$chk-218-c" GATE_SDD_HOOKS="$L/hooks" GATE_SDD_PLUGIN_ROOT="$B"); [ "$out" = 0 ] && c=ok || c="no(exit=$out: $(head -c 120 "$errf"))"
  out=$("${chk}_218" "$chk-218-d" GATE_SDD_PLUGIN_ROOT="$TMP/no-such-plugin"); err=$(cat "$errf")
  [ "$out" = 1 ] && d=ok || d="no(exit=$out)"
  case "$err" in *"$TMP/no-such-plugin"*) d2=ok ;; *) d2=no ;; esac
  out=$("${chk}_218" "$chk-218-e"); err=$(cat "$errf")
  [ "$out" = 1 ] && e=ok || e="no(exit=$out)"
  case "$err" in *GATE_SDD_PLUGIN_ROOT*) e2=ok ;; *) e2=no ;; esac
  case "$err" in *GATE_SDD_HOOKS*) e3=ok ;; *) e3=no ;; esac
  case "$err" in *"outside a Claude Code session"*) f=ok ;; *) f=no ;; esac
  [ "$chk" = anc ] && name=check-steering-anchors || name=check-unreviewed-work
  [ "$a$b$c$d$d2$e$e2$e3$f" = "okokokokokokokokok" ] && report "$name finds the library from the session's shell by GATE_SDD_PLUGIN_ROOT, last" ok \
    || report "$name finds the library from the session's shell by GATE_SDD_PLUGIN_ROOT, last" no "found=$a copy-wins=$b hooks-wins=$c set-wrong=$d names-value=$d2 nowhere=$e names-new=$e2 names-hooks=$e3 terminal-remedy=$f"
done

suite_file_ran assets-find-the-library
