# --- guards: scripts/check-manifests.py ---------------------------------------
#
# #364 (replaces #145). The plugin ships no rules/ directory: Antigravity's plugin loader injects
# every Markdown file under rules/ into every consumer session (A10), and root GEMINI.md triggers a
# strict validation warning. Contributor instructions stay in root AGENTS.md in dogfood checkouts
# (has .specs/) and must never appear in unpacked release payloads (no .specs/).

manifest_repo() {
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/.claude-plugin" "$r/hooks/templates"
  cp "$ROOT/scripts/check-manifests.py" "$r/scripts/"
  chmod +x "$r/scripts/check-manifests.py"
  cp "$ROOT/.claude-plugin/plugin.json" "$r/.claude-plugin/"
  cp "$ROOT/plugin.json" "$r/"
  cp "$ROOT/.claude-plugin/marketplace.json" "$r/.claude-plugin/"
  cp "$ROOT/hooks/templates/claude-code.settings.json" "$r/hooks/templates/"
  cp "$ROOT/hooks/templates/antigravity.hooks.json" "$r/hooks/templates/"
  # #256: the plugin's own Claude Code hooks file, and the scripts its commands name. Copied
  # when present so the fixture stands on the tree as shipped; the cases below remove or
  # rewrite what they test.
  [ -f "$ROOT/.claude-plugin/hooks.json" ] && cp "$ROOT/.claude-plugin/hooks.json" "$r/.claude-plugin/"
  for f in "$ROOT"/hooks/*.sh; do cp "$f" "$r/hooks/"; done
  # #304 AC8: this repository's own Stop timeouts, held to gate-lib.sh's ceilings with the plugin's.
  mkdir -p "$r/.claude/agents"
  cp "$ROOT/.claude/settings.json" "$r/.claude/"
  cp "$ROOT/.claude/agents/gate-sdd-reviewer.md" "$r/.claude/agents/"
  printf '# AGENTS\n' > "$r/AGENTS.md"
  cp -R "$ROOT/reviewers" "$r/reviewers"
  cp -R "$ROOT/skills" "$r/skills"
  # #83: the three directory contracts init copies, and this repository's copies of them.
  mkdir -p "$r/assets" "$r/.specs/_archive" "$r/.work_logs"
  cp "$ROOT/assets/upgrade-install.py" "$r/assets/"
  [ -d "$ROOT/assets/directory-contracts" ] && cp -R "$ROOT/assets/directory-contracts" "$r/assets/"
  for f in .specs/README.md .specs/_archive/README.md .work_logs/README.md; do cp "$ROOT/$f" "$r/$f"; done
  echo "$r"
}
run_manifest() { ( cd "$1" && python3 scripts/check-manifests.py >/dev/null 2>"$TMP/mferr"; printf '%s' "$?" ) }

bad=""
fixture r manifest_repo mf-control
out=$(run_manifest "$r"); [ "$out" = "0" ] || bad="$bad[control=$out: $(tr '\n' ';' < "$TMP/mferr" | head -c 200)] "

fixture r manifest_repo mf-rules-populated
mkdir -p "$r/rules"; printf '# Leaked\n' > "$r/rules/AGENTS.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"rules/ exists at the plugin root"*) ;; *) bad="$bad[rules-populated=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-rules-empty
mkdir -p "$r/rules"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"rules/ exists at the plugin root"*) ;; *) bad="$bad[rules-empty=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-rules-symlink
ln -s ../nonexistent-rules "$r/rules"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"rules/ exists at the plugin root"*) ;; *) bad="$bad[rules-symlink=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-root-gemini-md
printf '# GEMINI\n' > "$r/GEMINI.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"GEMINI.md exists at the plugin root"*) ;; *) bad="$bad[gemini-md=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-release-agents-md
rm -r "$r/.specs" "$r/.work_logs"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"AGENTS.md"*) ;; *) bad="$bad[release-agents=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-missing-root
rm -f "$r/AGENTS.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"missing: AGENTS.md"*) ;; *) bad="$bad[missing-root=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-broken-symlink-root
rm -f "$r/AGENTS.md"; ln -s nonexistent-agents.md "$r/AGENTS.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"AGENTS.md"*) ;; *) bad="$bad[broken-symlink-root=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-dir-root
rm -f "$r/AGENTS.md"; mkdir -p "$r/AGENTS.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"AGENTS.md"*) ;; *) bad="$bad[dir-root=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

fixture r manifest_repo mf-badutf8-root
python3 -c 'import pathlib, sys; pathlib.Path(sys.argv[1]).write_bytes(b"\xff\xfe# bad\n")' "$r/AGENTS.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"AGENTS.md"*) ;; *) bad="$bad[badutf8-root=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac

[ -z "$bad" ] && report "check-manifests forbids rules/ and root GEMINI.md, forbids AGENTS.md in release payloads, and requires readable AGENTS.md in dogfood" ok \
  || report "check-manifests forbids rules/ and root GEMINI.md, forbids AGENTS.md in release payloads, and requires readable AGENTS.md in dogfood" no "$bad"

fixture r manifest_repo mf-unreadable-agents
chmod 000 "$r/AGENTS.md" 2>/dev/null
if cat "$r/AGENTS.md" >/dev/null 2>&1; then
  chmod 644 "$r/AGENTS.md" 2>/dev/null
  note_skip "mf/unreadable-agents-md" "permissions not enforced here (running as root?)"
else
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  chmod 644 "$r/AGENTS.md" 2>/dev/null
  case "$out:$err" in 1:*"AGENTS.md"*) u1=ok ;; *) u1="no(exit=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200))" ;; esac
  [ "$u1" = "ok" ] && report "check-manifests fails closed when dogfood AGENTS.md is unreadable" ok \
    || report "check-manifests fails closed when dogfood AGENTS.md is unreadable" no "$u1"
fi

# #83. init step 3 copies .specs/README.md, .specs/_archive/README.md and .work_logs/README.md
# from assets/directory-contracts/, and this repository's own copies are the ones it runs by.
# A missing source, or a source drifted from its dogfood copy, must fail and name the path.
fixture r manifest_repo mf-dc-missing
rm -f "$r/assets/directory-contracts/specs/_archive/README.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && d1=ok || d1=no
case "$err" in *"missing: assets/directory-contracts/specs/_archive/README.md"*) d2=ok ;; *) d2=no ;; esac

fixture r manifest_repo mf-dc-drift
printf 'drifted\n' >> "$r/.work_logs/README.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && d3=ok || d3=no
case "$err" in *"assets/directory-contracts/work_logs/README.md has drifted from .work_logs/README.md"*) d4=ok ;; *) d4=no ;; esac

fixture r manifest_repo mf-dc-no-dogfood
rm -f "$r/.specs/README.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && d5=ok || d5=no
case "$err" in *"missing: .specs/README.md"*) d6=ok ;; *) d6=no ;; esac

# A release payload ships no .specs/, .work_logs/, or AGENTS.md: the sources alone are required of it.
fixture r manifest_repo mf-dc-release
rm -r "$r/.specs" "$r/.work_logs" "$r/AGENTS.md"
out=$(run_manifest "$r"); [ "$out" = "0" ] && d7=ok || d7=no
rm -f "$r/assets/directory-contracts/work_logs/README.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"missing: assets/directory-contracts/work_logs/README.md"*) d8=ok ;; *) d8=no ;; esac

[ "$d1$d2$d3$d4$d5$d6$d7$d8" = "okokokokokokokok" ] && report "check-manifests holds the three directory contracts to their dogfood copies and fails closed" ok \
  || report "check-manifests holds the three directory contracts to their dogfood copies and fails closed" no \
     "missing-exit=$d1 missing-err=$d2 drift-exit=$d3 drift-err=$d4 no-dogfood-exit=$d5 no-dogfood-err=$d6 release=$d7 release-missing=$d8"

# #235. Claude Code registers every Markdown file under a plugin's agents/, at any depth, and
# Antigravity's loader processes the directory too. The reviewers, their rulebooks, the contract
# and the template lived there, so nine files that are not agents registered as agents beside
# three that only work once `init` has copied them into a project. They are in reviewers/ now,
# which neither harness scans. The validator also reads a CLAUDE.md at the plugin root as
# plugin content; this repository's is under .claude/. Either coming back must fail a turn
# here, because `claude plugin validate` is too slow to sit on the Validators line.

fixture r manifest_repo mf-agents-dir
mkdir -p "$r/agents/ts-reviewer/rules"; printf '# Rulebook\n' > "$r/agents/ts-reviewer/rules/types-and-style.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && a1=ok || a1=no
case "$err" in *"agents/ exists at the plugin root"*) a2=ok ;; *) a2=no ;; esac

# An empty agents/ is still the directory both harnesses scan: the next file lands registered.
fixture r manifest_repo mf-agents-empty
mkdir -p "$r/agents"
out=$(run_manifest "$r"); [ "$out" = "1" ] && a3=ok || a3=no

fixture r manifest_repo mf-root-claude-md
printf '@AGENTS.md\n' > "$r/CLAUDE.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && a4=ok || a4=no
case "$err" in *"CLAUDE.md exists at the plugin root"*) a5=ok ;; *) a5=no ;; esac

# The same file where this repository keeps it is not at the root, and must not be asked about.
fixture r manifest_repo mf-dot-claude-md
mkdir -p "$r/.claude"; printf '@../AGENTS.md\n' > "$r/.claude/CLAUDE.md"
out=$(run_manifest "$r"); [ "$out" = "0" ] && a6=ok || a6=no

[ "$a1$a2$a3$a4$a5$a6" = "okokokokokok" ] && report "check-manifests fails on an agents/ directory or a CLAUDE.md at the plugin root" ok \
  || report "check-manifests fails on an agents/ directory or a CLAUDE.md at the plugin root" no \
     "agents-exit=$a1 agents-err=$a2 empty-agents-exit=$a3 claude-md-exit=$a4 claude-md-err=$a5 dot-claude=$a6"

# #235. While the reviewers were plugin agents, `claude plugin validate` read their frontmatter.
# They are not agents now, so nothing upstream does, and a reviewer copied into a project with
# no `name` does not register there. The other direction was only ever a judgment rule (C-7): a
# rulebook or the contract that gains frontmatter registers as an agent in the project's
# directory, which is the defect #235 removed from the plugin.

fixture r manifest_repo mf-rv-nofm
printf '# ts-reviewer\n\nNo frontmatter.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f1=ok || f1=no
case "$err" in *"reviewers/ts-reviewer.md"*"no frontmatter"*) f2=ok ;; *) f2=no ;; esac

fixture r manifest_repo mf-rv-name
sed 's/^name: python-reviewer$/name: py-reviewer/' "$ROOT/reviewers/python-reviewer.md" > "$r/reviewers/python-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f3=ok || f3=no
case "$err" in *"reviewers/python-reviewer.md"*"py-reviewer"*) f4=ok ;; *) f4=no ;; esac

fixture r manifest_repo mf-rv-nodesc
grep -v '^description:' "$ROOT/reviewers/dart-flutter-reviewer.md" > "$r/reviewers/dart-flutter-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f5=ok || f5=no
case "$err" in *"reviewers/dart-flutter-reviewer.md"*"description"*) f6=ok ;; *) f6=no ;; esac

fixture r manifest_repo mf-rv-rulebook-fm
{ printf -- '---\nname: types-and-style\ndescription: a rulebook\n---\n'; cat "$ROOT/reviewers/ts-reviewer/rules/types-and-style.md"; } > "$r/reviewers/ts-reviewer/rules/types-and-style.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f7=ok || f7=no
case "$err" in *"reviewers/ts-reviewer/rules/types-and-style.md"*"carries frontmatter"*) f8=ok ;; *) f8=no ;; esac

fixture r manifest_repo mf-rv-contract-fm
{ printf -- '---\nname: reviewer-contract\n---\n'; cat "$ROOT/reviewers/_shared/reviewer-contract.md"; } > "$r/reviewers/_shared/reviewer-contract.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f9=ok || f9=no
case "$err" in *"reviewers/_shared/reviewer-contract.md"*"carries frontmatter"*) f10=ok ;; *) f10=no ;; esac

# A check that found no reviewer to read has verified nothing, and must not say it passed.
fixture r manifest_repo mf-rv-none
rm -rf "$r/reviewers"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && f11=ok || f11=no
case "$err" in *"no reviewer"*) f12=ok ;; *) f12=no ;; esac

# The template's name is a placeholder until `init` substitutes it, and must not be compared.
fixture r manifest_repo mf-rv-control
out=$(run_manifest "$r"); [ "$out" = "0" ] && f13=ok || f13=no

[ "$f1$f2$f3$f4$f5$f6$f7$f8$f9$f10$f11$f12$f13" = "okokokokokokokokokokokokok" ] && report "check-manifests holds a reviewer to its frontmatter and a rulebook to having none" ok \
  || report "check-manifests holds a reviewer to its frontmatter and a rulebook to having none" no \
     "nofm=$f1/$f2 name=$f3/$f4 nodesc=$f5/$f6 rulebook-fm=$f7/$f8 contract-fm=$f9/$f10 none=$f11/$f12 control=$f13"

# #362 AC2, AC6. Shipped reviewers in `reviewers/` (the template included) and this repository's
# `.claude/agents/gate-sdd-reviewer.md` keep Claude Code's `tools: Read, Grep, Glob, Bash` and
# `model: inherit`, while `assets/upgrade-install.py`'s Antigravity frontmatter transform must emit
# `subagent: true`, `mainAgent: false`, `tools: [read_file, run_command, manage_task]`, exclude
# `view_file` and every write or subagent tool, and leave every body byte after `---` untouched.
mf362_bad=""
fixture r manifest_repo mf-rv-notools; grep -v '^tools:' "$ROOT/reviewers/python-reviewer.md" > "$r/reviewers/python-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"reviewers/python-reviewer.md"*"tools"*) ;; *) mf362_bad="${mf362_bad}cc-tools=$out " ;; esac

fixture r manifest_repo mf-rv-nomodel; grep -v '^model:' "$ROOT/reviewers/_template/reviewer.md" > "$r/reviewers/_template/reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"reviewers/_template/reviewer.md"*"model"*) ;; *) mf362_bad="${mf362_bad}tpl-model=$out " ;; esac

fixture r manifest_repo mf-rv-dogfood; sed 's/^tools: .*/tools: [read_file, run_command, manage_task]/' "$ROOT/.claude/agents/gate-sdd-reviewer.md" > "$r/.claude/agents/gate-sdd-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*".claude/agents/gate-sdd-reviewer.md"*"tools"*) ;; *) mf362_bad="${mf362_bad}dogfood-tools=$out " ;; esac

fixture r manifest_repo mf-rv-noupgrade; rm -f "$r/assets/upgrade-install.py"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"upgrade-install.py"*) ;; *) mf362_bad="${mf362_bad}missing-upgrade=$out " ;; esac

fixture r manifest_repo mf-rv-space-delim; sed '1s/^---$/--- /' "$ROOT/reviewers/python-reviewer.md" > "$r/reviewers/python-reviewer.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"Traceback"*) mf362_bad="${mf362_bad}space-delim=traceback " ;; 1:*"reviewers/python-reviewer.md"*) ;; *) mf362_bad="${mf362_bad}space-delim=$out " ;; esac

for label in scalar nosubagent maintrue norun viewfile writefile subagenttool bodydrift; do
  fixture r manifest_repo "mf-rv-ag-$label"
  python3 - "$r/assets/upgrade-install.py" "$label" <<'PYM'
import pathlib, sys
p = pathlib.Path(sys.argv[1]); kind = sys.argv[2]; t = p.read_text()
rep = {
    "scalar": ('f"tools: [{\', \'.join(ANTIGRAVITY_REVIEWER_TOOLS)}]"', '"tools: Read, Grep, Glob, Bash"'),
    "nosubagent": ('        "subagent: true",\n', ""),
    "maintrue": ('"mainAgent: false"', '"mainAgent: true"'),
    "norun": ('"run_command", ', ""),
    "viewfile": ('"manage_task"', '"manage_task", "view_file"'),
    "writefile": ('"manage_task"', '"manage_task", "write_file"'),
    "subagenttool": ('"manage_task"', '"manage_task", "invoke_subagent"'),
    "bodydrift": ('+ info["tail"]', '+ info["tail"] + b" "'),
}[kind]
if rep[0] not in t:
    raise SystemExit(f"missing target {rep[0]!r}")
p.write_text(t.replace(rep[0], rep[1], 1))
PYM
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  case "$out:$err" in 1:*"Traceback"*) mf362_bad="${mf362_bad}ag-$label=traceback " ;; 1:*upgrade-install.py*) ;; *) mf362_bad="${mf362_bad}ag-$label=$out " ;; esac
done
[ -z "$mf362_bad" ] && report "check-manifests holds Claude Code reviewer frontmatter and upgrade-install's Antigravity transform" ok \
  || report "check-manifests holds Claude Code reviewer frontmatter and upgrade-install's Antigravity transform" no "$mf362_bad"

# #144. check-manifests.py pairs Claude Code SessionStart with Antigravity PreInvocation
# for steering digest injection. Omitting PreInvocation, or writing it in tool-style nested
# form, must fail closed.

fixture r manifest_repo mf-missing-preinv
python3 -c "
import json
p = '$r/hooks/templates/antigravity.hooks.json'
d = json.load(open(p))
if 'PreInvocation' in d.get('gate-sdd', {}):
    del d['gate-sdd']['PreInvocation']
json.dump(d, open(p, 'w'), indent=2)
"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"Antigravity hooks template is missing PreInvocation"*|*"hook events differ"*) c8=ok ;; *) c8=no ;; esac

fixture r manifest_repo mf-nested-preinv
python3 -c "
import json
p = '$r/hooks/templates/antigravity.hooks.json'
d = json.load(open(p))
d['gate-sdd']['PreInvocation'] = [{'matcher': '.*', 'hooks': [{'type': 'command', 'command': 'exit 0'}]}]
json.dump(d, open(p, 'w'), indent=2)
"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"antigravity PreInvocation: non-tool events need the flat {type, command} form"*) c10=ok ;; *) c10=no ;; esac

[ "$c7$c8$c9$c10" = "okokokok" ] && report "check-manifests enforces PreInvocation on Antigravity in flat form" ok \
  || report "check-manifests enforces PreInvocation on Antigravity in flat form" no \
     "missing-preinv-exit=$c7 missing-preinv-err=$c8 nested-preinv-exit=$c9 nested-preinv-err=$c10"

# #324 AC3. The fast check's envelope, matcher and group are what keep Antigravity's parser quiet
# and the gates' switch separate, and each is one edit from gone with every test above still
# green, because those run a rendered copy and not the template's own text. So check-manifests
# holds the template: a mutation of each must fail, naming the group and what is wrong.
# $1 = name, $2 = a python statement over the template loaded as `d`.
mutate_agy_template() {
  fixture r manifest_repo "$1"
  python3 -c "
import json, sys
p = sys.argv[1]
d = json.load(open(p))
exec(sys.argv[2])
json.dump(d, open(p, 'w'), indent=2)
" "$r/hooks/templates/antigravity.hooks.json" "$2"
  echo "$r"
}
fc_hook="d['gate-sdd-fast-check']['PostToolUse'][0]"

# 379. #324 AC3 — the matcher widened back to ".*": the fast check runs after every read again.
fixture r mutate_agy_template mf-fc-matcher "$fc_hook['matcher'] = '.*'"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *"gate-sdd-fast-check PostToolUse: the matcher"*) c1=ok ;; *) c1=no ;; esac || c1=no

# 380. #324 AC3 — the envelope dropped: the check's stdout is the hook's result again.
fixture r mutate_agy_template mf-fc-bare "$fc_hook['hooks'][0]['command'] = 'cd \"\$(git rev-parse --show-toplevel 2>/dev/null || pwd)\" && {{FAST_CHECK}}'"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *"gate-sdd-fast-check PostToolUse: the command"*) c2=ok ;; *) c2=no ;; esac || c2=no

# 381. #324 AC3, AC4 — the fast check moved back into the gates' group, under their one switch.
fixture r mutate_agy_template mf-fc-in-gates "d['gate-sdd']['PostToolUse'] = d.pop('gate-sdd-fast-check')['PostToolUse']"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *"gate-sdd: PostToolUse"*) c3=ok ;; *) c3=no ;; esac || c3=no

# 382. #324 AC3 — a group shipped switched off: on the gates' group, no gate runs anywhere.
fixture r mutate_agy_template mf-gates-off "d['gate-sdd']['enabled'] = False"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *'gate-sdd: "enabled"'*) c4=ok ;; *) c4=no ;; esac || c4=no

[ "$c1$c2$c3$c4" = okokokok ] && report "check-manifests holds the fast check's matcher, envelope and group" ok \
  || report "check-manifests holds the fast check's matcher, envelope and group" no \
     "matcher=$c1 envelope=$c2 in-gates=$c3 gates-off=$c4 (last stderr: $(head -c 300 "$TMP/mferr"))"

# 383. #324 AC8 — Claude Code gives the model a PostToolUse hook's stderr on exit 2 only; exit 1 is a
# non-blocking error and stdout goes to the debug log. A linter exits 1 with its diagnostics on
# stdout, so the template's bare `{{FAST_CHECK}}` reached nobody, though docs/fidelity.md said
# "exit 2 to stderr". The rendered command must exit 2 with the check's output, both streams, on
# stderr when the check fails, exit 0 when it passes, and leave stdout empty either way. A
# compound check that calls `exit` must not decide the hook's code.
r="$TMP/cc-fast-check"; mkdir -p "$r"
cc_fast_cmd() {
  python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
print(d['hooks']['PostToolUse'][0]['hooks'][0]['command'].replace('{{FAST_CHECK}}', sys.argv[2]))
" "$ROOT/hooks/templates/claude-code.settings.json" "$1"
}
cmd=$(cc_fast_cmd 'echo LINT-STDOUT; echo LINT-STDERR >&2; exit 1')
( cd "$r" && sh -c "$cmd" </dev/null >"$TMP/cc_fc_out" 2>"$TMP/cc_fc_err"; echo "$?" >"$TMP/cc_fc_rc" )
[ "$(cat "$TMP/cc_fc_rc")" = 2 ] && c1=ok || c1=no
[ ! -s "$TMP/cc_fc_out" ] && grep -q LINT-STDOUT "$TMP/cc_fc_err" && grep -q LINT-STDERR "$TMP/cc_fc_err" && c2=ok || c2=no
cmd=$(cc_fast_cmd 'echo All checks passed!')
( cd "$r" && sh -c "$cmd" </dev/null >"$TMP/cc_fc_out" 2>/dev/null; echo "$?" >"$TMP/cc_fc_rc" )
[ "$(cat "$TMP/cc_fc_rc")" = 0 ] && [ ! -s "$TMP/cc_fc_out" ] && c3=ok || c3=no
cmd=$(cc_fast_cmd 'echo STEP-ONE; exit 3; echo NEVER')
( cd "$r" && sh -c "$cmd" </dev/null >/dev/null 2>"$TMP/cc_fc_err"; echo "$?" >"$TMP/cc_fc_rc" )
[ "$(cat "$TMP/cc_fc_rc")" = 2 ] && grep -q STEP-ONE "$TMP/cc_fc_err" && ! grep -q NEVER "$TMP/cc_fc_err" && c4=ok || c4=no
[ "$c1$c2$c3$c4" = okokokok ] && report "the Claude Code fast check exits 2 with its output on stderr when it fails" ok \
  || report "the Claude Code fast check exits 2 with its output on stderr when it fails" no \
     "fail-exit2=$c1 output-on-stderr=$c2 pass-exit0-quiet=$c3 compound-exit=$c4 (command: $cmd)"

# 384. #324 AC8 — the same envelope held by check-manifests, which reads the template itself.
fixture r manifest_repo mf-cc-bare
python3 -c "
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d['hooks']['PostToolUse'][0]['hooks'][0]['command'] = '{{FAST_CHECK}}'
json.dump(d, open(p, 'w'), indent=2)
" "$r/hooks/templates/claude-code.settings.json"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *"claude-code PostToolUse: the command"*) c1=ok ;; *) c1=no ;; esac || c1=no
[ "$c1" = ok ] && report "check-manifests holds the Claude Code fast check's envelope" ok \
  || report "check-manifests holds the Claude Code fast check's envelope" no "exit=$out stderr=$(head -c 300 "$TMP/mferr")"

# 391. #324 review round 1, LOW — the group rule compared only the template's object members, so a
#      stray scalar at its root, such as `"enabled": false` written beside the groups rather than in
#      one, passed "exactly these groups" unseen. Every top-level key is a group or an error.
fixture r mutate_agy_template mf-root-scalar "d['enabled'] = False"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] && case "$err" in *"the template's groups are"*"enabled"*) c1=ok ;; *) c1=no ;; esac || c1=no
[ "$c1" = ok ] && report "check-manifests fails a stray key at the Antigravity template's root" ok \
  || report "check-manifests fails a stray key at the Antigravity template's root" no "exit=$out stderr=$(head -c 300 "$TMP/mferr")"

# 400. #302 AC5 — check-manifests fails a template whose Stop command for either gate lost the
#      marker. On main there is no marker to lose and the check says nothing.
gbh_res=''
for i in 0 1; do
  fixture r mutate_agy_template "mf-marker-$i" "e = d['gate-sdd']['Stop'][$i]; e['command'] = e['command'].replace('GATE_SDD_HARNESS=antigravity ', '')"
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  [ "$out" = 1 ] && case "$err" in *"GATE_SDD_HARNESS=antigravity"*) gbh_res="$gbh_res ok" ;; *) gbh_res="$gbh_res stop$i" ;; esac || gbh_res="$gbh_res stop$i=$out"
done
[ "$gbh_res" = " ok ok" ] && report "check-manifests fails an Antigravity Stop command without the harness marker" ok \
  || report "check-manifests fails an Antigravity Stop command without the harness marker" no "$gbh_res $(head -c 300 "$TMP/mferr")"



# 154. A hook-template comparison that could not run is not a comparison that agreed.
#
# `if cc_hooks.is_file() and agy_hooks.is_file():` had no else, so a template that was renamed,
# moved or unreadable skipped the whole event-pairing block and fell through to
# `check-manifests: both manifests agree` — same sentence, less checking, same exit code. That
# pairing is the one thing this guard exists for: it is what keeps Claude Code's SessionStart
# and Antigravity's PreInvocation from drifting apart, and AGENTS.md's parity claim rests on
# it. The control half above already proves a present pair passes. #39.
run_manifest_out() { ( cd "$1" && python3 scripts/check-manifests.py >"$TMP/mfout" 2>"$TMP/mferr"; printf '%s' "$?" ) }

fixture r manifest_repo mf-no-agy-template; rm -f "$r/hooks/templates/antigravity.hooks.json"
out=$(run_manifest_out "$r")
[ "$out" = "1" ] && c0=ok || c0=no
case "$(cat "$TMP/mfout")" in *"both manifests agree"*) c1=no ;; *) c1=ok ;; esac
case "$(cat "$TMP/mferr")" in *"antigravity.hooks.json"*) c2=ok ;; *) c2=no ;; esac

fixture r manifest_repo mf-no-cc-template; rm -f "$r/hooks/templates/claude-code.settings.json"
out=$(run_manifest_out "$r")
[ "$out" = "1" ] && c3=ok || c3=no
case "$(cat "$TMP/mferr")" in *"claude-code.settings.json"*) c4=ok ;; *) c4=no ;; esac

# Present and unreadable, which `is_file()` cannot tell from present and fine, and which
# reached the same success line by a second route: read_text() raising inside load().
fixture r manifest_repo mf-unread-template
chmod 000 "$r/hooks/templates/antigravity.hooks.json" 2>/dev/null
if cat "$r/hooks/templates/antigravity.hooks.json" >/dev/null 2>&1; then
  chmod 644 "$r/hooks/templates/antigravity.hooks.json" 2>/dev/null
  c5=ok; c6=ok
  note_skip "manifests/unreadable-template" "permissions not enforced here (running as root?)"
else
  out=$(run_manifest_out "$r")
  chmod 644 "$r/hooks/templates/antigravity.hooks.json" 2>/dev/null
  [ "$out" = "1" ] && c5=ok || c5=no
  # It already exited 1 here, on an unhandled PermissionError out of read_text() -- fail-closed
  # by accident rather than by decision, and a traceback is not a diagnosis. The guard has to
  # SAY which file it could not read, or the reader goes looking for a bug in the guard.
  case "$(cat "$TMP/mferr")" in *Traceback*) c6=no ;; *"cannot read"*) c6=ok ;; *) c6=no ;; esac
fi

# `json.loads("null")` returns None and raises nothing, so load() hands back the same sentinel
# as a failed read with NOTHING recorded in errors — and a sentinel test then skips the
# comparison and falls through to the success line. AC3's defect reached through AC3's fix.
fixture r manifest_repo mf-null-template; printf 'null\n' > "$r/hooks/templates/antigravity.hooks.json"
out=$(run_manifest_out "$r")
[ "$out" = "1" ] && c7=ok || c7=no
case "$(cat "$TMP/mfout")" in *"both manifests agree"*) c8=no ;; *) c8=ok ;; esac

# Valid JSON that is not an object. `or {}` used to normalise this into a named event
# mismatch; dropping it leaves .get() to raise, and a traceback is not a diagnosis.
fixture r manifest_repo mf-list-template; printf '[]\n' > "$r/hooks/templates/claude-code.settings.json"
out=$(run_manifest_out "$r")
[ "$out" = "1" ] && c9=ok || c9=no
case "$(cat "$TMP/mferr")" in *Traceback*) c10=no ;; *"not an object"*) c10=ok ;; *) c10=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10" = "okokokokokokokokokokok" ] \
  && report "an absent or unreadable hook template fails rather than agreeing" ok \
  || report "an absent or unreadable hook template fails rather than agreeing" no \
     "agy-exit=$c0 not-claimed=$c1 agy-named=$c2 cc-exit=$c3 cc-named=$c4 unread-exit=$c5 unread-diag=$c6 null-exit=$c7 null-not-claimed=$c8 list-exit=$c9 list-diag=$c10"

# 210–214. #256 AC8 — the Claude Code gates ship from .claude-plugin/hooks.json, and the guard
#      holds that file the way it holds the two templates. The control is a pin: the tree as
#      shipped passes before and after. The old guard knew nothing about the file and exited 0 on
#      every fixture 211–214 builds, so those cases were red against it; they are what AC8 means
#      by covered.
fixture r manifest_repo mf-hooks-control
out=$(run_manifest "$r"); [ "$out" = "0" ] && report "check-manifests accepts the plugin's hooks file as shipped" ok \
  || report "check-manifests accepts the plugin's hooks file as shipped" no "exit=$out: $(cat "$TMP/mferr" | tr '\n' ';' | head -c 300)"

# 211. A hooks.json where Antigravity reads one. hooks/hooks.json is Claude Code's default
#      location, merged with the declared path and inside the directory Antigravity loads; a
#      root hooks.json is Antigravity's own plugin location. Either carries Claude Code's nested
#      Stop shape into a file Antigravity parses, which invalidates its whole hooks file.
fixture r manifest_repo mf-stray-hooks; cp "$r/.claude-plugin/hooks.json" "$r/hooks/hooks.json" 2>/dev/null || printf '{}' > "$r/hooks/hooks.json"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && a=ok || a=no
case "$err" in *"hooks/hooks.json"*) a2=ok ;; *) a2=no ;; esac
fixture r manifest_repo mf-root-hooks; printf '{}' > "$r/hooks.json"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && b=ok || b=no
case "$err" in *"hooks.json exists at the plugin root"*) b2=ok ;; *) b2=no ;; esac
[ "$a$a2$b$b2" = "okokokok" ] && report "check-manifests fails on a hooks.json where Antigravity would read it" ok \
  || report "check-manifests fails on a hooks.json where Antigravity would read it" no "hooks/=$a named=$a2 root=$b named=$b2"

# 212. The file and the field. Absent file: the plugin ships no gates on Claude Code, which is
#      the install-level fail-open. Field absent while the file exists: unregistered, same
#      result. Field naming a missing file, or a file that is not a JSON object: the same.
fixture r manifest_repo mf-no-hooks-file; rm -f "$r/.claude-plugin/hooks.json"
out=$(run_manifest "$r"); [ "$out" = "1" ] && a=ok || a=no
fixture r manifest_repo mf-no-hooks-field
python3 - "$r/.claude-plugin/plugin.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d.pop("hooks", None); json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && b=ok || b=no
case "$err" in *'"hooks"'*) b2=ok ;; *) b2=no ;; esac
fixture r manifest_repo mf-hooks-field-missing-file
python3 - "$r/.claude-plugin/plugin.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["hooks"] = "./.claude-plugin/nowhere.json"; json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); [ "$out" = "1" ] && c=ok || c=no
fixture r manifest_repo mf-hooks-not-object; printf '[]' > "$r/.claude-plugin/hooks.json"
out=$(run_manifest "$r"); [ "$out" = "1" ] && d=ok || d=no
[ "$a$b$b2$c$d" = "okokokokok" ] && report "check-manifests requires the hooks file, and the manifest field that names it" ok \
  || report "check-manifests requires the hooks file, and the manifest field that names it" no "no-file=$a no-field=$b named=$b2 field-dangling=$c not-object=$d"

# 213. A command that names a script the plugin does not ship. The file is read by Claude
#      Code and run by nobody until a turn ends, so a typo here is a gate that exits 127.
fixture r manifest_repo mf-hooks-missing-script
python3 - "$r/.claude-plugin/hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
for entries in d["hooks"].values():
    for e in entries:
        for h in e["hooks"]:
            h["command"] = h["command"].replace("quality-gate.sh", "nothing.sh")
json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && a=ok || a=no
case "$err" in *"nothing.sh"*) a2=ok ;; *) a2=no ;; esac
[ "$a$a2" = "okok" ] && report "check-manifests fails a hooks command naming a script the plugin does not ship" ok \
  || report "check-manifests fails a hooks command naming a script the plugin does not ship" no "exit=$a named=$a2"

# 214. Event parity, with the plugin file in the union. The Claude Code side is now the plugin
#      file plus the project template; together they must still pair with Antigravity's
#      template as the two templates paired before. Drop Stop from the plugin file and the
#      Claude Code side enforces less than Antigravity's; drop SessionStart and the digest
#      has no event.
fixture r manifest_repo mf-hooks-no-stop
python3 - "$r/.claude-plugin/hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["hooks"].pop("Stop"); json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && a=ok || a=no
case "$err" in *"hook events differ"*) a2=ok ;; *) a2=no ;; esac
fixture r manifest_repo mf-hooks-no-start
python3 - "$r/.claude-plugin/hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["hooks"].pop("SessionStart"); json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && b=ok || b=no
case "$err" in *"SessionStart"*) b2=ok ;; *) b2=no ;; esac
#      Per gate, not only per event: the plugin file is now the ONLY place the Claude Code
#      review gate is declared, so a Stop that kept quality-gate.sh and lost review-gate.sh
#      shipped the review gate to no Claude Code project while the event set still matched.
#      Review round 1's MEDIUM.
fixture r manifest_repo mf-hooks-one-gate
python3 - "$r/.claude-plugin/hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["hooks"]["Stop"] = [e for e in d["hooks"]["Stop"] if "quality-gate.sh" in json.dumps(e)]
json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && c=ok || c=no
case "$err" in *"review-gate.sh"*) c2=ok ;; *) c2=no ;; esac
#      Both directions: the Antigravity template is the only place ITS gates are declared, so
#      a review-gate.sh lost from its Stop must fail the same way. Review round 2.
fixture r manifest_repo mf-agy-one-gate
python3 - "$r/hooks/templates/antigravity.hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
env = next(v for k, v in d.items() if isinstance(v, dict) and "Stop" in v)
env["Stop"] = [e for e in env["Stop"] if "review-gate.sh" not in json.dumps(e)]
json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && d=ok || d=no
case "$err" in *"review-gate.sh"*) d2=ok ;; *) d2=no ;; esac
#      And every command in the plugin file goes through the wrapper: a gate run directly loses
#      the .steering/ guard and the stand-down, and every project on the machine gets the
#      gate's bootstrap block at Stop. Review round 2.
fixture r manifest_repo mf-no-wrapper
python3 - "$r/.claude-plugin/hooks.json" <<'PYX'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
for e in d["hooks"]["Stop"]:
    for h in e["hooks"]:
        if "review-gate.sh" in h["command"]:
            h["command"] = 'sh "${CLAUDE_PLUGIN_ROOT}/hooks/review-gate.sh"'
json.dump(d, open(p, "w"), indent=2)
PYX
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr"); [ "$out" = "1" ] && e=ok || e=no
case "$err" in *"plugin-gate.sh"*) e2=ok ;; *) e2=no ;; esac
[ "$a$a2$b$b2$c$c2$d$d2$e$e2" = "okokokokokokokokokok" ] && report "check-manifests pairs the plugin's hook events, and the gates under them, with Antigravity's template" ok \
  || report "check-manifests pairs the plugin's hook events, and the gates under them, with Antigravity's template" no "no-stop=$a differ=$a2 no-start=$b named=$b2 one-gate=$c names-gate=$c2 agy-one-gate=$d agy-names=$d2 no-wrapper=$e names-wrapper=$e2"

# 334–336. #304 AC8 — every shipped Stop `timeout` is its gate's ceiling, read from gate-lib.sh. A
#      gate bounds itself by the shortest timeout it can see, so a file shipped below the ceiling
#      lowers every project's budget, and one above it gives a deadline the harness does not honour.
#      The control is case 210, which is the tree as shipped. RED on `main`, whose check read no
#      timeout and exited 0 on every fixture below.
mf_timeout() { # mf_timeout <file> <gate script> <seconds> — set that gate's Stop timeout, in either shape
  python3 - "$@" <<'PYX'
import json, sys
p, gate, t = sys.argv[1], sys.argv[2], int(sys.argv[3]); d = json.load(open(p))
def walk(n):
    if isinstance(n, dict):
        if gate in str(n.get("command", "")): n["timeout"] = t
        for v in n.values(): walk(v)
    elif isinstance(n, list):
        for v in n: walk(v)
walk(d); json.dump(d, open(p, "w"), indent=2)
PYX
}

# 334. One mismatch in each of the three files, each named with its gate and the ceiling it should
#      carry. RED-CAPABLE under "compare the plugin's file only", and under "skip this repository's
#      settings".
bad=""; n=0
while read -r f g t c; do
  n=$((n + 1)); fixture r manifest_repo "mf-timeout-$n"; mf_timeout "$r/$f" "$g" "$t"
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  [ "$out" = 1 ] || bad="$bad[$f: exit=$out] "
  case "$err" in *"$f"*"$g"*"$t"*"$c"*) ;; *) bad="$bad[$f: $(printf '%s' "$err" | tr '\n' ';' | head -c 240)] " ;; esac
done <<'EOF'
.claude-plugin/hooks.json quality-gate.sh 599 600
hooks/templates/antigravity.hooks.json review-gate.sh 119 120
.claude/settings.json quality-gate.sh 180 600
EOF
[ -z "$bad" ] && report "check-manifests fails a Stop timeout that is not its gate's ceiling, in each of the three files" ok \
  || report "check-manifests fails a Stop timeout that is not its gate's ceiling, in each of the three files" no "$bad"

# 335. This repository's `.claude/settings.json` missing fails, because this is a check on this
#      repository; a release payload, which ships no `.specs/`, `.work_logs/` or `.claude/`, passes
#      without it, as it passes without the directory contracts' dogfood. RED-CAPABLE under "skip a
#      file that is not there".
fixture r manifest_repo mf-no-settings; rm -f "$r/.claude/settings.json"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
case "$out:$err" in 1:*"missing: .claude/settings.json"*) a=ok ;; *) a="no(exit=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200))" ;; esac
fixture r manifest_repo mf-release-no-settings; rm -r "$r/.claude" "$r/.specs" "$r/.work_logs" "$r/AGENTS.md"
out=$(run_manifest "$r"); [ "$out" = 0 ] && b=ok || b="no(exit=$out: $(tr '\n' ';' < "$TMP/mferr" | head -c 200))"
[ "$a$b" = "okok" ] && report "check-manifests requires this repository's settings, and not of a release payload" ok \
  || report "check-manifests requires this repository's settings, and not of a release payload" no "dogfood=$a release=$b"

# 338. #304 AC8 — this repository's `.claude/settings.json` that is valid JSON but no object (`[]`,
#      `null`) fails, naming the file: the timeout comparison cannot run on it, and a comparison
#      that could not run is not one that agreed (#39). RED-CAPABLE under "skip a document that is
#      not a dict", which exits 0 in silence.
bad=""
for j in '[]' 'null'; do
  fixture r manifest_repo "mf-settings-$j"; printf '%s\n' "$j" > "$r/.claude/settings.json"
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  case "$out:$err" in "1:"*".claude/settings.json"*"not an object"*) ;; *) bad="$bad[$j: exit=$out $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac
done
[ -z "$bad" ] && report "check-manifests fails this repository's settings when they hold no object" ok \
  || report "check-manifests fails this repository's settings when they hold no object" no "$bad"

# 336. A ceiling gate-lib.sh does not state fails, naming the constant; and a ceiling moved in
#      gate-lib.sh alone fails every file that still carries the old one, which is what makes the
#      library the one place it is written. RED-CAPABLE under "default a missing constant" and
#      under "a literal 600 in check-manifests.py".
bad=""
for c in _gate_qg_ceiling _gate_rg_ceiling; do
  fixture r manifest_repo "mf-noconst-$c"; sed "/^$c=/d" "$r/hooks/gate-lib.sh" > "$r/lib.tmp" && mv "$r/lib.tmp" "$r/hooks/gate-lib.sh"
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  case "$out:$err" in 1:*"$c"*) ;; *) bad="$bad[$c: exit=$out: $(printf '%s' "$err" | tr '\n' ';' | head -c 200)] " ;; esac
done
fixture r manifest_repo mf-moved-ceiling; sed 's/^_gate_qg_ceiling=600$/_gate_qg_ceiling=601/' "$r/hooks/gate-lib.sh" > "$r/lib.tmp" && mv "$r/lib.tmp" "$r/hooks/gate-lib.sh"
grep -q '^_gate_qg_ceiling=601$' "$r/hooks/gate-lib.sh" || bad="$bad[the fixture's library has no _gate_qg_ceiling=600 to move] "
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = 1 ] || bad="$bad[moved: exit=$out] "
for f in .claude-plugin/hooks.json hooks/templates/antigravity.hooks.json .claude/settings.json; do
  case "$err" in *"$f"*601*) ;; *) bad="$bad[moved: $f not named] " ;; esac
done
[ -z "$bad" ] && report "check-manifests reads each gate's ceiling from gate-lib.sh, and fails without it" ok \
  || report "check-manifests reads each gate's ceiling from gate-lib.sh, and fails without it" no "$bad"

suite_file_ran manifests
