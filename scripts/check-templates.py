#!/usr/bin/env python3
"""Fail when a shipped task template splits a red step from the green step that answers it.

`skills/implement/SKILL.md` defines its loop per task as Red -> Green -> Refactor -> tick ->
one commit, which makes a task a COMPLETE cycle. The feature and bug templates used to split
Red and Green across two tasks, which makes a task HALF a cycle. Follow both literally and
the turn ends with failing validators, because `quality-gate.sh` runs the `Validators:` line
on turn end and a red T1 is a red turn. That is #10.

The disagreement is about what a *task* is, so this guard is written against the split rather
than against the current wording. A future edit that separates red from green again fails on
the day it is made rather than on the day someone tries to follow it.

It has a SECOND subject, added for #113: this repository's live specs under `.specs/`. The
review gate arms on zero open tasks, which stands in for "implementation is finished" — and
that proxy holds only while every task is implementation work. A task sequenced after the
review holds a box unticked for the whole review window, so the gate stays silent during
exactly the stretch it exists to cover. The fix was definitional, so this checks the
definition is kept.

The two subjects have different lifetimes and only the first ships: `skills/` is installed
into consumer projects, `scripts/` is not. A consumer reading a copied version of this file
is not subject to the `.specs/` half, and the failure messages name which subject failed so
that this is legible from the output rather than from the source.

What it does NOT check: that a task is a good task, or that the words chosen are the best
ones. A guard on prose has to stay narrow or the prose stops being editable, and prose that
cannot be edited rots — a worse failure than the one this prevents.
"""

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

TEMPLATES = "skills/spec/templates.md"

#: The template sections that carry a Tasks block. Named rather than discovered so that a
#: section disappearing is a failure below, not a silently smaller scan.
#:
#: This is a FLOOR, not a filter. The split check iterates every section actually found, so a
#: fourth template section added tomorrow is scanned whether or not it is listed here — a
#: wrong entry makes this guard fail, never pass.
EXPECTED_SECTIONS = ("Feature", "Bug", "Chore")

#: A task line names a RED step. Deliberately a short list of the phrases the templates
#: actually use for "write the test that fails first".
RED = re.compile(r"failing test|regression test|test that reproduces|test .{0,20}\bfails\b", re.I)

#: ...and one that also names the GREEN step answering it.
GREEN = re.compile(
    r"\bimplementation\b|\bimplements?\b|\bthe fix\b|\bfix the\b|\bmakes? it pass\b"
    r"|\bpasses it\b|\banswers it\b",
    re.I,
)

#: Inline code spans and path-like tokens, stripped before GREEN is applied — and ONLY GREEN.
#:
#: A path is not a statement about the task. `skills/implement/SKILL.md` contains the word
#: `implement` between two slashes, and a word boundary matches there — so
#: `- [ ] T1: add a failing test, per skills/implement/SKILL.md`, a purely red task that
#: merely cites this repo's own file, read as green and cleared the check. Word-bounding the
#: alternatives does not fix it, because `/` is not a word character. Judging the line's prose
#: does. The folded templates reference implement's loop in a blockquote directly above the
#: task lines, so moving that citation onto a task line was one ordinary edit from disarming
#: this guard.
#: Its breadth is safe because the substitution only ever REMOVES characters and inserts a
#: single space, and `\S*/\S*` always consumes a whole whitespace-delimited token. So it can
#: delete a green cue but never assemble one: it cannot split a word to make a single-word cue
#: whole, and it cannot leave the one-space gap a multi-word cue like `the fix` needs. A code
#: span opened and closed INSIDE a word could do both — `re`z`implementation` clears — and that
#: is accepted rather than closed: it is not writable prose, no ordinary edit to templates.md
#: reaches it, and the alternatives are dropping the code-span branch, which reopens a real
#: hole, or a sentinel substitution, which is more machinery than the boundary is worth.
CODE_OR_PATH = re.compile(r"`[^`]*`|\S*/\S*")

#: Section heading OUTSIDE the fenced blocks — `## Feature`, not `## 1. Requirements`.
SECTION = re.compile(r"^## ([A-Z][A-Za-z ]*?)\s*$")
TASKS_HEADING = re.compile(r"^## 3\. Tasks")
#: ANY checkbox line inside a Tasks block is a task line. Deliberately not `T\d+:` — that
#: required an id and a colon, so `- [ ] **T1:** ...`, `- [ ] T1 — ...` and `- [ ] 1. ...`
#: parsed as nothing at all and were skipped in silence. `X` is accepted alongside `x` so that
#: this and TASK_PREFIX below agree on what a task line is; while they disagreed, a `- [X]`
#: task contributed nothing to EITHER subject and the live-spec half has no floor to notice.
#: This is the TEMPLATES' walker only: a live spec's task lines come from the gates' reader
#: (`gate_task_lines`, #299). Bolding an id or using an em dash is
#: ordinary drift in the file this guard watches, and each of those three forms let a split
#: red step through with the guard exiting 0.
TASK_LINE = re.compile(r"^- \[[ xX]\]\s")


def tasks_by_section(text: str) -> dict[str, list[tuple[int, str]]]:
    """Every Tasks block's task lines, keyed by the template section holding it.

    Located by heading rather than by line number so that editing the prose around a block
    does not silently change what is checked.
    """
    found: dict[str, list[tuple[int, str]]] = {}
    section = None
    collecting = False
    for n, line in enumerate(text.splitlines(), 1):
        m = SECTION.match(line)
        if m:
            section, collecting = m.group(1), False
            continue
        if TASKS_HEADING.match(line):
            # A Tasks block with no enclosing section would be collected under None and
            # reported as such, rather than dropped.
            collecting = True
            found.setdefault(section, [])
            continue
        if not collecting:
            continue
        if line.startswith("```") or line.startswith("## "):
            collecting = False  # the fence closed, or the next heading began
            continue
        t = TASK_LINE.match(line)
        if t:
            found[section].append((n, line.strip()))
    return found


path = ROOT / TEMPLATES
if not path.is_file():
    print(f"check-templates: {TEMPLATES} is missing", file=sys.stderr)
    sys.exit(1)
try:
    text = path.read_text()
except OSError as exc:
    # Existence is not readability. A guard that cannot read its subject must fail rather
    # than report success about a file it never opened — see #16, and test-gates.sh's
    # "unreadable steering file" case. Cited by name: the suite prints no case numbers, and
    # its source comments and its output order have already diverged.
    print(f"check-templates: {TEMPLATES} exists but cannot be read: {exc}", file=sys.stderr)
    sys.exit(1)

blocks = tasks_by_section(text)

#: Per SECTION, not in aggregate. The first version asserted only that each expected section
#: had a KEY in `blocks` — which `setdefault` creates at the `## 3. Tasks` heading whether or
#: not a line parsed underneath it — and then checked the total across all sections for zero.
#: One section could therefore contribute an empty work-set while the other two kept the total
#: non-zero, and the success line was reachable with the split still in the file. The floor has
#: to be as deep as the work-set, and the work-set is task lines, not headings. See #16.
thin = []
for name in EXPECTED_SECTIONS:
    lines = blocks.get(name)
    if lines is None:
        thin.append((name, "has no Tasks block at all"))
    elif not lines:
        thin.append((name, "has a Tasks block with no task line this guard could parse"))
if thin:
    print("check-templates FAILED — a template section contributed nothing to check", file=sys.stderr)
    for name, why in thin:
        print(f"  {name}: {why}", file=sys.stderr)
    print("", file=sys.stderr)
    print("  A section the guard could not read is not a section with nothing wrong in it.", file=sys.stderr)
    print("  A task line is any `- [ ] ...` line inside the section's Tasks block.", file=sys.stderr)
    sys.exit(1)

total = sum(len(v) for v in blocks.values())

split = []
for section, lines in blocks.items():
    for n, line in lines:
        # ACCUSE on the raw line, CLEAR only on the stripped prose. Normalisation is not
        # symmetric and applying it to both sides was a fail-open: stripping before GREEN can
        # only make this guard louder — a stripped green cue means the line gets flagged — but
        # stripping before RED can only make it quieter, because a stripped red cue means the
        # line is never examined at all. With it on both sides, `write the \`failing test\` for
        # X` and `add the failing/regression test for X` both cleared, and neither is contrived.
        if RED.search(line) and not GREEN.search(CODE_OR_PATH.sub(" ", line)):
            split.append((section, n, line))   # report the line as written, not as stripped

if split:
    print("check-templates FAILED — a task names a red step with no green step to answer it", file=sys.stderr)
    for section, n, line in split:
        print(f"  {TEMPLATES}:{n} ({section})", file=sys.stderr)
        print(f"    {line}", file=sys.stderr)
    print("", file=sys.stderr)
    print("  `implement`'s loop is per task: Red -> Green -> Refactor -> tick -> one commit,", file=sys.stderr)
    print("  so one task is one COMPLETE cycle and one green commit. A task that is only the", file=sys.stderr)
    print("  red half cannot be committed without ending the turn red, which quality-gate.sh", file=sys.stderr)
    print("  blocks. Fold the pair:", file=sys.stderr)
    print("      - [ ] T1: failing test for X — then the implementation that passes it", file=sys.stderr)
    print("  See #10.", file=sys.stderr)
    sys.exit(1)

# --- second subject: this repository's live specs ----------------------------------
#
# #113. The guard is positional, and the position is the load-bearing part.
#
# A task announces its SCHEDULE in its directive — the first clause, before any elaboration.
# Later clauses describe the work, and a compliant task legitimately says "after the review"
# in one of them. What a compliant task in this project's idiom rarely does is BEGIN a later
# clause with the phrase — rarely, not never, and the difference is the cost below:
# `— after the review` is a schedule, `— a live spec whose ... after the review` is a
# description. So the directive is matched anywhere and later clauses only at their start.
#
# Both halves were found by review, and each had let a real phrasing through:
#   - matching the whole line flagged this guard's own spec, whose T1 and T3 describe
#     deferral at length while being ordinary pre-review tasks
#   - matching only the directive missed `T5: bump both manifests — after the review`, the
#     mirror of #105's real T5 and a coin flip away from it in phrasing
#
# The OVER-reach edge, which is the one an author will actually hit: a compliant task whose
# DIRECTIVE names the review — `T2: a case proving the gate stays silent after the review —
# then the fix` — is flagged, and specs about the review gate are a recurring genre here
# (#8, #10, #16, #105, #113). It clears by moving the description out of the directive:
# `T2: a case for the silent gate — proving it stays quiet after the review, then the fix`.
# That is a real cost and it is why the phrase list stays short and literal.

SPECS = ".specs"

#: Phrases that schedule work after the review. Deliberately short and literal, in the
#: manner of RED and GREEN above: the guard recognises the idiom this project actually
#: writes, not every English sentence that could mean the same thing.
DEFERRAL = re.compile(
    r"after the review\b|after the reviewer\b|after the receipt\b|after the gate\b"
    r"|post-review\b|once the review\b|once the reviewer\b",
    re.I,
)

#: `- [x] T5: `, `- [ ] T5 — `, `- [ ] **T5** — `. The separator after the id may be a dash,
#: and that is not cosmetic: while this consumed only `[:.)]`, the dash form left `T5` behind
#: as the whole body, CLAUSE_BREAK read the id separator as the first clause break, and the
#: directive came back as the bare string "T5" — so the deferral was never examined and the
#: guard exited 0. TASK_LINE above records the same three forms as ordinary drift that had
#: already defeated the red/green half once. For an ACCUSING pattern, never matching is the
#: fail-open, which is why this is written to over-consume rather than under-consume.
#: The marker is any the gates' reader counts (`-`, `*`, `+`, `N.`, `N)`), because the lines
#: this strips are the ones that reader returned. Case 471 (#299).
TASK_PREFIX = re.compile(
    r"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+\[[ xX]\]\s*(?:\*\*)?\s*(?:\*{0,2}T?\d+\*{0,2}\s*(?:[:.)]|[\u2014\u2013-])\s*)?(?:\*\*)?\s*"
)

#: Em dash, en dash, semicolon, or a sentence end. Each closes a clause.
CLAUSE_BREAK = re.compile(r"\s[\u2014\u2013]\s|;|(?<=\.)\s")

#: Bold, backticks, brackets — stripped before a later clause is anchored, so that
#: `— **after the review** bump` is judged on its words rather than its formatting.
LEADING_MARKUP = re.compile(r"^[^0-9A-Za-z]+")


def clauses(line: str) -> list[str]:
    """A task line's clauses, id and checkbox removed, in order. The first is the directive."""
    body = TASK_PREFIX.sub("", line.strip())
    return [c.strip() for c in CLAUSE_BREAK.split(body) if c.strip()]


def deferral_in(line: str) -> str | None:
    """The clause that schedules this task after the review, or None."""
    parts = clauses(line)
    if not parts:
        return None
    if DEFERRAL.search(parts[0]):
        return parts[0]
    for clause in parts[1:]:
        if DEFERRAL.match(LEADING_MARKUP.sub("", clause)):
            return clause
    return None


spec_root = ROOT / SPECS
#: The gates' reader. What a task line is has one definition, `gate_tasks_text`; a second one
#: here is the copy #299 found disagreeing with it.
GATE_LIB = "hooks/gate-lib.sh"


#: What the reader calls a task, on a stripped line. A line it names that is not one means the
#: two numbered the file differently.
TASK_SHAPE = re.compile(r"^(?:[-*+]|\d+[.)])[ \t]+\[[ xX]\]")


def gate_task_lines(raw: bytes) -> list[tuple[int, str]]:
    """The lines of `raw` the gates count as tasks, as their own reader reports them.

    Raises RuntimeError when the reader cannot be run, prints a line this cannot read, or
    names a line that is not a task. No task lines is what a compliant spec looks like, so a
    reader that never ran must not yield it. Cases 472 and 477 (#299).
    """
    try:
        # The bytes this scan read, on stdin: a second read of the file could differ from them,
        # and a failed one would be an empty spec with nothing to report.
        run = subprocess.run(
            ["sh", "-c", '. "$1" && gate_tasks_text "$(cat)"', "sh", str(ROOT / GATE_LIB)],
            input=raw,
            capture_output=True,
            check=False,
        )
    except OSError as exc:
        raise RuntimeError(f"sh could not be started: {exc}") from exc
    if run.returncode != 0:
        why = run.stderr.decode("utf-8", "replace").strip().splitlines()[-1:] or ["it gave no reason"]
        raise RuntimeError(f"{GATE_LIB} did not run as the task reader (exit {run.returncode}): {why[0]}")
    # Bytes split on newlines alone, as awk splits them. Text mode turns a lone carriage return
    # into a line break, and splitlines() also breaks on form feeds and the Unicode separators;
    # either numbers the lines differently from the reader.
    source = raw.split(b"\n")
    found = []
    for row in run.stdout.decode("ascii", "replace").splitlines():
        number, _, kind = row.partition(" ")
        if not number.isdigit() or kind not in ("open", "done", "unplaced") or not 1 <= int(number) <= len(source):
            raise RuntimeError(f"{GATE_LIB} printed a line this guard cannot read: {row!r}")
        if kind == "unplaced":
            continue
        line = source[int(number) - 1].decode("utf-8", "replace").strip()
        if not TASK_SHAPE.match(line):
            raise RuntimeError(f"{GATE_LIB} names line {number} as a task, and this guard reads that line as {line!r}")
        found.append((int(number), line))
    return found


deferred: list[tuple[str, int, str]] = []
unreadable: list[tuple[str, str]] = []
unrun: list[tuple[str, str]] = []
scanned = 0

if spec_root.is_dir():
    # is_dir() succeeds on a directory this process cannot READ — stat needs only the
    # parent's execute bit — and Path.glob swallows the OSError that scandir then raises.
    # Zero entries is indistinguishable from a repository with nothing to check, so the
    # first cut of this scan printed an affirmative line about specs it never enumerated.
    # That is #16 one level up from the unreadable file below. Enumerate explicitly so the
    # failure has somewhere to go.
    try:
        slugs = sorted(d for d in spec_root.iterdir() if d.is_dir())
    except OSError as exc:
        unreadable.append((SPECS, str(exc)))
        slugs = []
    for slug in slugs:
        # `.specs/_archive/` holds records, not instructions. #105's T5 is precisely the
        # forbidden shape, and rewriting a record to satisfy a guard written afterwards
        # destroys its value as evidence — the #102 precedent. Skipped by NAME rather than
        # by depth, so widening the enumeration later cannot quietly start scanning it.
        if slug.name == "_archive":
            continue
        try:
            present = {entry.name for entry in slug.iterdir()}
        except OSError as exc:
            unreadable.append((str(slug.relative_to(ROOT)), str(exc)))
            continue
        if "spec.md" not in present:
            continue
        spec = slug / "spec.md"
        try:
            spec_raw = spec.read_bytes()
        except OSError as exc:
            # Existence is not readability, and the two are indistinguishable downstream: a
            # spec never opened contributes no task lines, and no task lines is what a
            # compliant spec looks like. Fail closed. See #16, and case 53.
            unreadable.append((str(spec.relative_to(ROOT)), str(exc)))
            continue
        try:
            task_lines = gate_task_lines(spec_raw)
        except RuntimeError as exc:
            unrun.append((str(spec.relative_to(ROOT)), str(exc)))
            continue
        scanned += 1
        for n, line in task_lines:
            clause = deferral_in(line)
            if clause:
                deferred.append((str(spec.relative_to(ROOT)), n, clause))

if unreadable:
    print("check-templates FAILED — a spec path exists but cannot be read", file=sys.stderr)
    for name, why in unreadable:
        print(f"  {name}: {why}", file=sys.stderr)
    print("", file=sys.stderr)
    print("  A path this guard could not open is not a path with nothing wrong under it.", file=sys.stderr)
    sys.exit(1)

if unrun:
    print("check-templates FAILED — the gates' task reader could not be run on a live spec", file=sys.stderr)
    for name, why in unrun:
        print(f"  {name}: {why}", file=sys.stderr)
    print("", file=sys.stderr)
    print(f"  A spec's task lines are read through {GATE_LIB}, the reader the gates use, and", file=sys.stderr)
    print("  a reader that did not run is not a spec with no task sequenced after the review.", file=sys.stderr)
    sys.exit(1)

if deferred:
    print("check-templates FAILED — a task is sequenced after the review", file=sys.stderr)
    for name, n, clause in deferred:
        print(f"  {name}:{n}", file=sys.stderr)
        print(f"    {clause}", file=sys.stderr)
    print("", file=sys.stderr)
    print("  review-gate.sh arms when a spec has no unticked tasks, which stands in for", file=sys.stderr)
    print("  'implementation is finished'. A task held back until after the review keeps", file=sys.stderr)
    print("  that box unticked for the whole review, so the gate stays silent during the", file=sys.stderr)
    print("  one stretch it exists to cover.", file=sys.stderr)
    print("", file=sys.stderr)
    print("  Work that belongs after the review is a STEP of `implement`, beside the work", file=sys.stderr)
    print("  log entry and the `Status: done` flip — not a task. See #113.", file=sys.stderr)
    print("", file=sys.stderr)
    print("  If the task is NOT deferred and merely describes deferral, move the phrase out", file=sys.stderr)
    print("  of the directive and out of the start of a clause.", file=sys.stderr)
    sys.exit(1)

# "0 live spec(s), none deferred" reads as a clean bill of health for a scan that examined
# nothing. Say which of the two happened.
specs_note = (
    f"{scanned} live spec(s), no task sequenced after the review" if scanned else "no live spec to scan"
)
print(
    f"check-templates: {total} task line(s) across {len(blocks)} template(s), no split red steps; "
    f"{specs_note}"
)
