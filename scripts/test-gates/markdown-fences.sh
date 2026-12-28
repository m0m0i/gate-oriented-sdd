# --- guards: scripts/check-markdown-fences.py ---------------------------------------
#
# #64. The no-hand-wrap convention carved out "fenced code", which states the exemption by
# DELIMITER when the property that decides it is CONTENT — so the skills that generate this
# repo's own documents kept emitting the wrapping the convention had just removed, and the
# rule read correctly put it back. The guard keys on the language tag instead. These cases
# pin it, because .steering/structure.md makes this file the project's whole notion of test
# coverage and a guard with no case here is a guard nothing checks.
#
# Unlike check-templates.py this guard finds its work-set with `git ls-files`, so a fixture
# has to be a real repository with the file committed — a loose file on disk is invisible to
# it, and a fixture the guard cannot see would pass every case by finding nothing.

# $1 = name. Returns a git repo with the guard installed and one Markdown file, whose content
# the caller writes next.
fences_repo() {
  r="$TMP/$1"; mkdir -p "$r/scripts"
  cp "$ROOT/scripts/check-markdown-fences.py" "$r/scripts/"
  chmod +x "$r/scripts/check-markdown-fences.py"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t ) >/dev/null 2>&1
  echo "$r"
}

# python3, not a shell heredoc: every fixture here is made of backticks, and escaping those
# through sh is how a fixture quietly stops being the shape it claims to be.
write_fenced() {
  python3 - "$1" "$2" <<'PYEOF'
import pathlib, sys
pathlib.Path(sys.argv[1], "doc.md").write_text(sys.argv[2])
PYEOF
  ( cd "$1" && git add -A ) >/dev/null 2>&1
}

run_fences() { ( cd "$1" && python3 scripts/check-markdown-fences.py >/dev/null 2>"$TMP/ferr"; printf '%s' "$?" ) }

# 41. A wrapped ```markdown fence fails, a clean one passes, and the language tag is what
# decides — an untagged fence holding the very same wrapped prose stays exempt.
#
# The reported name says "markdown-tagged" rather than showing the fence: `report` takes a
# double-quoted string, so a backtick in one is command substitution, and the first version of
# this case ran `markdown` as a command and failed on a label while every assertion passed.
#
# The control runs FIRST. A guard that failed on every input satisfies the accusing half of
# this case by itself, and "flags the thing we broke" is not evidence until "passes the thing
# we did not" stands beside it.
#
# The sibling-placeholder assertion is the other half of the same argument, and it is the one
# that separates this guard from the transform it replaces: skills/contract/SKILL.md:47-48 is
# two separate instructions, one per line, and .specs/61-.../unwrap.py folds them into one.
# A guard that asked "would the transform join this?" would false-accuse a shipped file. If
# that assertion ever goes green-by-deletion, the guard has learned "looks like prose".
fixture r fences_repo mdf-basic
write_fenced "$r" '```markdown
- Ordered, not prioritized. Position reflects value, risk, cost, and dependency together.
```
'
out=$(run_fences "$r"); [ "$out" = "0" ] && c0=ok || c0=no

write_fenced "$r" '```markdown
- Ordered, not prioritized. Position reflects value, risk, cost, and dependency
  together. There is no separate priority field.
```
'
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"doc.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *":3"*) c3=ok ;; *) c3=no ;; esac   # the continuation line, not the fence

# The same wrapped prose, untagged. This is implement's receipt block and the reviewer
# contract's [SEVERITY] format: a line break there is meaningful, and unwrapping one would
# destroy a format. A tagged fence must be needed for the guard to look at all.
write_fenced "$r" '```
- Ordered, not prioritized. Position reflects value, risk, cost, and dependency
  together. There is no separate priority field.
```

```markdown
- a clean item
```
'
out=$(run_fences "$r"); [ "$out" = "0" ] && c4=ok || c4=no

# Two sibling placeholder lines: NOT a hand wrap, and the counter-example #64 was filed
# without. Both open a template slot, so neither is a continuation.
write_fenced "$r" '```markdown
## Style
<what the formatter owns — say "the formatter decides" rather than restating it>
<what it does not own: naming, file organisation, module boundaries>
```
'
out=$(run_fences "$r"); [ "$out" = "0" ] && c5=ok || c5=no

[ "$c0$c1$c2$c3$c4$c5" = "okokokokokok" ] && report "a wrapped markdown-tagged fence fails, a clean one passes, an untagged one is exempt" ok \
  || report "a wrapped markdown-tagged fence fails, a clean one passes, an untagged one is exempt" no \
     "clean-passes=$c0 wrapped-fails=$c1 names-file=$c2 names-line=$c3 untagged-exempt=$c4 siblings-not-accused=$c5"

# 42. An empty work-set must fail, and a fence the guard cannot classify must fail rather
# than be guessed at.
#
# Both are #16 in this guard. Zero fences read is not zero defects found — that is the exact
# sentence #61's own verifier shipped, exiting 0 on a ref that did not resolve after having
# compared nothing. And a nested or unclosed fence makes a body's structure a guess; a guard
# that guesses is a guard that fails open on the input it guessed wrong about.
fixture r fences_repo mdf-closed
write_fenced "$r" '# A document with no markdown-tagged fence at all

```python
x = 1
```
'
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"read nothing"*) c2=ok ;; *) c2=no ;; esac

write_fenced "$r" '```markdown
- an item
```python
x = 1
```
```
'
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *"cannot be determined"*) c4=ok ;; *) c4=no ;; esac

write_fenced "$r" '```markdown
- an item that never closes its fence
'
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *"never closed"*) c6=ok ;; *) c6=no ;; esac

# The self-test must be able to FAIL, or it is decoration. Break the rule that makes a
# placeholder line open a slot, and the sibling-placeholder fixture must start false-accusing.
fixture r fences_repo mdf-selftest
write_fenced "$r" '```markdown
- a clean item
```
'
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-markdown-fences.py")
t = p.read_text()
new = t.replace('r"|<"                      # a template placeholder', 'r"|<<<NEVER>>>"          # a template placeholder')
if new == t:
    raise SystemExit("sabotage matched nothing; this case would run an unmodified guard")
p.write_text(new)
PYEOF
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"SELFTEST FAILED"*) c8=ok ;; *) c8=no ;; esac

# A markdown fence quoted inside a LONGER untagged fence. Four backticks is the canonical
# CommonMark way to quote a fence, so this is the shape documentation naturally takes. The
# first version skipped it in silence: the inner line failed the close test (3 >= 4 is false)
# and failed the raise test (the OUTER tag was not markdown), so it was appended to the body
# as inert text and the fence was never scanned. A clean fence sits alongside it deliberately
# — the empty-work-set guard cannot catch this, because the other fence keeps the count above
# zero. The doctrine was being applied asymmetrically: refuse to guess when it can see in,
# guess "skip" when it cannot.
#
# Its OWN repo, and a diagnosis-specific assertion. The first version of this reused $r from
# the sabotaged-self-test fixture above, so the guard exited 1 for the wrong reason and a
# `*markdown*` stderr match was satisfied by the string "check-markdown-fences SELFTEST
# FAILED". It reported ok against a guard that still had the hole.
fixture r fences_repo mdf-quoted
write_fenced "$r" '````
```markdown
- Ordered, not prioritized. Position reflects value
  together. There is no separate priority field.
```
````

```markdown
- a clean item
```
'
out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"one of the two is Markdown-tagged"*) c10=ok ;; *) c10=no ;; esac

# ...and the SAME fixture, against a guard whose nested-fence rule has been reverted to the
# holed version that only looked at the outer fence's tag. The scan-coverage invariant is a
# backstop for exactly this: a nesting shape the parse rules do not recognise. Every shape
# reachable today trips a parse rule first, so the invariant has no natural fixture — sabotage
# is the only way to reach it, and an unreachable backstop is one nobody knows is broken.
# The self-test still passes under this sabotage (its nested fixture has a Markdown-tagged
# OUTER fence), so a failure here is the invariant firing and not the self-test.
fixture r2 fences_repo mdf-invariant
write_fenced "$r2" '````
```markdown
- Ordered, not prioritized. Position reflects value
  together. There is no separate priority field.
```
````

```markdown
- a clean item
```
'
python3 - "$r2" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-markdown-fences.py")
t = p.read_text()
new = t.replace(
    "if c and (tag in MARKDOWN_TAGS or c.group(3).lower() in MARKDOWN_TAGS):",
    "if c and tag in MARKDOWN_TAGS:")
if new == t:
    raise SystemExit("sabotage matched nothing; this case would run an unmodified guard")
p.write_text(new)
PYEOF
out=$(run_fences "$r2"); err=$(cat "$TMP/ferr")
[ "$out" = "1" ] && c13=ok || c13=no
case "$err" in *"quoted inside another fence"*) c14=ok ;; *) c14=no ;; esac
case "$err" in *"SELFTEST FAILED"*) c15=no ;; *) c15=ok ;; esac   # must be the invariant, not the self-test

# A file that exists but cannot be read. Existence is not readability, and the spec's Design
# promises this as one of three fail-closed ways. The suite already pins the same path for
# check-templates.py, the reviewer directory, and a steering file.
fixture r fences_repo mdf-unreadable
write_fenced "$r" '```markdown
- a clean item
```
'
chmod 000 "$r/doc.md" 2>/dev/null
# Skipped where chmod does not actually deny access (root, or a filesystem without POSIX
# permissions). A case that cannot fail is worse than no case.
if cat "$r/doc.md" >/dev/null 2>&1; then
  chmod 644 "$r/doc.md" 2>/dev/null
  c11=ok; c12=ok
  note_skip "fences/unreadable-doc" "permissions not enforced here (running as root?)"
else
  out=$(run_fences "$r"); err=$(cat "$TMP/ferr")
  chmod 644 "$r/doc.md" 2>/dev/null
  [ "$out" = "1" ] && c11=ok || c11=no
  case "$err" in *"cannot be read"*) c12=ok ;; *) c12=no ;; esac
fi

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14$c15" = "okokokokokokokokokokokokokokok" ] && report "an empty work-set, an unclassifiable fence and a broken self-test all fail" ok \
  || report "an empty work-set, an unclassifiable fence and a broken self-test all fail" no \
     "empty-exit=$c1 empty-msg=$c2 nested-exit=$c3 nested-msg=$c4 unclosed-exit=$c5 unclosed-msg=$c6 selftest-exit=$c7 selftest-msg=$c8 quoted-exit=$c9 quoted-msg=$c10 unreadable-exit=$c11 unreadable-msg=$c12 invariant-exit=$c13 invariant-msg=$c14 invariant-not-selftest=$c15"


# 43. A reviewer that cannot produce a field the contract requires must fail.
#
# #105. `reviewed_at` is the only receipt field whose value comes from outside both the diff
# and the reviewer's own run, and no allow-list named a clock — so the contract required a
# field every reviewer was simultaneously forbidden to produce. Each one resolved that on its
# own: `date` run off-list and disclosed, a time taken from context, a placeholder.
#
# The check is a PAIRING, so both halves are pinned here. A guard that only looked for the
# clock would go green the day `reviewed_at` left the contract, still demanding a command
# nothing needed; one that only read the contract would never have caught this.
fixture r receipt_repo receipt-clock

# Control first, as case 34 does and for the same reason: without it a case that fails because
# the fixture is broken reads as a caught bug. The unmutated tree is the FIXED tree, so this
# also pins that all five reviewers really do carry the clock.
ctl=$( cd "$r" && python3 scripts/check-receipt-schema.py 2>/dev/null; echo "exit=$?" )
case "$ctl" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac

# Strip the clock from ONE reviewer, the way the tree looked before this fix. python3 rather
# than sed -i, which is not portable, and it exits non-zero when its needle is gone so that a
# reworded allow-list cannot no-op the mutation and leave this case green against a guard that
# was never tested.
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "reviewers", "python-reviewer.md")
src = p.read_text()
kept = [ln for ln in src.splitlines(keepends=True) if "date -u" not in ln]
if len(kept) == len(src.splitlines(keepends=True)):
    sys.exit(3)
p.write_text("".join(kept))
PYEOF
built=$?

if [ "$built" -ne 0 ]; then
  report "a reviewer that cannot produce a required receipt field fails" no \
    "fixture could not be built: the clock line this case removes was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/cerr"; printf '%s' "$?" )
  cerr=$(cat "$TMP/cerr" 2>/dev/null)
  [ "$out" = "1" ] && c2=ok || c2=no
  # Exit 1 is also what a traceback returns, so the code alone is not the check — this file's
  # rule at :506-509. The path is required because a finding that does not say WHICH reviewer
  # is unactionable across five of them, and the phrase unique to this branch is required
  # because two sibling branches of the same guard also exit 1 naming a path.
  case "$cerr" in *Traceback*) c3=no ;; *) c3=ok ;; esac
  case "$cerr" in *"reviewers/python-reviewer.md"*) c4=ok ;; *) c4=no ;; esac
  case "$cerr" in *"names no clock"*) c5=ok ;; *) c5=no ;; esac
  [ "$c1$c2$c3$c4$c5" = "okokokokok" ] \
    && report "a reviewer that cannot produce a required receipt field fails" ok \
    || report "a reviewer that cannot produce a required receipt field fails" no \
       "control=$c1 exit=$c2 no-traceback=$c3 names-file=$c4 names-reason=$c5"
fi

# 44. The other half of the pairing: no requirement, no demand.
#
# A required field and its producer are one fact. Dropping `reviewed_at` from the contract
# must stop the guard asking for a clock, or the check becomes a rule of its own that outlives
# the reason it exists — which is how a guard earns the reputation that gets it switched off.
fixture r receipt_repo receipt-clock-unrequired
python3 - "$r" <<'PYEOF'
import pathlib, sys
paths = [
    ("reviewers", "_shared", "reviewer-contract.md"),
    (".claude", "agents", "_shared", "reviewer-contract.md"),
    ("skills", "implement", "SKILL.md"),
]
for parts in paths:
    p = pathlib.Path(sys.argv[1], *parts)
    src = p.read_text()
    kept = [ln for ln in src.splitlines(keepends=True) if not ln.lstrip().startswith("reviewed_at=")]
    if len(kept) == len(src.splitlines(keepends=True)):
        sys.exit(3)
    p.write_text("".join(kept))
# and the clock goes too, so the tree is consistent: nothing requires it, nothing offers it.
for rv in ("reviewers/ts-reviewer.md", "reviewers/python-reviewer.md", "reviewers/dart-flutter-reviewer.md",
           "reviewers/_template/reviewer.md", ".claude/agents/gate-sdd-reviewer.md"):
    p = pathlib.Path(sys.argv[1], rv)
    p.write_text("".join(ln for ln in p.read_text().splitlines(keepends=True) if "date -u" not in ln))
PYEOF
built=$?
if [ "$built" -ne 0 ]; then
  report "a contract that stops requiring the field stops demanding the clock" no \
    "fixture could not be built: the reviewed_at line this case removes was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/uerr"; printf '%s' "$?" )
  [ "$out" = "0" ] && c1=ok || c1=no
  [ "$c1" = "ok" ] \
    && report "a contract that stops requiring the field stops demanding the clock" ok \
    || report "a contract that stops requiring the field stops demanding the clock" no \
       "exit=$out stderr=$(cat "$TMP/uerr" 2>/dev/null | head -2 | tr '\n' ' ')"
fi


# 45. The clock check survives having assertions stripped.
#
# #28 is why this is behavioural rather than left to case 35. That case greps for `assert` at
# statement position, which is a check on the SHAPE of the source and can be walked around —
# `if __debug__:` is not an assert and is deleted by exactly the same flag. #105's check is
# the newest safety check in this guard and therefore the one most likely to be written that
# way by someone who did not read #28, so it is pinned by running it stripped.
fixture r receipt_repo receipt-clock-stripped
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "reviewers", "dart-flutter-reviewer.md")
src = p.read_text()
kept = [ln for ln in src.splitlines(keepends=True) if "date -u" not in ln]
if len(kept) == len(src.splitlines(keepends=True)):
    sys.exit(3)
p.write_text("".join(kept))
PYEOF
built=$?

if [ "$built" -ne 0 ]; then
  report "the clock check still fires with assertions stripped" no \
    "fixture could not be built: the clock line this case removes was not found"
else
  # Same pairing of requirements as case 34, and for the same reason: exit 1 is also what a
  # traceback returns, so the code alone cannot tell a working check from a crashing one.
  clock_fails() { # clock_fails <exit-code> <stderr-file> -> ok|no
    [ "$1" = "1" ] || { echo no; return; }
    serr=$(cat "$2" 2>/dev/null)
    case "$serr" in *Traceback*) echo no; return ;; esac
    case "$serr" in *"reviewers/dart-flutter-reviewer.md"*) : ;; *) echo no; return ;; esac
    case "$serr" in *"names no clock"*) echo ok ;; *) echo no ;; esac
  }
  out=$( cd "$r" && python3 -O scripts/check-receipt-schema.py >/dev/null 2>"$TMP/serr"; printf '%s' "$?" )
  c1=$(clock_fails "$out" "$TMP/serr")
  # No flag, through the shebang — how PYTHONOPTIMIZE arrives without any caller choosing it.
  out2=$( cd "$r" && PYTHONOPTIMIZE=1 ./scripts/check-receipt-schema.py >/dev/null 2>"$TMP/serr2"; printf '%s' "$?" )
  c2=$(clock_fails "$out2" "$TMP/serr2")
  [ "$c1$c2" = "okok" ] \
    && report "the clock check still fires with assertions stripped" ok \
    || report "the clock check still fires with assertions stripped" no "minus-O=$c1 PYTHONOPTIMIZE=$c2"
fi


# 46, 47, 48. The three hard-exit branches of the #105 pairing check.
#
# Cases 43-45 pin the branch that COLLECTS failures. These pin the three that exit on the
# spot, and they are here because a guard's fail-closed paths are exactly the ones nobody
# exercises by accident — case 7 passed for three releases while the gate did nothing.
#
# 48 carries the most weight of the three. The spec's claim that this is a class fix rather
# than an instance fix rests entirely on it: a field added to the contract with no producer
# entry must fail HERE, rather than reaching a reviewer that cannot produce it, which is the
# omission #105 itself was.
clock_branch_fails() { # clock_branch_fails <exit> <stderr-file> <needle> -> ok|no
  [ "$1" = "1" ] || { echo no; return; }
  serr=$(cat "$2" 2>/dev/null)
  case "$serr" in *Traceback*) echo no; return ;; esac
  case "$serr" in *"$3"*) echo ok ;; *) echo no ;; esac
}

# 46. A reviewer named in REVIEWERS but absent from disk.
# Not a skip: scripts/ never ships, so this only ever runs where all five exist. A named
# reviewer that is not there is a rename nobody finished.
fixture r receipt_repo receipt-reviewer-gone
rm -f "$r/reviewers/ts-reviewer.md"
out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/gerr"; printf '%s' "$?" )
c1=$(clock_branch_fails "$out" "$TMP/gerr" "is listed in REVIEWERS but is missing")
c2=$(clock_branch_fails "$out" "$TMP/gerr" "reviewers/ts-reviewer.md")
[ "$c1$c2" = "okok" ] && report "a reviewer listed but missing from disk fails" ok \
  || report "a reviewer listed but missing from disk fails" no "reason=$c1 names-file=$c2"

# 47. A reviewer whose Bash policy section has been renamed out from under the guard.
# The section match is exact after strip().lower(), so a renamed heading is indistinguishable
# from an absent one — and both must fail closed. A reviewer with no allow-list is not a
# narrower reviewer, it is an unscoped one.
fixture r receipt_repo receipt-policy-renamed
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "reviewers", "python-reviewer.md")
src = p.read_text()
if "## Bash policy\n" not in src:
    sys.exit(3)
p.write_text(src.replace("## Bash policy\n", "## Bash policy notes\n", 1))
PYEOF
if [ $? -ne 0 ]; then
  report "a reviewer whose Bash policy heading was renamed fails" no \
    "fixture could not be built: the heading this case renames was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/herr"; printf '%s' "$?" )
  c1=$(clock_branch_fails "$out" "$TMP/herr" "has no '## Bash policy' section")
  c2=$(clock_branch_fails "$out" "$TMP/herr" "reviewers/python-reviewer.md")
  [ "$c1$c2" = "okok" ] && report "a reviewer whose Bash policy heading was renamed fails" ok \
    || report "a reviewer whose Bash policy heading was renamed fails" no "reason=$c1 names-file=$c2"
fi

# 48. A receipt field with no entry in PRODUCERS.
# The completeness half of the pairing, and the one the "cannot recur" claim rests on. The
# field is added to all three schema copies at once, because a field added to one copy alone
# is caught by the older drift check and would never reach this branch.
fixture r receipt_repo receipt-field-unmapped
python3 - "$r" <<'PYEOF'
import pathlib, sys
for parts in (("reviewers", "_shared", "reviewer-contract.md"),
              (".claude", "agents", "_shared", "reviewer-contract.md"),
              ("skills", "implement", "SKILL.md")):
    p = pathlib.Path(sys.argv[1], *parts)
    src = p.read_text()
    needle = "reviewed_by=subagent|inline\n"
    if needle not in src:
        sys.exit(3)
    p.write_text(src.replace(needle, needle + "reviewed_model=<the model that reviewed>\n", 1))
PYEOF
if [ $? -ne 0 ]; then
  report "a receipt field with no producer entry fails" no \
    "fixture could not be built: the reviewed_by line this case appends after was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/uerr3"; printf '%s' "$?" )
  c1=$(clock_branch_fails "$out" "$TMP/uerr3" "has no entry in PRODUCERS")
  c2=$(clock_branch_fails "$out" "$TMP/uerr3" "reviewed_model")
  [ "$c1$c2" = "okok" ] && report "a receipt field with no producer entry fails" ok \
    || report "a receipt field with no producer entry fails" no "reason=$c1 names-field=$c2"
fi


# 49. An emptied REVIEWERS must fail rather than report success.
#
# #16's shape, in the work-set #105 added. This file already guards its other hard-coded
# work-set — `if len(SOURCES) < 2` at check-receipt-schema.py, with a comment citing #16 —
# and the new tuple arrived without the equivalent. Emptying it makes the loop run zero times,
# leaves the failure list empty, and prints a success line naming zero reviewers.
#
# The success line is checked as well as the exit code, because "0 reviewer(s) can produce"
# is the sentence a reader would have skimmed past. A guard is allowed to check nothing only
# when it says so loudly enough that nobody mistakes it for a pass.
fixture r receipt_repo receipt-no-reviewers
python3 - "$r" <<'PYEOF'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1], "scripts", "check-receipt-schema.py")
src = p.read_text()
new, n = re.subn(r"REVIEWERS = \(\n(?:    \"[^\"]+\",\n)+\)", "REVIEWERS = ()", src, count=1)
if n != 1:
    sys.exit(3)
p.write_text(new)
PYEOF
if [ $? -ne 0 ]; then
  report "an emptied REVIEWERS must not report success" no \
    "fixture could not be built: the REVIEWERS tuple this case empties was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >"$TMP/nout" 2>"$TMP/nerr"; printf '%s' "$?" )
  [ "$out" = "1" ] && c1=ok || c1=no
  case "$(cat "$TMP/nerr" 2>/dev/null)" in *Traceback*) c2=no ;; *) c2=ok ;; esac
  case "$(cat "$TMP/nerr" 2>/dev/null)" in *"below its floor"*) c3=ok ;; *) c3=no ;; esac
  # The success line must not have been printed at all.
  case "$(cat "$TMP/nout" 2>/dev/null)" in *"reviewer(s) can produce"*) c4=no ;; *) c4=ok ;; esac
  [ "$c1$c2$c3$c4" = "okokokok" ] && report "an emptied REVIEWERS must not report success" ok \
    || report "an emptied REVIEWERS must not report success" no \
       "exit=$c1 no-traceback=$c2 says-empty=$c3 no-success-line=$c4"
fi


# 50. A producer LEAVING an allow-list must fail, not only a field arriving without one.
#
# The other half of #105's recurrence claim. Case 48 catches a new field with no producer;
# nothing caught an existing field's producer being deleted from a reviewer, which is #105's
# own mechanism running the other way. `reviewed_sha` is the second field with a command
# behind it, so it is the one that shows the gap.
fixture r receipt_repo receipt-sha-producer-gone
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "reviewers", "ts-reviewer.md")
src = p.read_text()
# The precondition is the replacement TARGET, not a substring of it. Checking only
# "git rev-parse HEAD" would still pass if the bullet were reordered, leaving the replace a
# no-op and this case failing through the wrong diagnosis — cases 47-49 all check the exact
# string they mutate, and 50 was the odd one out.
target = "`git log --oneline <base>...HEAD`, `git rev-parse HEAD`"
if target not in src:
    sys.exit(3)
p.write_text(src.replace(target, "`git log --oneline <base>...HEAD`", 1))
PYEOF
if [ $? -ne 0 ]; then
  report "a producer deleted from an allow-list fails" no \
    "fixture could not be built: the git rev-parse bullet this case removes was not found"
else
  out=$( cd "$r" && python3 scripts/check-receipt-schema.py >/dev/null 2>"$TMP/perr"; printf '%s' "$?" )
  c1=$(clock_branch_fails "$out" "$TMP/perr" "reviewers/ts-reviewer.md")
  c2=$(clock_branch_fails "$out" "$TMP/perr" "reviewed_sha")
  [ "$c1$c2" = "okok" ] && report "a producer deleted from an allow-list fails" ok \
    || report "a producer deleted from an allow-list fails" no "names-file=$c1 names-field=$c2"
fi


suite_file_ran markdown-fences
