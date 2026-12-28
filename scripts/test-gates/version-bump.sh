# --- guards: scripts/check-version-bump.py ------------------------------------
#
# #364 (replaces #145, retires #240). check-version-bump.py enforces a version bump on live
# shipped paths (such as skills/), omits rules/ from SHIPPED now that the plugin ships no rules,
# and lets contributor-only AGENTS.md edits pass unbumped.

vbump_repo() {
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/skills/spec" "$r/rules"
  cp "$ROOT/scripts/check-version-bump.py" "$r/scripts/"
  chmod +x "$r/scripts/check-version-bump.py"
  ( cd "$r" && git init -q && git config user.email "test@example.com" && git config user.name "test" )
  printf '{\n  "version": "1.0.0"\n}\n' > "$r/plugin.json"
  printf '# spec v1\n' > "$r/skills/spec/SKILL.md"
  printf '# AGENTS v1\n' > "$r/AGENTS.md"
  printf '# rules v1\n' > "$r/rules/foo.md"
  ( cd "$r" && git add -A && git commit -qm "init" )
  printf '# spec v2\n' > "$r/skills/spec/SKILL.md"
  ( cd "$r" && git add -A && git commit -qm "change shipped skill without bump" )
  echo "$r"
}
run_vbump() { ( cd "$1" && python3 scripts/check-version-bump.py HEAD~1 >/dev/null 2>"$TMP/vberr"; printf '%s' "$?" ) }

fixture r vbump_repo vb-shipped
out=$(run_vbump "$r"); err=$(cat "$TMP/vberr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"skills/spec/SKILL.md"*) c2=ok ;; *) c2=no ;; esac

( cd "$r" && git checkout -q HEAD~1 )
printf '{\n  "version": "1.1.0"\n}\n' > "$r/plugin.json"
printf '# spec v2\n' > "$r/skills/spec/SKILL.md"
( cd "$r" && git add -A && git commit -qm "change shipped skill with bump" )
out=$(run_vbump "$r")
[ "$out" = "0" ] && c0=ok || c0=no

# Contributor-only AGENTS.md edit passes unbumped (#240 retired by #364).
( cd "$r" && git checkout -q HEAD~1 )
printf '# AGENTS v2\n' > "$r/AGENTS.md"
( cd "$r" && git add -A && git commit -qm "edit AGENTS.md without bump" )
out=$(run_vbump "$r")
[ "$out" = "0" ] && c3=ok || c3=no

# rules/ is no longer in SHIPPED (#364).
( cd "$r" && git checkout -q HEAD~1 )
printf '# rules v2\n' > "$r/rules/foo.md"
( cd "$r" && git add -A && git commit -qm "edit rules without bump" )
out=$(run_vbump "$r")
[ "$out" = "0" ] && c4=ok || c4=no

[ "$c0$c1$c2$c3$c4" = "okokokokok" ] && report "check-version-bump enforces bumps on shipped paths and excludes rules/ and AGENTS.md" ok \
  || report "check-version-bump enforces bumps on shipped paths and excludes rules/ and AGENTS.md" no \
     "bumped-exit=$c0 unbumped-exit=$c1 unbumped-err=$c2 agents-unbumped=$c3 rules-not-shipped=$c4"



suite_file_ran version-bump
