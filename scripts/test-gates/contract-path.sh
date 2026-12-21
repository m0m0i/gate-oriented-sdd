# --- guards: scripts/check-contract-path.py -------------------------------------------
#
# One fact — where the reviewer contract lives — was written in many places and nothing
# compared them, so it drifted into four forms and survived months of review. It surfaced only
# when `init` was run against a real project (#76). A fix that corrects them and leaves the
# comparison to review re-opens on the next edit, which is how it drifted in the first place.
#
# A NEW guard rather than an extension of check-receipt-schema.py: that one already has a
# subject, and #117 records what happens when a guard acquires a second with a different
# lifetime.
#
# #217, a year of releases later: the guard said `11 source(s) agree` while `init` wrote the
# Antigravity contract to `.agents/agents/_shared/` and every shipped reviewer sent the reviewer
# to `.agents/_shared/`. The document side was an `endswith` rule, so #146 could move `init`'s
# path and leave the reviewers' tuple where it was — and its spec said so, as a mitigation. The
# fixture below names the directory `init` writes, and case 170 is the shape that passed.

# $1 = name. A repo holding every file the guard compares, all in agreement.
cpath_repo() {
  r="$TMP/$1"
  mkdir -p "$r/scripts" "$r/reviewers/_shared" "$r/reviewers/_template" "$r/skills/init/references" "$r/docs" "$r/.claude/agents"
  cp "$ROOT/scripts/check-contract-path.py" "$r/scripts/"
  chmod +x "$r/scripts/check-contract-path.py"
  rv='x\n\nRead `_shared/reviewer-contract.md`, beside this file: `.claude/agents/_shared/reviewer-contract.md` under Claude Code, `.agents/agents/_shared/reviewer-contract.md` under Antigravity.\n'
  for f in ts python dart-flutter; do printf "$rv" > "$r/reviewers/$f-reviewer.md"; done
  printf "$rv" > "$r/reviewers/_template/reviewer.md"
  printf 'x\n' > "$r/reviewers/_shared/reviewer-contract.md"
  printf 'Read `.claude/agents/_shared/reviewer-contract.md` first.\n' > "$r/.claude/agents/gate-sdd-reviewer.md"
  # The file that WRITES the placement names both destinations, as the shipped reviewers must:
  # since #217 the guard holds it to that, so the closed set below is anchored to something.
  printf 'copy `_shared/reviewer-contract.md` to `.claude/agents/_shared/reviewer-contract.md` or `.agents/agents/_shared/reviewer-contract.md`\n' > "$r/skills/init/SKILL.md"
  printf 'copy `_shared/reviewer-contract.md` to `.claude/agents/_shared/reviewer-contract.md` or `.agents/agents/_shared/reviewer-contract.md`\n' > "$r/skills/init/references/reviewer-and-templates.md"
  printf '  |-- _shared/reviewer-contract.md\n' > "$r/docs/layout.md"
  printf '"reviewers/_shared/reviewer-contract.md",\n' > "$r/scripts/check-receipt-schema.py"
  printf '`.claude/agents/_shared/reviewer-contract.md`\n' > "$r/docs/CONTRACT.md"
  printf '`_shared/reviewer-contract.md`\n' > "$r/AGENTS.md"
  printf 'sit under `.agents/agents/_shared/reviewer-contract.md`\n' > "$r/docs/fidelity.md"
  echo "$r"
}
# stdout is CAPTURED, not discarded: case 64 asserts the success line does NOT print, and
# grepping stderr for a string that only ever reaches stdout is an assertion that cannot fail.
# Case 49 captures stdout for exactly this reason; this helper did not, and the mutation table
# in observations.md credited it with a catch it never made.
run_cpath() { ( cd "$1" && python3 scripts/check-contract-path.py >"$TMP/cpout" 2>"$TMP/cperr"; printf '%s' "$?" ) }

# 62. Agreement passes; ANY single file disagreeing fails and is named; a reviewer naming only
# the relative form fails for its own reason.
fixture r cpath_repo cp-control
out=$(run_cpath "$r"); [ "$out" = "0" ] && c0=ok || c0=no

fixture r cpath_repo cp-reviewer
printf 'Read `reviewers/_shared/reviewer-contract.md` first.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *ts-reviewer.md*) c2=ok ;; *) c2=no ;; esac

fixture r cpath_repo cp-template
printf 'Read `../_shared/reviewer-contract.md` first.\n' > "$r/reviewers/_template/reviewer.md"
out=$(run_cpath "$r"); [ "$out" = "1" ] && c3=ok || c3=no

# The real defect's shape: a document drawing the flat sibling instead of the _shared/ form.
fixture r cpath_repo cp-layout
printf '  |-- reviewer-contract.md\n' > "$r/docs/layout.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *layout.md*) c5=ok ;; *) c5=no ;; esac

fixture r cpath_repo cp-sibling
printf '".claude/agents/reviewer-contract.md",\n' > "$r/scripts/check-receipt-schema.py"
out=$(run_cpath "$r"); [ "$out" = "1" ] && c6=ok || c6=no

# A reviewer naming ONLY the relative form. This is what this branch's first cut shipped, and
# it failed its own review: a reviewer's working directory is the PROJECT ROOT, so that path
# resolves to nothing.
fixture r cpath_repo cp-relative-only
printf 'Read `_shared/reviewer-contract.md` first.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"does not name"*) c8=ok ;; *) c8=no ;; esac

# The ALLOWED check on its own. Every mutant above that removes it is ALSO caught by the
# concrete-path check, so without this sub-case that rule could be deleted with the suite
# green — a guard half that cannot fail. Here the reviewer names a valid concrete form AND a
# junk one, so the concrete check is satisfied and only ALLOWED can object.
fixture r cpath_repo cp-extra-form
printf 'Read `.claude/agents/_shared/reviewer-contract.md`, or `vendor/reviewer-contract.md`.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *vendor*) c10=ok ;; *) c10=no ;; esac

# A SHIPPED reviewer naming only one destination. It satisfies ALLOWED and satisfies "at least
# one concrete form", so before the SHIPPED/INSTALLED split it passed — handing every
# Antigravity consumer a reviewer that cannot open its contract. That is #82's own shape
# narrowed to one harness, and two-harness correctness is why the issue's fix was overruled.
fixture r cpath_repo cp-one-harness
printf 'Read `_shared/reviewer-contract.md`, at `.claude/agents/_shared/reviewer-contract.md`.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c11=ok || c11=no
# The specific sentence, not the bare path: the failure epilogue enumerates CONCRETE on EVERY
# failure, so grepping for `.agents/_shared` alone was satisfied by the epilogue regardless of
# which problem fired — and saying WHICH destination is missing is the entire value of the
# SHIPPED rule. Second time on this branch that an assertion read the wrong text.
case "$err" in *"is shipped to both harnesses and does not name .agents/agents/_shared"*) c12=ok ;; *) c12=no ;; esac

# …while the INSTALLED reviewer naming exactly one is correct and must stay green.
fixture r cpath_repo cp-install-one
out=$(run_cpath "$r"); [ "$out" = "0" ] && c13=ok || c13=no

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13" = "okokokokokokokokokokokokokok" ] && report "one contract placement, any file disagreeing is named, and a shipped reviewer must name both harnesses" ok \
  || report "one contract placement, any file disagreeing is named, and a shipped reviewer must name both harnesses" no \
     "control=$c0 reviewer-exit=$c1 names=$c2 template=$c3 layout-exit=$c4 names=$c5 sibling=$c6 relative-only=$c7 names-reason=$c8 extra-form=$c9 names-junk=$c10 one-harness=$c11 names-missing=$c12 install-one-ok=$c13"

# 63. A statement the guard cannot find or read is a THIRD outcome, never agreement.
fixture r cpath_repo cp-missing; rm "$r/docs/layout.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *layout.md*) c2=ok ;; *) c2=no ;; esac

fixture r cpath_repo cp-silent; printf 'no mention here at all\n' > "$r/docs/layout.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *"names no"*) c4=ok ;; *) c4=no ;; esac

fixture r cpath_repo cp-unreadable
chmod 000 "$r/docs/layout.md" 2>/dev/null
if cat "$r/docs/layout.md" >/dev/null 2>&1; then
  chmod 644 "$r/docs/layout.md" 2>/dev/null
  c5=ok; c6=ok
  note_skip "contract-path/unreadable" "permissions not enforced here (running as root?)"
else
  out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
  chmod 644 "$r/docs/layout.md" 2>/dev/null
  [ "$out" = "1" ] && c5=ok || c5=no
  case "$err" in *"cannot be read"*) c6=ok ;; *) c6=no ;; esac
fi

[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] && report "a statement the contract guard cannot find or read fails, never agrees" ok \
  || report "a statement the contract guard cannot find or read fails, never agrees" no \
     "missing-exit=$c1 names=$c2 silent-exit=$c3 silent-msg=$c4 unreadable-exit=$c5 unreadable-msg=$c6"

# 64. An empty or shrunken work-set must fail, not print "0 source(s) agree".
#
# Case 49 pins this for check-receipt-schema.py's two tuples, and its comment says the new
# tuple there "arrived without the equivalent". This guard arrived the same way one release
# later, and review caught it: emptying SHIPPED leaves the three shipped reviewers uncompared
# while `3 source(s) agree` prints at exit 0 — the exact defect #82 exists for, passing.
#
# The mutation edits the COPY in the fixture, so it tests the shipped floor rather than a
# reimplementation of it.
shrink_cpath() {  # $1 = repo, $2 = the tuple to empty
  # Scans to the BALANCED closing paren rather than to a `)` at line start. The first cut used
  # `^NAME = \(.*?^\)`, which works for a multi-line tuple and silently runs past a ONE-LINE
  # one — it swallowed `EXACT = SHIPPED + INSTALLED` and the guard then died of NameError,
  # exiting 1 for the wrong reason and turning this case green while the floor it tests was
  # deleted. Third instance on this branch of a fixture failure wearing a guard failure's
  # clothes, so the result is now parsed before it is used.
  python3 - "$1" "$2" <<'PYEOF'
import ast, pathlib, re, sys
name = sys.argv[2]
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
m = re.search(rf"^{name} = \(", src, flags=re.M)
if not m:
    raise SystemExit(f"fixture no-op: {name} tuple not found")
i, depth = m.end() - 1, 0
while i < len(src):
    if src[i] == "(":
        depth += 1
    elif src[i] == ")":
        depth -= 1
        if depth == 0:
            break
    i += 1
else:
    raise SystemExit(f"fixture broken: {name} tuple never closes")
out = src[: m.start()] + f"{name} = ()" + src[i + 1 :]
try:
    ast.parse(out)
except SyntaxError as exc:
    raise SystemExit(f"fixture broken: shrinking {name} produced unparseable source ({exc})")
p.write_text(out)
PYEOF
}

fixture r cpath_repo cp-empty-shipped
if shrink_cpath "$r" SHIPPED; then cf=ok; else cf=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
{ [ "$out" = "1" ] && [ "$cf" = ok ]; } && c1=ok || c1=no
case "$err" in *floor*) c2=ok ;; *) c2=no ;; esac
sout=$(cat "$TMP/cpout")
case "$sout" in *"source(s) agree"*) c3=no ;; *) c3=ok ;; esac   # the success line must NOT print

fixture r cpath_repo cp-empty-documents
if shrink_cpath "$r" DOCUMENTS; then cf2=ok; else cf2=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
# The REASON, not just the exit code: a guard that dies during import also exits 1, and the
# floor these exist to test would be gone while the case read green. #124's own pattern, and
# two of its instances were in the commit that filed it.
{ [ "$out" = "1" ] && [ "$cf2" = ok ]; } && c4=ok || c4=no
case "$err" in *Traceback*) c4=no ;; esac
case "$err" in *floor*) : ;; *) c4=no ;; esac

# The INSTALLED clause was pinned by nothing: delete it and the suite stayed green, after which
# emptying INSTALLED drops this repository's own reviewer out of the comparison and prints
# "9 source(s) agree" at exit 0 — the dogfood file leaving the guard silently, which is the very
# reason it was added.
fixture r cpath_repo cp-empty-installed
if shrink_cpath "$r" INSTALLED; then cf3=ok; else cf3=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
{ [ "$out" = "1" ] && [ "$cf3" = ok ]; } && c5=ok || c5=no
case "$err" in *Traceback*) c5=no ;; esac
case "$err" in *floor*) : ;; *) c5=no ;; esac

# A duplicate satisfies a floor that counts entries while displacing the name it replaced.
fixture r cpath_repo cp-dupe
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
out = src.replace('"reviewers/python-reviewer.md",', '"reviewers/ts-reviewer.md",')
if out == src:
    raise SystemExit("fixture no-op: python-reviewer entry not found")
p.write_text(out)
PYEOF
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c6=ok || c6=no
case "$err" in *duplicate*) c7=ok ;; *) c7=no ;; esac

# An entry moved to the tuple with the weaker obligation — a one-line diff that reads as tidying
# and hands back round 2's HIGH.
fixture r cpath_repo cp-misgrouped
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
out = src.replace('INSTALLED = (".claude/agents/gate-sdd-reviewer.md",)',
                  'INSTALLED = (".claude/agents/gate-sdd-reviewer.md", "reviewers/ts-reviewer.md")')
if out == src:
    raise SystemExit("fixture no-op: INSTALLED tuple not found")
p.write_text(out)
PYEOF
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c8=ok || c8=no
case "$err" in *"only an install may name one destination"*) c9=ok ;; *) c9=no ;; esac

# A non-reviewer padding SHIPPED to hold the floor while a real reviewer leaves it. Floors and
# distinctness both pass; only the prefix clause can object. This is the mutation demonstrated
# in round 3 — pad the tuple, move the reviewer — and it was caught by nothing.
fixture r cpath_repo cp-misgrouped-shipped
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
out = src.replace('"reviewers/ts-reviewer.md",', '"docs/layout.md",')
if out == src:
    raise SystemExit("fixture no-op: ts-reviewer entry not found")
p.write_text(out)
PYEOF
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c10=ok || c10=no
case "$err" in *"does not live under"*) c11=ok ;; *) c11=no ;; esac

# And a reviewer demoted into DOCUMENTS, where the plugin's own copy is an accepted form — the
# rule under which `reviewers/_shared/reviewer-contract.md`, the original defect, passes.
fixture r cpath_repo cp-reviewer-in-documents
if python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
needle = '    "docs/CONTRACT.md",'
out = src.replace(needle, needle + '\n    "reviewers/ts-reviewer.md",')
if out == src:
    raise SystemExit("fixture no-op: docs/CONTRACT.md entry not found")
p.write_text(out)
PYEOF
then cf4=ok; else cf4=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
{ [ "$out" = "1" ] && [ "$cf4" = ok ]; } && c12b=ok || c12b=no
case "$err" in *"sits in DOCUMENTS"*) c13b=ok ;; *) c13b=no ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12b$c13b" = "okokokokokokokokokokokokok" ] && report "an empty, duplicated or misgrouped contract-path work-set fails rather than agreeing" ok \
  || report "an empty, duplicated or misgrouped contract-path work-set fails rather than agreeing" no \
     "shipped-exit=$c1 says-floor=$c2 no-success-line=$c3 documents-exit=$c4 installed-exit=$c5 dupe-exit=$c6 says-dupe=$c7 misgrouped-exit=$c8 says-group=$c9 pad-shipped=$c10 says-prefix=$c11 reviewer-in-documents=$c12b says-documents=$c13b"

# 170. #217 — a document and a reviewer naming different directories for the same harness is
# a disagreement, and the guard must say so.
#
# What shipped: `init` (0.13.0, #146) writes the Antigravity contract to `.agents/agents/_shared/`,
# every shipped reviewer says `.agents/_shared/`, and the guard printed `11 source(s) agree`.
# Two rules let it: the reviewers were held to a CONCRETE tuple #146 never moved, and the
# documents were held to `endswith("_shared/reviewer-contract.md")`, which any directory
# satisfies. Every sub-case below is RED against the guard as it stood on `main` at 4e58da2,
# which is the point: each is a state that guard certified. The fixtures above already agree on
# `.agents/agents/`, so each mutation here is one file disagreeing, in the direction #146 took.
#
# The shipped reviewer line, verbatim from `main`: a reviewer naming the directory no install has.
fixture r cpath_repo cp-217-shipped-line
printf 'Read `_shared/reviewer-contract.md`, beside this file: `.claude/agents/_shared/reviewer-contract.md` under Claude Code, `.agents/_shared/reviewer-contract.md` under Antigravity.\n' > "$r/reviewers/ts-reviewer.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *'ts-reviewer.md: says `.agents/_shared/reviewer-contract.md`'*) c2=ok ;; *) c2=no ;; esac

# A document naming the old directory, where only the closed set can object: `docs/CONTRACT.md`
# is not held to naming both destinations, so "does not name" cannot fire, and the path ends in
# the canonical suffix, so the old rule passed it. This is the sub-case that isolates the rule.
fixture r cpath_repo cp-217-document-drifts
printf '`.agents/_shared/reviewer-contract.md`\n' > "$r/docs/CONTRACT.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *'docs/CONTRACT.md: says `.agents/_shared/reviewer-contract.md`, which is not a form the placement takes'*) c4=ok ;; *) c4=no ;; esac

# The issue's own mutation: `init` and the reviewers disagree on the Antigravity directory. The
# triage measured this against the proposed closed set and it went red naming `init`; the
# guard on `main` passed it.
fixture r cpath_repo cp-217-init-drifts
printf 'copy `_shared/reviewer-contract.md` to `.claude/agents/_shared/reviewer-contract.md` or `.agents/_shared/reviewer-contract.md`\n' > "$r/skills/init/SKILL.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *'skills/init/SKILL.md: says `.agents/_shared/reviewer-contract.md`'*) c6=ok ;; *) c6=no ;; esac

# `init` naming only the bare form. Every mention is in the closed set, so only the PLACING
# rule can object — without it the file that writes the placement is pinned to nothing, and the
# set the documents are held to is anchored to nothing.
fixture r cpath_repo cp-217-init-bare
printf 'copy `_shared/reviewer-contract.md` to it\n' > "$r/skills/init/SKILL.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"skills/init/SKILL.md: writes the placement and does not name .claude/agents/_shared/reviewer-contract.md, .agents/agents/_shared/reviewer-contract.md"*) c8=ok ;; *) c8=no ;; esac

# `docs/fidelity.md` states the placement and was outside the comparison from the day #146 added
# it — the "unstated omission" the guard's own comment warns about. Pinned as a source: remove
# it and the guard must report a source it cannot compare, not one fewer agreeing.
fixture r cpath_repo cp-217-fidelity-gone; rm "$r/docs/fidelity.md"
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"docs/fidelity.md: does not exist"*) c10=ok ;; *) c10=no ;; esac

# The PLACING role, under the same two shape rules the other tuples carry. Emptied, it must hit
# a floor rather than silently release `init` from its obligation …
fixture r cpath_repo cp-217-empty-placing
if shrink_cpath "$r" PLACING; then cf5=ok; else cf5=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
{ [ "$out" = "1" ] && [ "$cf5" = ok ]; } && c11=ok || c11=no
case "$err" in *Traceback*) c11=no ;; esac
case "$err" in *floor*) : ;; *) c11=no ;; esac

# … and an entry that is not also a DOCUMENTS source is never iterated, so its obligation would
# evaporate with the success line printing. A shape problem, reported before any file is read.
fixture r cpath_repo cp-217-placing-outside
if python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-contract-path.py")
src = p.read_text()
out = src.replace(
    'PLACING = (\n    "skills/init/SKILL.md",\n    "skills/init/references/reviewer-and-templates.md",\n)',
    'PLACING = ("docs/nowhere.md", "skills/init/SKILL.md")',
)
if out == src:
    raise SystemExit("fixture no-op: PLACING tuple not found")
p.write_text(out)
PYEOF
then cf6=ok; else cf6=no; fi
out=$(run_cpath "$r"); err=$(cat "$TMP/cperr")
{ [ "$out" = "1" ] && [ "$cf6" = ok ]; } && c12=ok || c12=no
case "$err" in *Traceback*) c12=no ;; esac
case "$err" in *"is in PLACING but not in DOCUMENTS"*) c13=ok ;; *) c13=no ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13" = "okokokokokokokokokokokokok" ] && report "a document and a reviewer naming different directories for one harness is a disagreement the contract guard reports" ok \
  || report "a document and a reviewer naming different directories for one harness is a disagreement the contract guard reports" no \
     "shipped-line=$c1 names=$c2 document-drifts=$c3 says-set=$c4 init-drifts=$c5 names-init=$c6 init-bare=$c7 says-placing=$c8 fidelity-gone=$c9 names-fidelity=$c10 empty-placing=$c11 placing-outside=$c12 says-shape=$c13"


suite_file_ran contract-path
