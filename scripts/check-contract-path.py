#!/usr/bin/env python3
"""Every statement of where the reviewer contract lives must name the same place.

#82: that one fact was written in file after file and nothing compared them, so it drifted into
four different forms and stayed that way for months. Review did not catch it — it surfaced
only when `init` was run against a real project (#76), and by then a consumer copying a
reference reviewer got a reviewer whose first instruction did not resolve, which the contract
itself answers with "say so and stop".

**A reviewer names the relative form AND a concrete destination per harness.** These files ship
to Claude Code (`.claude/agents/`) and to Antigravity (`.agents/`), so a single absolute root
would be wrong for one of them by construction — but the relative form alone resolves from
*neither* project root, because a reviewer reads its own instruction with the project root as
its working directory. The relative form says where the file lives; the concrete ones are what
can actually be opened. Both belong in the file.

A separate guard rather than an extension of `check-receipt-schema.py`: that one already has a
subject, and #117 records what a guard acquiring a second one with a different lifetime costs.

#217: the guard then certified a disagreement of its own. #146 moved `init`'s Antigravity
placement from `.agents/` to `.agents/agents/` and left `CONCRETE` where it was, and the
document side was an `endswith` rule that any directory satisfies — so `init` and every
shipped reviewer named different directories for one harness while this printed
`11 source(s) agree`. Reported from an install. Since then the placement is stated once, in
`CONCRETE`; a document may name nothing outside a closed set; and the file that writes the
placement is held to naming every entry, so a move in any one place is red until all move.

Run from the repository root. Exits 0 when every source names the same placement.
"""
import pathlib
import re
import sys

#: The one placement, relative to whichever directory the reviewer sits in.
CANONICAL = "_shared/reviewer-contract.md"

#: The two concrete forms that placement takes, one per harness. A reviewer must name at
#: least one of these, and the reason is empirical rather than tidy: a reviewer reading its
#: own instruction is a tool-using agent whose working directory is the PROJECT ROOT, not the
#: directory its own file sits in. `_shared/reviewer-contract.md` resolves from neither root —
#: found by a reviewer following that line literally, failing, and guessing `agents/_shared/`,
#: then the plugin's copy (`reviewers/_shared/` since #235) rather than the install's. Identical here only by luck. The bare
#: relative form is the right way to SAY where the file lives and is useless for opening it.
#:
#: The Antigravity entry is the directory `init` writes — `.agents/agents/`, beside the reviewer,
#: since #146 — and it is stated here ONCE. #217 is what happens when it is stated here and
#: also, differently, in `init`: the tuple held the reviewers to `.agents/` from 0.13.0 to
#: 0.21.3 while `init` wrote elsewhere, and the rule below for documents could not see it.
CONCRETE = (
    ".claude/agents/" + CANONICAL,   # Claude Code
    ".agents/agents/" + CANONICAL,   # Antigravity
)
ALLOWED = (CANONICAL,) + CONCRETE

#: The plugin's own copy — where the file lives in THIS repository, which `check-receipt-schema.py`
#: reads and a document may cite. Never a destination: it exists in no install, and a reviewer
#: naming it is #82's original defect. So it is a form a DOCUMENT may name and a reviewer may not,
#: and it is listed rather than tolerated — the old rule, "ends in the canonical suffix", let it
#: through by accident and let `.agents/_shared/` through by the same accident (#217).
PLUGIN_COPY = "reviewers/" + CANONICAL
DOCUMENTED = ALLOWED + (PLUGIN_COPY,)

#: Files that state it, in two groups, because the rule genuinely differs between them.
#: Fixed rather than globbed: `.specs/` holds records, and rewriting a record to satisfy a
#: later guard destroys its value as evidence (#102).
#:
#: EXACT — an instruction a reviewer executes. It must be the relative form and nothing else.
#: `endswith` is NOT enough here and that is the whole bug: `reviewers/_shared/reviewer-contract.md`
#: ends with the canonical suffix and is exactly what was broken, because `reviewers/` is the
#: plugin's directory and does not exist in an install. So is `../_shared/…`. Only equality
#: separates a path that resolves from one that merely looks similar.
#: SHIPPED — templates copied into either harness, so each must name BOTH concrete
#: destinations. "At least one concrete form" is not enough here and the difference is this
#: branch's central invariant: a shipped reviewer carrying only `.claude/agents/…` passes every
#: other rule while handing every Antigravity consumer a reviewer that cannot open its
#: contract. That is #82's own shape, narrowed to one harness.
SHIPPED = (
    "reviewers/ts-reviewer.md",
    "reviewers/python-reviewer.md",
    "reviewers/dart-flutter-reviewer.md",
    "reviewers/_template/reviewer.md",
)

#: INSTALLED — this repository's own reviewer. It lives in one harness, so it names that one
#: destination and naming the other would be noise. It was already correct when #82 was filed,
#: which is precisely why dogfooding never surfaced the bug: the instance we run was right and
#: the product we ship was wrong, and nothing compared the two. Pinned so that stays true.
INSTALLED = (".claude/agents/gate-sdd-reviewer.md",)

EXACT = SHIPPED + INSTALLED

#: DOCUMENTS — documents and sibling guards that draw or reference a CONCRETE tree, where
#: `.claude/agents/_shared/reviewer-contract.md` is correct and must stay allowed. Each mention
#: must be one of DOCUMENTED, and nothing else: that rejects the flat sibling
#: `.claude/agents/reviewer-contract.md` that `docs/layout.md` drew (#82), and it rejects a
#: directory no install has, which is what the rule this replaced — "ends in the canonical
#: form" — could not do (#217). Named SUFFIX until #217, after the rule it no longer carries.
DOCUMENTS = (
    "skills/init/SKILL.md",
    "skills/init/references/reviewer-and-templates.md",
    "docs/layout.md",
    "scripts/check-receipt-schema.py",
    # Both state the placement and were outside the comparison while the docstring, the CI
    # step name and the commit message all certified "every statement" — a guard's exemption
    # list is part of the guard, and an unstated omission is the defect this file exists for.
    "docs/CONTRACT.md",
    "AGENTS.md",
    "rules/AGENTS.md",
    # Added by #146 with the placement it moved, and outside the comparison until #217 — the
    # same omission, one release after the paragraph above was written.
    "docs/fidelity.md",
)

#: PLACING — the file that WRITES the placement, held to the rule the shipped reviewers are held
#: to: it must name every CONCRETE destination. A document may name only what is in the set; a
#: reviewer must name every destination; and without this the one file that decides where the
#: contract goes could drop to the bare form and the set would be anchored to nothing. Each
#: entry must also be in DOCUMENTS, because that is the loop that reads it — see shape_problems.
PLACING = (
    "skills/init/SKILL.md",
    "skills/init/references/reviewer-and-templates.md",
)

SOURCES = EXACT + DOCUMENTS

#: Floors. An empty work-set makes every loop below run zero times, `problems` stay empty, and
#: the success line print `0 source(s) agree` at exit 0 — a guard certifying a comparison it
#: never made. `check-receipt-schema.py:150,256` already carries this for its two tuples and
#: case 49 pins it; the same tuple arrived here without it one release later.
MIN_SHIPPED, MIN_INSTALLED, MIN_DOCUMENTS, MIN_PLACING = 4, 1, 8, 2

#: Where each group's members must live. The grouping IS an exemption list — `SHIPPED` must name
#: both destinations and `INSTALLED` only its own — so moving one entry between the tuples grants
#: an exemption in a one-line diff that reads as tidying. The distinguishing property was stated
#: only in the comments beside them, which is the shape this branch spent three rounds proving is
#: not enough.
SHIPPED_PREFIX = "reviewers/"
INSTALLED_PREFIXES = (".claude/agents/", ".agents/agents/")

#: Constraint this imposes, stated because it is real and otherwise invisible: a document must
#: write the whole path on ONE physical line. Splitting `_shared/` onto its own tree row leaves
#: `reviewer-contract.md` bare, which reads here as the flat form and fails with a message
#: about a wrong path rather than a wrong line break. Teaching the guard to parse ASCII trees
#: was considered and rejected — that is materially more code between reading an input and
#: deciding, and every branch of it is a new way to match nothing and pass, which is G-1 risk
#: bought for a cosmetic gain. The dumb regex is the right trade; it just has to say so.
#:
#: Any path-shaped mention, including a bare filename — `docs/layout.md` drew the flat sibling
#: inside an ASCII tree, which is exactly the form a stricter pattern would have missed.
MENTION = re.compile(r"[\w./-]*reviewer-contract\.md")


def shape_problems():
    """Everything wrong with the work-set itself, before any file is compared.

    A function rather than a block in `main()`, and that is structural rather than tidy: these
    clauses append to a list that is inspected exactly once, so a seventh clause written below
    that inspection would compute, append, and never be read — exit 0, success line, nothing
    looked at. This branch hit "a check that cannot fire" four times; here the collector has no
    scope outside this function, so a misplaced clause fails at authoring time.
    """
    shape = []
    if (
        len(SHIPPED) < MIN_SHIPPED
        or len(INSTALLED) < MIN_INSTALLED
        or len(DOCUMENTS) < MIN_DOCUMENTS
        or len(PLACING) < MIN_PLACING
    ):
        shape.append(
            f"work-set below its floor: {len(SHIPPED)} shipped (min {MIN_SHIPPED}), "
            f"{len(INSTALLED)} installed (min {MIN_INSTALLED}), "
            f"{len(DOCUMENTS)} documents (min {MIN_DOCUMENTS}), "
            f"{len(PLACING)} placing (min {MIN_PLACING})"
        )
    # A floor counts entries, not distinct names, so a duplicate satisfies it while the source it
    # replaced stops being compared — a plausible copy-paste when a reviewer is added.
    if len(set(SOURCES)) != len(SOURCES):
        dupes = sorted({n for n in SOURCES if SOURCES.count(n) > 1})
        shape.append(f"duplicate source(s), so a name was displaced rather than added: {dupes}")
    # And an entry in the wrong tuple silently grants itself the weaker obligation.
    for n in SHIPPED:
        if not n.startswith(SHIPPED_PREFIX):
            shape.append(f"`{n}` is in SHIPPED but does not live under `{SHIPPED_PREFIX}`")
    for n in DOCUMENTS:
        if n.startswith(SHIPPED_PREFIX) or n.startswith(INSTALLED_PREFIXES):
            shape.append(
                f"`{n}` is a reviewer but sits in DOCUMENTS, where the plugin's own copy is an "
                f"accepted form — `{PLUGIN_COPY}` passes that rule, and it is the original defect"
            )
    for n in INSTALLED:
        if not n.startswith(INSTALLED_PREFIXES):
            shape.append(
                f"`{n}` is in INSTALLED but does not live under "
                f"{' or '.join(INSTALLED_PREFIXES)} — only an install may name one destination"
            )
    # A PLACING entry is checked inside the DOCUMENTS loop, so one that is not also a document is
    # never read: its obligation evaporates and the success line prints.
    for n in PLACING:
        if n not in DOCUMENTS:
            shape.append(
                f"`{n}` is in PLACING but not in DOCUMENTS, so no loop reads it and the rule "
                f"that it name every destination is checked by nothing"
            )
    return shape


def main():
    if problems := shape_problems():
        print("check-contract-path FAILED", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        print(
            "\n  A source removed from a tuple, displaced by a duplicate, or moved to the tuple "
            "with\n  the weaker obligation is a source that stopped being checked — and that "
            "must not read\n  as agreement.",
            file=sys.stderr,
        )
        raise SystemExit(1)

    problems = []
    for name in SOURCES:
        path = pathlib.Path(name)
        if not path.is_file():
            # Not "nothing to compare". A source that has vanished is a source no longer
            # agreeing with anything, and four of five compared with a success line printed
            # is #16.
            problems.append(f"{name}: does not exist, so its statement cannot be compared")
            continue
        try:
            text = path.read_text()
        except OSError as exc:
            problems.append(f"{name}: cannot be read ({exc.strerror})")
            continue

        mentions = MENTION.findall(text)
        if not mentions:
            # The quieter half: nothing disagrees because nothing is left to disagree. A file
            # that stopped naming the contract has stopped being checked, silently.
            problems.append(f"{name}: names no reviewer-contract path at all")
            continue

        if name in EXACT:
            for stated in sorted(set(mentions)):
                if stated not in ALLOWED:
                    problems.append(
                        f"{name}: says `{stated}`, which is not one of the allowed forms "
                        f"({', '.join(ALLOWED)})"
                    )
            # …and the forms a reader can actually open from the project root. `all` for a
            # shipped template, because it is copied into either harness; `any` for an install,
            # which only has one. Naming only the relative form is how this branch's own
            # replacement fix failed its review.
            missing = [c for c in CONCRETE if c not in mentions]
            if name in SHIPPED and missing:
                problems.append(
                    f"{name}: is shipped to both harnesses and does not name "
                    f"{', '.join(missing)}. A reviewer reads its own instruction with the "
                    f"PROJECT ROOT as its working directory, so `{CANONICAL}` alone resolves "
                    f"to nothing, and one destination serves only one harness"
                )
            elif name in INSTALLED and not any(m in CONCRETE for m in mentions):
                problems.append(
                    f"{name}: is an install and names no concrete path — one of "
                    f"{', '.join(CONCRETE)} must be present"
                )
        else:
            for stated in sorted(set(mentions)):
                if stated not in DOCUMENTED:
                    problems.append(
                        f"{name}: says `{stated}`, which is not a form the placement takes "
                        f"({', '.join(DOCUMENTED)})"
                    )
            # The file that writes the placement states every destination, as a shipped reviewer
            # does; the closed set above is a set of what it says.
            missing = [c for c in CONCRETE if c not in mentions]
            if name in PLACING and missing:
                problems.append(
                    f"{name}: writes the placement and does not name {', '.join(missing)} — "
                    f"every other document is held to the destinations this file states, so it "
                    f"must state both"
                )

    if problems:
        print("check-contract-path FAILED", file=sys.stderr)
        for p in problems:
            print(f"  {p}", file=sys.stderr)
        print(
            f"\n  A reviewer names `{CANONICAL}` — where the file lives — AND the concrete\n"
            f"  path for each harness it ships to: {', '.join(CONCRETE)}.\n"
            f"  The relative form alone resolves from neither project root, because a reviewer\n"
            f"  reads its own instruction with the project root as its working directory.",
            file=sys.stderr,
        )
        raise SystemExit(1)

    print(f"check-contract-path: {len(SOURCES)} source(s) agree on `{CANONICAL}`")


if __name__ == "__main__":
    main()
