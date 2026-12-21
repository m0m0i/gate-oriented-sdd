# --- assets: a gate switched off in `.agents/hooks.json` (#330, #324 AC5) -------------------------
#
# Antigravity's `enabled` belongs to a named group, and `false` on the group that runs a gate runs
# none of it, with no message, while every check reported success. The anchor check now reads each
# `.agents/hooks.json` it reads for timeouts with gate_hook_switches, the same tokenizer. A file
# that runs neither gate is not judged: it cannot be told from a Claude Code project's own
# Antigravity hooks, which C4 records as the residual.
agy_groups() { # agy_groups <gates' enabled> <fast check's enabled> [noreview] — the shape #324 renders
  _rv=',{"type":"command","command":"sh .agents/hooks/review-gate.sh","timeout":120}'
  [ "${3:-}" = noreview ] && _rv=''
  printf '{"gate-sdd":{"enabled":%s,"Stop":[{"type":"command","command":"sh .agents/hooks/quality-gate.sh","timeout":600}%s]},"gate-sdd-fast-check":{"enabled":%s,"PostToolUse":[{"matcher":"write_file","hooks":[{"type":"command","command":"( true ) 1>&2; echo {}","timeout":60}]}]}}\n' "$1" "$_rv" "$2"
}
agy_switch_case() { # agy_switch_case <name> <file content> — exit code, stderr in $TMP/aerr
  fixture _r anc_git "$1"; mkdir -p "$_r/.agents"; printf '%s\n' "$2" > "$_r/.agents/hooks.json"; git -C "$_r" add -A
  run_anchors "$_r"
}

# 385. #330 — the reproduction: `"enabled": false` on the gates' group fails, naming the file, the
#      group and both gates it switches off. On `main` it passed.
out=$(agy_switch_case anc-sw-off "$(agy_groups false true)"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*".agents/hooks.json"*'"gate-sdd"'*quality-gate.sh*review-gate.sh*) c1=ok ;; *) c1="no(exit=$out: $(printf '%s' "$err" | head -c 300))" ;; esac

# 386. #330, C4 — `enabled` is read fail-closed: a string "false" is not a running gate. Antigravity's
#      reading of a non-boolean was never measured, so only an absent key or `true` counts as on.
out=$(agy_switch_case anc-sw-str "$(agy_groups '"false"' true)"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*'"gate-sdd"'*) c2=ok ;; *) c2="no(exit=$out: $(printf '%s' "$err" | head -c 300))" ;; esac

# 387. #330 — one gate removed from an enabled file fails, naming the gate that does not run.
out=$(agy_switch_case anc-sw-one "$(agy_groups true true noreview)"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*".agents/hooks.json"*"review-gate.sh does not"*) c3=ok ;; *) c3="no(exit=$out: $(printf '%s' "$err" | head -c 300))" ;; esac

# 388. #324 AC4 — the fast check's own group switched off passes: that is what the group is for.
out=$(agy_switch_case anc-sw-fast "$(agy_groups true false)")
[ "$out" = 0 ] && c4=ok || c4="no(exit=$out: $(head -c 300 "$TMP/aerr"))"

# 389. #330, C4 — a file that runs neither gate passes, as a Claude Code project's own Antigravity
#      hooks would. RED-CAPABLE under "fail every .agents/hooks.json without both gates".
out=$(agy_switch_case anc-sw-none '{"their-hooks":{"enabled":false,"Stop":[{"type":"command","command":"sh lint.sh","timeout":30}]}}')
[ "$out" = 0 ] && c5=ok || c5="no(exit=$out: $(head -c 300 "$TMP/aerr"))"

# 390. #330 — a library without gate_hook_switches fails with the guard's diagnosis, not exit 127.
#      #323's review found the review gate's guard loop missing the functions that change added.
fixture r anc_git anc-sw-stale; git -C "$r" add -A
python3 - "$r/hooks/gate-lib.sh" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1]); src = p.read_text(); assert "\ngate_hook_switches() {" in src
p.write_text(src.replace("\ngate_hook_switches() {", "\n_gone_gate_hook_switches() {"))
PYEOF
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*"no gate_hook_switches"*"predates"*) c6=ok ;; *) c6="no(exit=$out: $(printf '%s' "$err" | head -c 300))" ;; esac

[ "$c1$c2$c3$c4$c5$c6" = okokokokokok ] && report "the anchor check fails a gate switched off in .agents/hooks.json, and only that" ok \
  || report "the anchor check fails a gate switched off in .agents/hooks.json, and only that" no \
     "off=$c1 string=$c2 one-gate=$c3 fast-only=$c4 neither=$c5 stale-lib=$c6"

# 219. #264 — the reproduction, end to end: one tree, one verdict. A Claude Code project migrated
#      to the plugin — no hooks directory at all — whose `- Validators:` line runs the copied
#      anchor check. At turn end the plugin's wrapper runs the quality gate with
#      CLAUDE_PLUGIN_ROOT in its environment and the validator passes. By hand, in the session's
#      shell, only GATE_SDD_PLUGIN_ROOT is there, and against 9dd73bc the same validator exited 1.
#      The third half is the control that keeps the first honest: the wrapper run with neither
#      variable blocks, so the validator really is reached and really does depend on finding the
#      library — a gate that skipped its validators would pass the first half too.
fixture p pg_repo pg-migrated; mkdir -p "$p/project/scripts"
cp "$ROOT/assets/check-steering-anchors.sh" "$p/project/scripts/"
printf -- '- Validators: sh scripts/check-steering-anchors.sh\n- Source globs: *.txt\n- Reviewer: test-reviewer\n' > "$p/project/.steering/tech.md"
printf -- '- Owns: x\n' > "$p/project/.steering/product.md"
printf '%s\n' '{"hooks":{"PostToolUse":[{"matcher":"Write|Edit","hooks":[{"type":"command","command":"true"}]}]}}' > "$p/project/.claude/settings.json"
out=$(run_pg "$p" quality-gate.sh); case "$out" in *"exit=0"*) a=ok ;; *) a="no($out: $(head -c 160 "$TMP/pgerr"))" ;; esac
out=$( cd "$p/project" && GATE_SDD_PLUGIN_ROOT="$p/plugin" sh scripts/check-steering-anchors.sh >/dev/null 2>"$TMP/aerr"; printf '%s' "$?" )
[ "$out" = 0 ] && b=ok || b="no(exit=$out: $(head -c 160 "$TMP/aerr"))"
out=$( cd "$p/project" && sh "$p/plugin/hooks/plugin-gate.sh" quality-gate.sh >/dev/null 2>"$TMP/pgerr"; echo "exit=$?" )
case "$out" in *"exit=2"*) c=ok ;; *) c="no($out)" ;; esac
[ "$a$b$c" = "okokok" ] && report "a migrated project's anchor check gives one verdict at turn end and in the session's shell" ok \
  || report "a migrated project's anchor check gives one verdict at turn end and in the session's shell" no "turn-end=$a session-shell=$b control-blocks=$c"

# 220. #264 AC1 — where GATE_SDD_PLUGIN_ROOT comes from. On SessionStart Claude Code hands each
#      hook a CLAUDE_ENV_FILE, a shell script it sources before every Bash command of the session,
#      the main session's and a subagent's alike (docs/verified.md). The wrapper appends one
#      export naming the plugin root beside it. The file is shared with other hooks and kept
#      across --resume and /compact, so the halves are about not damaging it as much as writing:
#      (a) a seeded line survives, exactly one export is added, and sourcing the file yields the
#          root — from a fixture whose path holds a space and a single quote;
#      (b) a second SessionStart adds nothing: the file was measured gaining a line per event;
#      (c) a seeded last line with no newline is not joined to the export;
#      (d) an older root already in the file is superseded, not skipped;
#      (e) the digest prints what it printed without the file, and nothing on stderr;
#      (f) written in a project without .steering/, still silent — `init` runs in a session that
#          started before it wrote .steering/, and step 4 needs the variable by hand;
#      (g) written where the digest stands down — a migration runs in such a session;
#      (h) never written for either Stop gate;
#      (i) an empty CLAUDE_ENV_FILE writes nothing and the digest still runs.
#      (j) a CLAUDE_ENV_FILE that cannot be written — under a directory that does not exist —
#          costs nothing: exit 0, the digest on stdout, and nothing on stderr. The shell reports
#          a failed redirection before the command's own 2>/dev/null applies, so until #262 its
#          error reached SessionStart's stderr (#263's review, a LOW; #262 AC6).
run_pg_env() { # run_pg_env <fixture root> <gate> <env file> — run_pg with CLAUDE_ENV_FILE
  ( cd "$1/project" && CLAUDE_ENV_FILE="$3" CLAUDE_PROJECT_DIR="$1/project" CLAUDE_PLUGIN_ROOT="$1/plugin" sh "$1/plugin/hooks/plugin-gate.sh" "$2" >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
}
sourced() { # sourced <env file> <var> — the value a Bash command would see after the file runs
  sh -c '. "$1" && eval "printf %s \"\${$2-UNSET}\""' _ "$1" "$2" 2>/dev/null
}
roots_in() { grep -c '^export GATE_SDD_PLUGIN_ROOT=' "$1" 2>/dev/null; }
fixture p pg_repo "pg env'220"; ef="$TMP/env-220-a"; printf 'export OTHER_HOOK=1\n' > "$ef"
out=$(run_pg_env "$p" steering-digest.sh "$ef")
[ "$(head -1 "$ef")" = "export OTHER_HOOK=1" ] && [ "$(roots_in "$ef")" = 1 ] && [ "$(sourced "$ef" GATE_SDD_PLUGIN_ROOT)" = "$p/plugin" ] \
  && [ "$(sourced "$ef" OTHER_HOOK)" = 1 ] && a=ok || a="no($out; $(cat "$ef"))"
run_pg_env "$p" steering-digest.sh "$ef" >/dev/null
[ "$(roots_in "$ef")" = 1 ] && b=ok || b="no($(roots_in "$ef") lines)"
ef="$TMP/env-220-c"; printf 'export OTHER_HOOK=1' > "$ef"; run_pg_env "$p" steering-digest.sh "$ef" >/dev/null
[ "$(sourced "$ef" OTHER_HOOK)" = 1 ] && [ "$(sourced "$ef" GATE_SDD_PLUGIN_ROOT)" = "$p/plugin" ] && c=ok || c="no($(cat "$ef"))"
ef="$TMP/env-220-d"; printf "export GATE_SDD_PLUGIN_ROOT='/old/root'\n" > "$ef"; run_pg_env "$p" steering-digest.sh "$ef" >/dev/null
[ "$(sourced "$ef" GATE_SDD_PLUGIN_ROOT)" = "$p/plugin" ] && d=ok || d="no($(cat "$ef"))"
run_pg "$p" steering-digest.sh >/dev/null; cp "$TMP/pgout" "$TMP/pgout-plain"
out=$(run_pg_env "$p" steering-digest.sh "$TMP/env-220-e")
case "$out" in *"exit=0"*) e=ok ;; *) e="no($out)" ;; esac
cmp -s "$TMP/pgout" "$TMP/pgout-plain" || e="no(stdout differs)"; [ -s "$TMP/pgerr" ] && e="no(stderr $(head -c 80 "$TMP/pgerr"))"
grep -q 'Repo facts' "$TMP/pgout-plain" || e="no(the digest did not run)"
fixture p pg_repo pg-env-220-f; rm -rf "$p/project/.steering"; ef="$TMP/env-220-f"
out=$(run_pg_env "$p" steering-digest.sh "$ef")
[ "$(sourced "$ef" GATE_SDD_PLUGIN_ROOT)" = "$p/plugin" ] && f=ok || f="no($out)"; [ -s "$TMP/pgout" ] && f="no(printed)"
fixture p pg_repo pg-env-220-g; mkdir -p "$p/project/.claude/hooks"; cp "$ROOT/hooks/steering-digest.sh" "$ROOT/hooks/gate-lib.sh" "$p/project/.claude/hooks/"
printf '%s\n' '{"hooks":{"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"sh .claude/hooks/steering-digest.sh"}]}]}}' > "$p/project/.claude/settings.json"
ef="$TMP/env-220-g"; out=$(run_pg_env "$p" steering-digest.sh "$ef")
[ "$(sourced "$ef" GATE_SDD_PLUGIN_ROOT)" = "$p/plugin" ] && g=ok || g="no($out)"; [ -s "$TMP/pgout" ] && g="no(printed: the digest did not stand down)"
fixture p pg_repo pg-env-220-h; h=ok
for gate in quality-gate.sh review-gate.sh; do
  run_pg_env "$p" "$gate" "$TMP/env-220-h" >/dev/null; [ -e "$TMP/env-220-h" ] && h="no($gate wrote)"
done
out=$(run_pg_env "$p" steering-digest.sh ""); case "$out" in *"exit=0"*) i=ok ;; *) i="no($out)" ;; esac
grep -q 'Repo facts' "$TMP/pgout" || i="no(the digest did not run)"
out=$(run_pg_env "$p" steering-digest.sh "$TMP/env-220-j-missing/env"); case "$out" in *"exit=0"*) j=ok ;; *) j="no($out)" ;; esac
grep -q 'Repo facts' "$TMP/pgout" || j="no(the digest did not run)"; [ -s "$TMP/pgerr" ] && j="no(stderr: $(head -c 120 "$TMP/pgerr"))"
[ "$a$b$c$d$e$f$g$h$i$j" = "okokokokokokokokokok" ] && report "plugin-gate tells the session's shell where the plugin is, once, without damaging the env file" ok \
  || report "plugin-gate tells the session's shell where the plugin is, once, without damaging the env file" no "written=$a once=$b no-newline=$c supersedes=$d digest-unchanged=$e no-steering=$f stood-down=$g not-stop=$h empty=$i unwritable=$j"

# 221. #274 AC1, AC2 — a pass that is off is said to be off. The Claude desktop app starts every
#      session with DISABLE_AUTOUPDATER=1, which turns the plugin auto-update pass off unless
#      FORCE_AUTOUPDATE_PLUGINS=1 is also set, so a machine used only through the app stays at the
#      version it installed, and until #274 nothing said so (#265's U2 to U4, docs/verified.md).
#      On SessionStart the wrapper reads the process environment, which a hook inherits from the
#      session, and after the digest prints one factual line naming the variables set and the
#      loaded version. Each branch controls the four variables itself: the suite may run from a
#      desktop session, whose shell carries the app's variable, and a branch that inherited it
#      would pass or fail by where the suite was run.
#      (a) DISABLE_AUTOUPDATER=1 alone: exit 0, the digest, and the line last on stdout naming
#          the variable and the manifest's version; nothing on stderr;
#      (b) with FORCE_AUTOUPDATE_PLUGINS=1 as well: the digest and no line;
#      (c) none of the four: no line;
#      (d) DISABLE_UPDATES=1: the line names it;
#      (e) CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1: the line names it;
#      (f) both Stop gates under (a)'s environment: the line nowhere on stdout;
#      (g) no .steering/ under (a): silent;
#      (h) the digest standing down under (a): silent;
#      (i) no manifest under (a): the line, with `unknown` for the version.
#      RED-CAPABILITY: by sequence. On the merge-base's wrapper (a), (d), (e) and (i) fail: no line.
run_pg_auto() { # run_pg_auto <fixture root> <gate> [VAR=value ...] — run_pg with the four auto-update variables cleared, then the given ones set
  _ar=$1; _ag=$2; shift 2
  ( unset DISABLE_AUTOUPDATER DISABLE_UPDATES CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC FORCE_AUTOUPDATE_PLUGINS
    for _kv in "$@"; do export "$_kv"; done
    cd "$_ar/project" && CLAUDE_PROJECT_DIR="$_ar/project" CLAUDE_PLUGIN_ROOT="$_ar/plugin" sh "$_ar/plugin/hooks/plugin-gate.sh" "$_ag" >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
}
off_line() { tail -n 1 "$TMP/pgout" | grep -- 'runs no plugin auto-update pass'; }  # the line, when it is last on stdout
with_manifest() { mkdir -p "$1/plugin/.claude-plugin"; printf '{"name":"gate-sdd","version":"9.9.9"}\n' > "$1/plugin/.claude-plugin/plugin.json"; }
fixture p pg_repo pg-auto-221; with_manifest "$p"
out=$(run_pg_auto "$p" steering-digest.sh DISABLE_AUTOUPDATER=1)
case "$out" in *"exit=0"*) a=ok ;; *) a="no($out)" ;; esac
grep -q 'Repo facts' "$TMP/pgout" || a="no(no digest)"
if l=$(off_line); then case "$l" in *"DISABLE_AUTOUPDATER=1"*"9.9.9"*) ;; *) a="no(line: $(printf '%s' "$l" | head -c 160))" ;; esac
else a="no(no line; last: $(tail -n 1 "$TMP/pgout" | head -c 100))"; fi
[ -s "$TMP/pgerr" ] && a="no(stderr: $(head -c 80 "$TMP/pgerr"))"
run_pg_auto "$p" steering-digest.sh DISABLE_AUTOUPDATER=1 FORCE_AUTOUPDATE_PLUGINS=1 >/dev/null
grep -q 'runs no plugin auto-update pass' "$TMP/pgout" && b="no(line under FORCE)" || b=ok
grep -q 'Repo facts' "$TMP/pgout" || b="no(no digest)"
run_pg_auto "$p" steering-digest.sh >/dev/null
grep -q 'runs no plugin auto-update pass' "$TMP/pgout" && c="no(line with nothing set)" || c=ok
run_pg_auto "$p" steering-digest.sh DISABLE_UPDATES=1 >/dev/null
if l=$(off_line); then case "$l" in *"DISABLE_UPDATES=1"*) d=ok ;; *) d="no($(printf '%s' "$l" | head -c 120))" ;; esac; else d="no(no line)"; fi
run_pg_auto "$p" steering-digest.sh CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 >/dev/null
if l=$(off_line); then case "$l" in *"CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1"*) e=ok ;; *) e="no($(printf '%s' "$l" | head -c 120))" ;; esac; else e="no(no line)"; fi
f=ok; for gate in quality-gate.sh review-gate.sh; do
  run_pg_auto "$p" "$gate" DISABLE_AUTOUPDATER=1 >/dev/null
  grep -q 'runs no plugin auto-update pass' "$TMP/pgout" && f="no($gate printed it)"
done
fixture q pg_repo pg-auto-221-g; with_manifest "$q"; rm -rf "$q/project/.steering"
out=$(run_pg_auto "$q" steering-digest.sh DISABLE_AUTOUPDATER=1); case "$out" in *"exit=0"*) g=ok ;; *) g="no($out)" ;; esac; [ -s "$TMP/pgout" ] && g="no(printed)"
fixture q pg_repo pg-auto-221-h; with_manifest "$q"; mkdir -p "$q/project/.claude/hooks"; cp "$ROOT/hooks/steering-digest.sh" "$ROOT/hooks/gate-lib.sh" "$q/project/.claude/hooks/"
printf '%s\n' '{"hooks":{"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"sh .claude/hooks/steering-digest.sh"}]}]}}' > "$q/project/.claude/settings.json"
out=$(run_pg_auto "$q" steering-digest.sh DISABLE_AUTOUPDATER=1); case "$out" in *"exit=0"*) h=ok ;; *) h="no($out)" ;; esac; [ -s "$TMP/pgout" ] && h="no(printed)"
fixture q pg_repo pg-auto-221-i
run_pg_auto "$q" steering-digest.sh DISABLE_AUTOUPDATER=1 >/dev/null
if l=$(off_line); then case "$l" in *"unknown"*) i=ok ;; *) i="no($(printf '%s' "$l" | head -c 120))" ;; esac; else i="no(no line)"; fi
[ "$a$b$c$d$e$f$g$h$i" = "okokokokokokokokok" ] && report "plugin-gate says when this session runs no plugin auto-update pass, after the digest, and only then" ok \
  || report "plugin-gate says when this session runs no plugin auto-update pass, after the digest, and only then" no "disabled=$a forced=$b none=$c updates=$d traffic=$e stop=$f no-steering=$g stood-down=$h no-manifest=$i"

suite_file_ran assets-gate-switched-off
