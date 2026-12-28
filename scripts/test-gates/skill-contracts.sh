# --- guards: scripts/check-skill-contracts.py --------------------------------------
#
# #113. The other half of the same fix. check-templates.py above catches a spec that defers
# a task; this catches the instruction that tells authors not to being edited out of the
# shipped skill. They fail in opposite directions, and only this one reaches consumers —
# scripts/ is not shipped, skills/ is.
#
# The guard had no case here at all before this, which is the guard-shaped hole #16 and #35
# are both about: .steering/structure.md makes this file the project's whole notion of test
# coverage, so a guard nothing exercises is a guard that can stop working unnoticed.

# The real skills/ tree and the shared reviewer contract, which CONTRACTS also reads since #329,
# so the control asserts every needle in CONTRACTS is genuinely present rather than asserting it
# against a fixture built to satisfy it.
contracts_repo() {
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/reviewers"
  cp "$ROOT/scripts/check-skill-contracts.py" "$r/scripts/"
  chmod +x "$r/scripts/check-skill-contracts.py"
  cp -R "$ROOT/skills" "$r/skills"
  cp -R "$ROOT/reviewers/_shared" "$r/reviewers/_shared"
  echo "$r"
}

run_contracts() { ( cd "$1" && python3 scripts/check-skill-contracts.py >/dev/null 2>"$TMP/cerr"; printf '%s' "$?" ) }

# 54. implement stripped of the post-receipt version bump must fail.
#
# The mutation REMOVES the sentence if it is there and is a no-op if it is not, deliberately.
# A fixture builder that aborted on a missing target would have reported this case red for a
# setup error on the turn before the step was written, and a red that comes from the fixture
# proves nothing about the guard. Written this way, the pre-fix red is the real one: implement
# carries no bump step, and check-skill-contracts.py does not care.
fixture r contracts_repo contracts-control
out=$(run_contracts "$r")
[ "$out" = "0" ] && c0=ok || c0=no

fixture r contracts_repo contracts-stripped
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "implement", "SKILL.md")
needle = "The version bump lands here, after the receipt — never as a task"
src = p.read_text()
p.write_text(src.replace(needle, "Bump the version at some point"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"skills/implement/SKILL.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"never as a task"*) c3=ok ;; *) c3=no ;; esac

[ "$c0$c1$c2$c3" = "okokokok" ] && report "implement stripped of the post-receipt version bump fails" ok \
  || report "implement stripped of the post-receipt version bump fails" no \
     "control=$c0 stripped-exit=$c1 names-file=$c2 names-needle=$c3"


# 54b. implement stripped of Antigravity reviewer invocation hierarchy, PascalCase
#      define_subagent flags (`EnableWriteTools: true`), write-ban, or kill step must fail.
#
# #147, #329, #362. Antigravity loads `.agents/agents/<name>.md` at session start for direct
# `invoke_subagent` (read-only + `run_command` at the tool layer). Only when `<name>` is not
# loaded in the session does `implement` fall back to `define_subagent` (`EnableWriteTools: true`,
# `EnableSubagentTools: false`, `EnableMCPTools: false`) or `self`, with an explicit prompt
# write-ban because `EnableWriteTools: false` strips `run_command`.
fixture r contracts_repo contracts-54b-control
out=$(run_contracts "$r")
[ "$out" = "0" ] && c0=ok || c0=no

c54b_bad=""
for mut in \
  'primary|Invoke `<name>` directly via `invoke_subagent` when it is in this session'\''s available subagents|invoke the subagent if possible' \
  'false-write|EnableWriteTools: true|EnableWriteTools: false' \
  'snake-case|`EnableWriteTools: true`, `EnableSubagentTools: false`, `EnableMCPTools: false`|`enable_write_tools=true`, `enable_subagent_tools=false`' \
  'write-ban|its prompt must forbid writing any file, the receipt included|its prompt asks for a receipt' \
  'kill|then end the reviewer with `manage_subagents`|then wait for the reviewer'; do
  rest=${mut#*|}; label=${mut%%|*}; target=${rest%%|*}; repl=${rest#*|}
  fixture r contracts_repo "contracts-ag-$label"
  python3 - "$r" "$target" "$repl" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "implement", "SKILL.md")
p.write_text(p.read_text().replace(sys.argv[2], sys.argv[3]))
PYEOF
  out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
  case "$out:$err" in 1:*"skills/implement/SKILL.md"*) ;; *) c54b_bad="${c54b_bad}$label=$out " ;; esac
done

[ "$c0" = "ok" ] && [ -z "$c54b_bad" ] && report "implement stripped of Antigravity reviewer invocation fails" ok \
  || report "implement stripped of Antigravity reviewer invocation fails" no \
     "control=$c0 $c54b_bad"

# 406. #329 AC3 — the shared reviewer contract stripped of its turn-end rule must fail. It is the
#      first file CONTRACTS reads outside skills/, so this is also the case that shows the guard
#      reads it at all. The mutation is a no-op on a contract without the rule, so the pre-fix red
#      is the guard's, not the fixture's. c0 is 54b's control, which now holds the contract too.
fixture r contracts_repo contracts-reviewer-stripped
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "reviewers", "_shared", "reviewer-contract.md")
needle = "and do not poll for the receipt"
p.write_text(p.read_text().replace(needle, "and wait if you must"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"reviewers/_shared/reviewer-contract.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"do not poll for the receipt"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "the reviewer contract stripped of its turn-end rule fails" ok \
  || report "the reviewer contract stripped of its turn-end rule fails" no \
     "control=$c0 stripped-exit=$c1 names-file=$c2 names-needle=$c3"



# 55. A .specs/ or a spec directory that cannot be READ must fail, not scan nothing.
#
# Case 53 covers the unreadable spec FILE. One level up is a different state and it failed
# open: `is_dir()` succeeds on a directory the process cannot read, because stat needs only
# the parent's execute bit, and `Path.glob` swallows the OSError from scandir. Both yield
# zero entries, which is indistinguishable from a repository with nothing to check — so the
# guard printed an affirmative line about specs it never enumerated. That is #16 exactly, in
# the half of the state space the first cut of this scan did not cover.
fixture r specs_repo spec-dir-unreadable
write_spec "$r" "9-feature" "- [x] T5: **after the reviewer gate is CLEAN** — bump both manifests."
chmod 000 "$r/.specs/9-feature" 2>/dev/null
if ls "$r/.specs/9-feature" >/dev/null 2>&1; then
  chmod 755 "$r/.specs/9-feature" 2>/dev/null
  c1=ok; c2=ok
  note_skip "templates/unreadable-spec-dir" "permissions not enforced here (running as root?)"
else
  out=$(run_templates "$r"); err=$(cat "$TMP/terr")
  chmod 755 "$r/.specs/9-feature" 2>/dev/null
  [ "$out" = "1" ] && c1=ok || c1=no
  case "$err" in *"cannot be read"*) c2=ok ;; *) c2=no ;; esac
fi

fixture r specs_repo spec-root-unreadable
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
chmod 000 "$r/.specs" 2>/dev/null
if ls "$r/.specs" >/dev/null 2>&1; then
  chmod 755 "$r/.specs" 2>/dev/null
  c3=ok; c4=ok
  note_skip "templates/unreadable-specs-root" "permissions not enforced here (running as root?)"
else
  out=$(run_templates "$r"); err=$(cat "$TMP/terr")
  chmod 755 "$r/.specs" 2>/dev/null
  [ "$out" = "1" ] && c3=ok || c3=no
  case "$err" in *"cannot be read"*) c4=ok ;; *) c4=no ;; esac
fi

[ "$c1$c2$c3$c4" = "okokokok" ] && report "an unreadable spec directory or .specs fails rather than scanning nothing" ok \
  || report "an unreadable spec directory or .specs fails rather than scanning nothing" no \
     "slug-exit=$c1 slug-msg=$c2 root-exit=$c3 root-msg=$c4"


suite_file_ran skill-contracts
