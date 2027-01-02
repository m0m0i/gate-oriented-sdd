# Spec: the README catches up with the tree in three places
- Slug: 397-the-readme-catches-up-with-the-tree   Issue: 397   Type: chore   Status: done
- Author: m0m0i   Date: 2027-01-02

## 1. Requirements (WHAT / WHY)
- What changes: three statements in `README.md` and `README.ja.md` that are no longer true of the tree, and a record in `docs/verified.md` of the run the new token figures come from.
- **What must NOT change:**
  - Every other claim in both READMEs, and that the two make the same claims in the same places. The Japanese text is a draft for the maintainer's review.
  - `scripts/check-readme-claims.py` passes: the version badge, the count of inline receipts, no count of behaviours, and the quoted declaration.
  - Nothing shipped and nothing on `- Source globs:` is touched, so there is no version bump and the suite's output does not move.
- Why now: #383 and #384 made the first statement false, so a reader who follows the link lands on a runner of 125 lines. The other two were found in the same read, when the maintainer asked whether the README reflects the implementation.
- What is true today, measured on `main` at `f300e1f`:
  - **Where the cases live.** `README.md` links `scripts/test-gates.sh` at lines 43, 184 and 259 (`README.ja.md`: 45, 192, 267), and line 184 says a verified claim names "the case in" that file. The file holds no `report` call; the cases are in `scripts/test-gates/`, one file per subject. The drift table cites three cases as `test-gates.sh` and their names, which is still how a reader sees them: all three are in `scripts/test-gates/plugin-gates.sh`, and running the file prints them.
  - **The fidelity table's lead.** "Every row was produced by running it" (line 237; 245 in Japanese) stands above two rows that say a part was not run: "an update arriving not run (#265)" and "that delivery not run in a session (#324)".
  - **The token figures.** `claude plugin details gate-sdd` on 0.49.0, with Claude Code 2.1.358, reports ~741 tokens always-on for thirteen skills and no agents, and ~60, ~60, ~60, ~40, ~60, ~60 and ~70 for `northstar`, `prd`, `design-doc`, `roadmap`, `backlog`, `sprint` and `contract`, ~410 together. The shipped files are those of the `gate-sdd--v0.49.0` tag. The README says ~1,000, from the run of 2026-10-05 (#235), and ~580, which #219 set on 2026-09-30.
  - The other three figures in that paragraph cannot be measured by that command now. "About 2,100" for the three reviewers and "about 100" for one installed reviewer's description came from the same 2026-10-05 run, on a tree whose plugin still registered the reviewers. `docs/verified.md` says the "~5,900" for the rulebooks and the contract is older than that run and was not re-measured.
  - `scripts/check-readme-claims.py` reads none of the three statements, and no case in the suite reads this repository's READMEs for them.
- Acceptance criteria:
  - [x] **AC1:** No link or sentence in either README SHALL send a reader to `scripts/test-gates.sh` for a case: each of the three links names `scripts/test-gates/`, and the text says `scripts/test-gates.sh` runs it. The drift table's three citations are unchanged.
  - [x] **AC2:** The lead of "Fidelity between the two harnesses" SHALL say what the table does: each row states what was run, and says so where a part was not.
  - [x] **AC3:** The always-on figure and the inception skills' figure SHALL each be stated with the version they were measured on, as ~740 and ~410 on 0.49.0. The reviewers, their rulebooks, the contract and an installed reviewer's description SHALL be stated without a number.
  - [x] **AC4:** `docs/verified.md` SHALL record the run of 2027-01-02: the command, both versions, the always-on figure, the figure of each of the thirteen skills, and which of the README's earlier figures it replaces and which it could not measure.
  - [x] **AC5:** `README.md` and `README.ja.md` SHALL change at the same three places and make the same claims there. `scripts/check-readme-claims.py`, `scripts/check-markdown-fences.py` and `scripts/check-leakage.sh` pass, and `./scripts/check-version-bump.py` passes with no bump.
- Out of scope:
  - The `Tested against:` line in `## Status`, which is behind `docs/verified.md` too. #162 is that line's issue and asks for more than a corrected line.
  - A guard that ties any of the three statements to its source. A dated figure does not become false, and #137 is where the guard's corpus is widened.
  - Rule G-4 in the reviewer's rulebook, which also sends a case to "`scripts/test-gates.sh`". It is the reviewer's own text and the maintainer's call, as #383's and #384's reviews recorded.
  - The other figures and version numbers in the README. Each was read against the tree on 2027-01-02 and holds; the list is under Design.

### Clarifications
Asked and answered on 2027-01-02; the maintainer took the recommended answer.
- **Q1. How does the README state the token figures?** Dated: each figure that can be measured names the version it was measured on, and `docs/verified.md` holds the run. The figures that cannot be measured with that command lose their number. The alternatives were no figure at all, and fresh figures with no date.
- Decided without asking:
  - **The links name the directory,** `scripts/test-gates/`, and the sentence beside each says the runner runs it. The directory is where a reader finds a case; the runner is what a reader runs.
  - **The drift table's citations stay as `test-gates.sh` and a case's name.** That is the command that prints the name, and AC1 is about where a reader is sent to read a case.
  - **"About 100 tokens" for an installed reviewer's description loses its number too.** It came from the run that measured the reviewers, and is not on the question's list only because the list was written from the two larger figures.
  - **The figure is written `~740`.** The command rounds per component and says its counts are estimates; 741 would claim a digit it does not have.

## 2. Design (HOW)
- Approach, and the order of operations:
  - **The record first.** `docs/verified.md` gains a section for the run, after #235's, in that document's form: the date, the issue, both versions, what was run, a table of the thirteen skills with their always-on and on-invoke figures as the command printed them, and two sentences on what it replaces and what it could not measure.
  - **The token paragraph,** in English: "That is measurable rather than asserted. On 0.49.0, `claude plugin details gate-sdd` reports **~740 tokens always-on** for the entire harness — thirteen skills, and no agents ([`docs/verified.md`](./docs/verified.md) holds the run). The three reviewers, their rulebooks and the reviewer contract are several thousand tokens more, and contribute **zero** to that figure, because the plugin registers none of them: they are files `init` copies into a project. There, the one reviewer the project installed adds its description alone, and its rulebook is read only when it reviews." The next paragraph's "~580 of that always-on total" becomes "~410 of that always-on total".
  - **The three links,** in English. Line 43: "[tested deterministically](./scripts/test-gates/)". Line 184: "or the case in the suite under [`scripts/test-gates/`](./scripts/test-gates/), which `scripts/test-gates.sh` runs, that produced it". Line 259: "([`scripts/test-gates/`](./scripts/test-gates/), run by `scripts/test-gates.sh` — the count is the suite's, not a number maintained here)".
  - **The fidelity lead,** in English: "Each row says what was run, and says so where a part of it was not."
  - **The Japanese** changes the same sentences, in the register the file already has, and is marked in the pull request as a draft.
  - Checked on 2027-01-02 and left as they are: thirteen skills, three reviewers and a template, four eval cases that do not load; the gates' budgets (170, 590 and 110 s, the 10 s margin, the `timeout`s of 600 and 120); `init`'s 85 s and "twice"; the latest release, its archive and the tag scheme; and what `check-readme-claims.py` guards.
- Affected files: `README.md`, `README.ja.md`, `docs/verified.md`. Nothing shipped.
- **Coverage gap:** nothing mechanical reads these three statements, before or after. The proof is the run recorded in `docs/verified.md`, the two READMEs read side by side, and the guards that already read the READMEs staying green.
- Rollback: revert the pull request.
- Review, 2027-01-02: CLEAN at `10ee485`, 0 BLOCKER and 0 HIGH, by `gate-sdd-reviewer` as a subagent. It ran the suite under macOS `sh` (557 passed) and every other validator, compared the record's table with the run's saved output, and reproduced the empty diff against the tag. It could not run `claude plugin details`, read a file's size or read the CLI's version, so those three rest on the author's runs.
  - MEDIUM, fixed (C-9): the record gave no outcome for AC1, AC2 or AC5. `docs/verified.md` gains a paragraph for them. The file is not on the source globs, so the receipt stands.
  - INFO, fixed: this spec said ~580 came from the 2026-10-05 run. #219 set it, as the record already said; the sentence under Requirements is corrected.
  - INFO, left: the reviewer did not re-measure the byte sizes. They are the author's, measured at `f300e1f`.
  - INFO, left: the CLI's version is what `claude --version` printed in the authoring session.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: the run's section in `docs/verified.md`, then the token paragraph and the inception skills' sentence in both READMEs; `check-readme-claims.py`, `check-markdown-fences.py` and `check-leakage.sh` pass (AC3, AC4, AC5)
- [x] T2: the three links and the fidelity lead in both READMEs; the two files compared place by place; the same three guards, `check-version-bump.py`, and the suite once under `sh` (AC1, AC2, AC5)
