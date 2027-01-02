# Spec: the suite's three long Python bodies move from heredocs to files of their own
- Slug: 384-the-suite-python-moves-to-files   Issue: 384   Type: chore   Status: done
- Author: m0m0i   Date: 2026-12-28

## 1. Requirements (WHAT / WHY)
- What changes: the three Python bodies of more than 40 lines that the suite carries in heredocs become files under `scripts/test-gates/`, byte for byte, and the lines that ran them run the files. The runner names those files, as it names the subject files.
- **What must NOT change:**
  - **The output.** A whole run prints what `main` at `fd88685` prints, byte for byte, under macOS `sh` and under `dash`: 557 passed, 0 failed, 1 skipped. No case is added, so this holds for the whole pull request and not only for its first commit.
  - **The text.** Each new file equals the heredoc body it replaces. In the two subject files that held them, nothing changes but the lines that open and close each heredoc, the line that runs the harness, and one comment that says where the harness is.
  - **How a body runs.** What Python is given: its arguments, its environment, its working directory, and for the two bodies read on stdin, stdin itself.
  - **Never fail open.** A file the suite needs that is missing or cannot be read ends the run non-zero before any case, with no count line. It does not skip, and no case reads its absence as a result.
  - **What the suite needs to run:** `sh`, `git` and a stdlib `python3`. `.github/workflows/ci.yml` and `.steering/tech.md` are not in the diff, and `scripts/` is not shipped, so there is no version bump.
- Why now: the Python is the bulk of the suite's two longest files, so it decides what #387 has to split. `gh-guard.sh` is 2,156 lines, 1,651 of them one harness; `reviewer-allow-list.sh` is 2,152, 461 of them two bodies.
- What is true today, measured on `main` at `fd88685`:
  - The suite holds 146 heredocs of 3,223 lines. 103 are Python, 2,867 lines, and every one is quoted, so no body is expanded by the shell. One is the gh guard's harness, written to `$TMP` with `cat` and run once by path with `python3 -I`; 102 are read by `python3 -` on stdin.
  - By length: the harness, 1,651 lines; two bodies of 258 and 203; none between 41 and 100; five of 21 to 40; and 95 of 20 or fewer, 628 lines together.
  - None of the three long bodies reads `sys.argv[0]`, `__file__` or stdin, and each parses as Python by itself.
  - `python3 - < file` gives Python what a heredoc gives it, under both shells: `sys.argv[0]` is `-`, `sys.path[0]` is the empty string, and stdin is the body. `python3 file` differs in both values, and puts the file's directory on the import path.
  - A missing file: read on stdin, the shell does not start Python, the substitution is empty and the status is 1 under macOS `sh` and 2 under `dash`; run by path, Python exits 2, which is also the status the gh guard blocks with. Each of the three cases fails on an empty result today (`hj_out` and `rv_out` on the empty string, a harness group on a line that is not there).
  - A prototype that makes the extraction and nothing else: a whole run's stdout is identical to `main`'s under both shells, and no `__pycache__` appears beside the files.
  - CI lints Python under `assets/` only, and nothing outside the suite lists `scripts/`. `:(glob)scripts/**/*.py` is on `- Source globs:`, so the new files are source to both gates.
- Acceptance criteria:
  - [ ] **AC1:** THE SUITE SHALL behave identically: the same stdout as at `fd88685` under macOS `sh` and under `dash`, compared with `cmp`, at the commit that makes the extraction and at the last one.
  - [ ] **AC2:** `scripts/test-gates/gh-guard-harness.py`, `hooks-file-rerender.py` and `antigravity-reviewer-frontmatter.py` SHALL each equal, by `cmp`, the heredoc body it replaces at `fd88685`, and `git diff --numstat fd88685` SHALL show 2 lines added and 1,655 removed in `gh-guard.sh`, and 2 added and 467 removed in `reviewer-allow-list.sh`.
  - [ ] **AC3:** WHEN a `*.py` file the runner names is missing, is not a regular file or cannot be read, or a `*.py` file directly in `scripts/test-gates/` is not named, THE RUNNER SHALL say so in one line on stderr that names the file, run no case, print no count line and exit non-zero.
  - [ ] **AC4:** With two seeded mutants, one that the gh guard's harness catches and one that both other bodies catch, a whole run SHALL fail the same cases, by name and in the same order, at `fd88685` and on the suite as this spec leaves it, and at least one failing case SHALL be reported from each of the three bodies.
  - [ ] **AC5:** After the change no Python body of more than 40 lines is in a heredoc, and none of 40 or fewer has moved. AC3 holds under macOS `sh` and under `dash`, shown by sub-cases that are red before the runner's check exists and under a named mutation of the line each pins. `./scripts/check-version-bump.py` passes with no bump.
- Out of scope:
  - The 100 Python bodies of 40 lines or fewer, 755 lines, and the 43 heredocs that are not Python. A helper of a screen or less is read beside the case that runs it.
  - A check that keeps a body from growing past 40 lines again. The floor is measured here, once.
  - Linting or formatting the moved Python. It moves byte for byte, and CI's `ruff` reads `assets/` only.
  - Subjects under the wrong header: both of `reviewer-allow-list.sh`'s bodies are about a re-run of `init`, and stay there (#387). Helpers shared across files (#385), and processes (#386).

### Clarifications
Asked and answered on 2026-12-28; the maintainer took the recommended answer.
- **Q1. Which bodies get a file?** Those of more than 40 lines: three files, 2,112 lines, 74% of the suite's Python. The alternatives were more than 20 lines, eight files for 127 lines more, and more than 10, sixteen files.
- Decided without asking, because the repository answers them:
  - **The two bodies read on stdin stay read on stdin,** as `python3 - < file`. It is the one form that changes nothing Python sees (the measurement above), and it keeps the files' directory off the import path, where a file named like a module would otherwise shadow it.
  - **The harness is run where it is,** not copied to `$TMP` first. It is already run by path and with `-I`, which leaves the script's directory off the import path; the one value that differs is `sys.argv[0]`, which it does not read.
  - **The files sit directly in `scripts/test-gates/`, and the runner names them.** #383's runner reads `*.sh` directly in that directory, and its second review noted that a file not named `*.sh` is neither run nor reported. Naming `*.py` the same way is what makes a missing file a stop and not a case's guess, since a harness that is not there exits with the gh guard's own blocking status.
  - **A file's name is its subject:** `gh-guard-harness`, `hooks-file-rerender`, `antigravity-reviewer-frontmatter`. None can be imported by name, having a hyphen.
  - **No case is added.** The runner's new lines are pinned by sub-cases of two cases `runner.sh` already has, so the count line does not move.

## 2. Design (HOW)
- Approach, and the order of operations:
  - **The extraction,** by a script kept out of the repository. For the harness: the `cat > "$TMP/ghg-harness.py" <<'GHG_HARNESS'` line, the body and its terminator go; the line that ran `"$TMP/ghg-harness.py"` runs `"$SUITE_DIR/gh-guard-harness.py"` with the same interpreter, flag and arguments; and the comment above says the file is beside this one, where it said "written here". For each of the other two: `python3 - <<'EOF'` becomes `python3 - < "$SUITE_DIR/<name>.py")` on the line that opened the substitution, and the body, the `EOF` and the `)` after it go. The assignments, the environment given to Python and everything after are as they were.
  - **The runner** gains a second list, `SUITE_PY`, one name to a line, each `scripts/test-gates/<name>.py`. Before the first case, beside the checks it has: each is a regular file it can read, and every `*.py` directly in the directory is on the list. A miss is the same one line through `suite_stop`, and `exit 1`. A Python file has no last line to check and is not sourced, so it joins neither `SUITE_FILES`, which is the shell text the suite's own lints read, nor the loop.
  - **The cases.** `rn_tree` gives its tree an empty file for each name on `SUITE_PY`. "a file it names that is missing, a directory or unreadable" gains the same three halves for a `*.py` file, and "a *.sh file beside the others that it does not name" gains a `*.py` file that is not named. The case on the text the runner hands a case to read already compares that list whole, so it pins that no `*.py` file is in it.
  - **ADR-14** gains one dated line under Consequences: a `*.py` file directly in the directory is named by the runner too. Its sentence that a file not named `*.sh` is neither run nor reported stays, for every other name.
  - Narrower, the extraction alone: a missing file would then fail its case and not the run, which is true today for all three but is pinned by nothing. Wider, a floor of 20 or 10 lines: the maintainer chose against both (Q1).
- Affected files: `scripts/test-gates/gh-guard.sh`, `scripts/test-gates/reviewer-allow-list.sh`, the three new `*.py` files, `scripts/test-gates.sh`, `scripts/test-gates/runner.sh`, `docs/decisions/ADR-14-…md`. Nothing shipped.
- **Coverage gap:** no case says "the same Python ran". The proof is by comparison, recorded here: `cmp` of each file against its old body (AC2), `cmp` of a whole run's stdout under each shell (AC1), and the two mutants, which show that each moved body still fails when what it tests is broken (AC4). The runner's new check is new behaviour and gets sub-cases (AC3, AC5).
- Rollback: revert the pull request.
- Risks and trade-offs:
  - A case and its long body are now read in two files. That is the price of the floor, paid for three bodies and not for a hundred.
  - A traceback from the two bodies read on stdin still says `<stdin>`, with the line number now the file's own. The harness's says its path.
  - A branch that edits one of the three bodies conflicts on merge and re-applies its edit to the file. No pull request is open on 2026-12-28; #395's branch touches neither file.
  - The suite is 2,112 lines shorter in shell and no faster.
- What the implementation found, 2026-12-28:
  - The extraction is commit `449b9cb`. Its whole run, and the whole run of T2, print `main`'s stdout byte for byte under both shells.
  - The guard mutant was shown to be caught before a whole run was spent on it: the harness alone, run against the mutated library, failed 2 of its 22 groups.
  - T2's red is a runner that has the list and no check. A runner without the list stops on an unset name, which says nothing about the check.
  - The comment at the top of `runner.sh` said what a stub held before #383's fifth task, which #383's second review recorded. It is corrected here, since T2 rewrites that sentence for the empty Python files.
  - After T2 the diff of `gh-guard.sh` and `reviewer-allow-list.sh` against `fd88685` is what it was after T1: T2 touches neither.
  - `gh-guard.sh` is 503 lines and `reviewer-allow-list.sh` 1,687. The suite's longest files are now `leakage.sh` (1,767), `reviewer-allow-list.sh`, `review-gate-repository-wide.sh` (992) and `document-set.sh` (868), which is #387's starting point.
  - An unmutated whole run took 336 to 347 s on 2026-12-28, over eight runs, four under each shell.
- Proof record, measured on 2026-12-28:
  - **AC1.** At `fd88685`, at `449b9cb` and on the tree of T2, `894c681`: a whole run under macOS `sh` and under `dash`, 557 passed, 0 failed, 1 skipped, each stdout equal by `cmp` to the same shell's run at `fd88685`.
  - **AC2.** `git show fd88685:scripts/test-gates/gh-guard.sh | sed -n '115,1765p'` equals `scripts/test-gates/gh-guard-harness.py` by `cmp`. From `git show fd88685:scripts/test-gates/reviewer-allow-list.sh`, lines 1,612 to 1,814 equal `hooks-file-rerender.py` and lines 1,865 to 2,122 equal `antigravity-reviewer-frontmatter.py`. `git diff --numstat fd88685` gives `2 1655` for `gh-guard.sh` and `2 467` for `reviewer-allow-list.sh`.
  - **AC3 and AC5, the runner's lines.** 32 mutations of the text of T2, one at a time, each run against `lib.sh` and `runner.sh` from an empty directory under macOS `sh` and under `dash`, with the same result in both. Unmutated, the seven cases pass.
    - Of the lines this spec adds, "a file it names that is missing, a directory or unreadable" red: "a named Python file is not checked before the run", "a named Python file need not be a regular file", "a named Python file need not be readable".
    - "a *.sh file beside the others that it does not name" red: "a Python file that is not named passes".
    - "with every file in place and whole" red: "the Python files are not known when the directory is read", "only the last Python file named is known".
    - "the text it gives a case to read" red: "the Python files join the text a case reads".
    - The 25 of #383's record that still apply, each red on the case #383 names for it. One of #383's 26 is not repeated: "only the first file beside them is looked at".
  - **Red first, T2.** Against a runner with `SUITE_PY` and no check, the two cases fail on their Python halves under both shells: a missing, a directory-shaped and an unreadable file, and a `*.py` file that is not named.
  - **AC4.** The mutants: in `scripts/claude-hooks/gh_guard_lib.py`, `"echo"` leaves `QUIET`, so `echo` is no longer a command that never runs its arguments; in `hooks/gate-lib.sh`, `[ "$_verdict" = CLEAN ]` reads `= CLEANX`. At `fd88685` and on the tree of T2: 532 passed, 25 failed, 1 skipped under both shells, the same 25 names in the same order and the same stdout, by `cmp`. Two of the 25 are the harness's groups ("the gh guard finds gh run by name, path, variable, wrapper or shell, and lets a gh word no command runs pass", and the one that blocks a gh word "in a variable, a substitution, xargs, inline code"), one is "the hooks file is re-rendered from the template that wrote it", and one is "Antigravity SDD reviewers have their frontmatter classified and rewritten".
  - **AC5, the floor.** After the change the suite's heredocs hold 100 Python bodies of 755 lines, the longest 30 lines. The bodies of 40 lines or fewer are the same set before and after, compared by file, terminator, length and first line.
  - **The final text,** `894c681`: the other nine validators, `sh hooks/harness-checks.sh` and `./scripts/check-version-bump.py fd88685` ("no shipped file changed") exit 0. `.github` and `.steering` are not in the diff.
  - Not measured here: the suite under CI's `sh`, which the pull request's run is the first to show for this change.
- Review, 2026-12-28: CLEAN at `df8b4cb`, 0 BLOCKER, 0 HIGH and 0 MEDIUM, by `gate-sdd-reviewer` as a subagent. It ran the suite once under macOS `sh` (557 passed) and every other validator, reproduced AC2, and found no way for a case to pass or skip on an absent or empty file and no line of the runner that can be removed with every case green. It did not reproduce `dash`, the `cmp` of stdout with `main`'s, AC4's runs, the 32 mutations or the count of bodies. It notes that it ran the text comparison with read-only commands outside its allow-list.
  - LOW, fixed after the receipt, in a document off `- Source globs:`: ADR-14's new line did not say that it makes the sentence above it, about a file not named `*.sh`, true of every name but `*.py`. It now does; that sentence is untouched.
  - INFO, not this spec's, no issue yet: in `reviewer-allow-list.sh` the case that reads `rv_out` can report ok when its body raises after it has written `rv-rendered-agent.md` and before it prints, on a machine with `agy` on `PATH`, because the status of the substitution is not read. It was so before the move, and a missing or empty file still fails. Read from the code by the reviewer, not run.
  - INFO, not changed: the title of the case "a *.sh file beside the others that it does not name" now also covers a `*.py` file, and stays as it is so that stdout does not move; and the runner's comment and ADR-14 state the floor of 40 lines as a rule that nothing checks, as Out of scope says.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: record the baseline on `fd88685`, a whole run under macOS `sh` and `dash`, and one more with the two mutants applied, each mutant chosen by reading the case that pins it; then the extraction; `cmp` of the three files against their old bodies, the `numstat` of the two subject files, and `cmp` of both shells' stdout (AC1, AC2)
- [x] T2: the `*.py` halves in `runner.sh`'s two cases and the empty files in `rn_tree` — red against T1's runner — then `SUITE_PY`, the runner's two checks and ADR-14's line — green; each named mutation of the new lines against its case; a whole run under both shells, stdout still `fd88685`'s (AC1, AC3, AC5)
- [x] T3: the two seeded mutants as a whole run on the suite as T2 leaves it, compared with T1's; the count of Python bodies by length after the change; the proof record under Design; every validator on the `- Validators:` line, `sh hooks/harness-checks.sh` and `./scripts/check-version-bump.py` green (AC4, AC5)
