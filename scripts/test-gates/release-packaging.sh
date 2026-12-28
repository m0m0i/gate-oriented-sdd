# --- release packaging: scripts/package-release.py -----------------------------
#
# #140. package-release.py bundles strictly runtime payload into gate-sdd.zip,
# preserving symlinks and permissions, and strictly excluding internal assets.

pkg_out="$TMP/pkg-dist/gate-sdd.zip"
pkg_unpacked="$TMP/pkg-unpacked"
rm -rf "$TMP/pkg-dist" "$pkg_unpacked" "$TMP/pkgerr"
mkdir -p "$TMP/pkg-dist" "$pkg_unpacked"

# 1. Run package-release against repo root
python3 "$ROOT/scripts/package-release.py" "$pkg_out" >/dev/null 2>"$TMP/pkgerr"
pkg_code="$?"
[ "$pkg_code" = "0" ] && [ -f "$pkg_out" ] && c_pkg0=ok || c_pkg0=no

# 2. Inspect zip contents for inclusion & exclusion
c_pkg1=$(python3 -c "
import zipfile, sys
try:
    with zipfile.ZipFile('$pkg_out') as zf:
        names = zf.namelist()
        # Must include runtime payload
        required = [
            'plugin.json',
            '.claude-plugin/plugin.json',
            '.claude-plugin/marketplace.json',
            'skills/spec/SKILL.md',
            'reviewers/_shared/reviewer-contract.md',
            'hooks/gate-lib.sh',
            'hooks/templates/antigravity.hooks.json',
            'assets/check-steering-anchors.sh',
            'README.md',
            'LICENSE',
        ]
        missing = [r for r in required if r not in names]
        # Must exclude internal development assets and contributor rules (#364)
        forbidden_prefixes = (
            '.specs/', '.steering/', '.work_logs/', 'scripts/',
            'evals/', 'docs/', '.github/', '.vscode/', '.git', 'rules/'
        )
        forbidden_exact = {'rules', 'AGENTS.md', 'GEMINI.md'}
        leaked = [n for n in names if n in forbidden_exact or any(n.startswith(p) for p in forbidden_prefixes)]
        if missing or leaked:
            print(f'missing={missing} leaked={leaked}', file=sys.stderr)
            sys.exit(1)
        print('ok')
except Exception as e:
    print(f'error: {e}', file=sys.stderr)
    sys.exit(1)
" 2>"$TMP/pkganalyze")
[ "$c_pkg1" = "ok" ] && c_pkg1=ok || c_pkg1=no

# 3. Unpack and verify manifest check passes on extracted tree
unzip -q "$pkg_out" -d "$pkg_unpacked" 2>/dev/null
python3 "$ROOT/scripts/check-manifests.py" "$pkg_unpacked" >/dev/null 2>"$TMP/pkgmanifesterr"
[ "$?" = "0" ] && c_pkg2=ok || c_pkg2=no

# 3b. Verify check-manifests fails closed on corrupted/tampered extracted tree:
# missing shipped file, injected rules/AGENTS.md, or injected AGENTS.md.
pkg_broken="$TMP/pkg-broken"
rm -rf "$pkg_broken" && cp -r "$pkg_unpacked" "$pkg_broken"
rm -f "$pkg_broken/plugin.json"
python3 "$ROOT/scripts/check-manifests.py" "$pkg_broken" >/dev/null 2>"$TMP/pkgbrokenerr"
[ "$?" = "1" ] && c_pkg2b=ok || c_pkg2b=no
err=$(cat "$TMP/pkgbrokenerr" 2>/dev/null)
case "$err" in *"missing: plugin.json"*) c_pkg2c=ok ;; *) c_pkg2c=no ;; esac

pkg_rules="$TMP/pkg-broken-rules"
rm -rf "$pkg_rules" && cp -r "$pkg_unpacked" "$pkg_rules"
mkdir -p "$pkg_rules/rules" && printf '# Leaked\n' > "$pkg_rules/rules/AGENTS.md"
python3 "$ROOT/scripts/check-manifests.py" "$pkg_rules" >/dev/null 2>"$TMP/pkgruleserr"
pkg_rules_rc="$?"
err=$(cat "$TMP/pkgruleserr" 2>/dev/null)
case "$pkg_rules_rc:$err" in 1:*"rules/ exists at the plugin root"*) c_pkg2d=ok ;; *) c_pkg2d=no ;; esac

pkg_agents="$TMP/pkg-broken-agents"
rm -rf "$pkg_agents" && cp -r "$pkg_unpacked" "$pkg_agents"
printf '# Contributor\n' > "$pkg_agents/AGENTS.md"
python3 "$ROOT/scripts/check-manifests.py" "$pkg_agents" >/dev/null 2>"$TMP/pkgagentserr"
pkg_agents_rc="$?"
err=$(cat "$TMP/pkgagentserr" 2>/dev/null)
case "$pkg_agents_rc:$err" in 1:*"AGENTS.md"*) c_pkg2e=ok ;; *) c_pkg2e=no ;; esac

# 4. Fail-closed: missing required runtime component in fixture repo fails closed
r="$TMP/pkg-fixture-missing"
rm -rf "$r" && mkdir -p "$r"
python3 "$ROOT/scripts/package-release.py" "$r/out.zip" --source "$r" >/dev/null 2>"$TMP/pkgfailerr"
pkg_fail_code="$?"
[ "$pkg_fail_code" = "1" ] && c_pkg3=ok || c_pkg3=no
err=$(cat "$TMP/pkgfailerr" 2>/dev/null)
case "$err" in *"missing required runtime component"*|*"missing: "*) c_pkg4=ok ;; *) c_pkg4=no ;; esac

[ "$c_pkg0$c_pkg1$c_pkg2$c_pkg2b$c_pkg2c$c_pkg2d$c_pkg2e$c_pkg3$c_pkg4" = "okokokokokokokokok" ] && report "package-release bundles runtime payload, excludes internal tooling, and fails closed" ok \
  || report "package-release bundles runtime payload, excludes internal tooling, and fails closed" no \
     "run-exit=$c_pkg0 contents=$c_pkg1 manifests=$c_pkg2 manifests-fail=$c_pkg2b manifests-fail-err=$c_pkg2c inject-rules=$c_pkg2d inject-agents=$c_pkg2e fail-closed-exit=$c_pkg3 fail-closed-err=$c_pkg4"



suite_file_ran release-packaging
