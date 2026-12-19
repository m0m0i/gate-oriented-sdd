# Spec: the suite's last lines say which cases failed, or that the run was aborted
- Slug: 382-failing-names-print-last   Issue: 382   Type: feature   Status: approved
- Author: m0m0i   Date: 2026-12-16

## 1. Requirements (WHAT / WHY)
- User story: As a contributor or an agent session whose turn the quality gate blocked on `scripts/test-gates.sh`, I want the last twenty lines of the suite's output to say which cases failed, or that the run never finished, so that I do not pay for a second whole run to find out.
- Serves: `- Owns: gates never fail open`, through rule G-4: a run that stopped part-way and a run that passed must not read alike. Backlog row 3, step (2); no capability in `docs/PRD.md`.
- What is true today, measured on `main` at `acda0aa`:
  - The gate shows `tail -20` of a failing validator, and the same of one cut off at its deadline (`hooks/quality-gate.sh`). The suite's last two lines are a blank and the count, so a block shows the last eighteen results.
  - A `FAIL` line carries a detail, and a detail can be several lines: many are a gate's whole output.
  - A shell that ends before the count says nothing of it. Its status is no guide either: in the `EXIT` trap `$?` is 0 after `exit 0`, after running off the end, and under macOS `sh` after a `HUP` or a `TERM`.
  - Under `dash` a signal does not reach the `EXIT` trap at all. With traps of its own for `HUP`, `INT` and `TERM`, the shell prints its line under both shells, well inside the 2 s the gate's deadline leaves between `TERM` and `KILL`, unless the command it is waiting for survives the `TERM`.
  - Three stretches of the suite (the cases of #304) trap `TERM` themselves and end with `trap - TERM USR1`, which would clear such a trap for the rest of the run.
- Acceptance criteria:
  - [ ] **AC1:** WHEN one or more cases fail THE SUITE SHALL print one line for each after the last case and directly above the count line, so that they fall inside the last twenty lines of output: the name, then the detail on that same line, cut at 200 bytes and never inside a character.
  - [ ] **AC2:** WHEN more than 18 cases fail THE SUITE SHALL print the first 17, then one line that says how many it left out, and the count line stays last.
  - [ ] **AC3:** WHEN the shell exits before the count line is printed, a `HUP`, an `INT` and a `TERM` included, THE SUITE SHALL print as its last line one `ABORTED` line that says how it ended, how many cases it had reported and how many of them failed, and names the last case reported or says that none was; above it, AC1's lines for the cases that had failed, 10 at most, as 9 and a line for the rest when there are more. It SHALL exit non-zero: with the status the shell was leaving with, 128 and the signal's number for a signal, or 1 where that status is 0. No part of the `ABORTED` line reads as a count line.
  - [ ] **AC4:** WHEN every case passes THE SUITE SHALL print what it prints today, byte for byte, followed by the new cases' lines.
  - [ ] **AC5:** WHEN a fixture builder has stopped the run inside a `$(…)` or a `( … )` THE SUITE SHALL print no further result, a `skip` line included, before its `ABORTED` line.
  - [ ] **AC6:** AC1 to AC5 hold under macOS `sh` and under `dash`, and each is shown by a case that is red before the change and under a named mutation of the line it pins.
- Out of scope:
  - A `KILL`, which no shell can answer, and a `TERM` that arrives while one of #304's three stretches is listening for it: those record it as a named failure, as today.
  - A reader that closes the pipe (`… | head`): under `dash` the suite dies of `PIPE` with no line, as today.
  - Quiet on pass, and a digest per file: #386. What the gate tails. The `FAIL` line where the failure happens, which stays as it is.

### Clarifications
Asked on 2026-12-16 and answered on 2026-12-18; the maintainer took the recommended answer to each, and AC1 to AC3 are amended for them.
- **Q1. Does a repeated line carry the name alone, or the name and a short detail?** The name and the detail. The detail is the reason, and without it the block still costs a second run.
- **Q2. Does an aborted run repeat the failures it had seen?** Yes, fewer of them, so that the shell's own message keeps its place in the twenty lines.
- Decided without asking, because the repository answers them. The issue's three open questions: a signal does not reach `dash`'s `EXIT` trap, so the suite traps `HUP`, `INT` and `TERM` itself; the cap is in lines, 18 and 10, and a detail is cut so that one failure is one line; and an abort has no status of its own, since nothing reads the suite's status beyond zero or not (the gate's one special case is 127, which the suite does not produce).

## 2. Design (HOW)
- Approach and key decisions:
  - **A frame, marked.** The lines that start a run and end it sit together above the first helper, between two marker comments: the counters, `report`, `note_skip`, the traps, and `suite_finish`, which is today's last three lines as a function the file's last line calls. Nothing else in the file changes place.
  - **`report` remembers.** It sets the last case's name, and on a failure appends one line to a variable: `  FAIL <name> — <detail>`, the detail through `tr` and `awk` under `LC_ALL=C`, which put it on one line, cut it at 200 bytes, drop a UTF-8 sequence the cut left open, and mark the cut with `…`. Measured in a temporary directory under both shells at every cut point of a multi-byte string: valid UTF-8 each time. A variable and not a file, so the list cannot fail to be written. A `report` inside a subshell would be lost to it, as its count is lost today; none of the 1,008 calls has a `(` before it on its line.
  - **`suite_finish`** prints the blank line, the list capped as AC2 says, and the count line, then marks the run as counted. The list goes to stderr, where `FAIL` lines go; the count stays on stdout. With no failure it prints exactly today's bytes.
  - **One `EXIT` trap, `suite_exit`.** It reads `$?` first. If the run was counted it removes `$TMP` and leaves, as today. Otherwise it prints a blank line, the list capped as AC3 says, and `test-gates: ABORTED <how> after <n> cases, <m> of them failed; last case reported: <name>`, where `<how>` is `with status <n>` or `by <signal>`; removes `$TMP`; and exits with AC3's status. "Counted" is a flag, because the status cannot tell the two apart (the measurements above).
  - **Signals.** `suite_signals` traps `HUP`, `INT` and `TERM` to record the signal's name and `exit` with 128 plus its number, which runs `suite_exit`. The three `trap - TERM USR1` lines of #304's stretches become `trap - USR1; suite_signals`. Measured: with these traps a `TERM` to the shell and its child gives the line and status 143 under both shells in under a second; a child that survives the `TERM` holds the shell until the `KILL`, and nothing prints.
  - **A stopped fixture (AC5).** `fixture_stopped` already exits 1 from `report`, from `fixture` and before the count; `note_skip` calls it too. That exit now reaches `suite_exit`, so a stop inside a `$(…)` ends with the builder's line and then the `ABORTED` line. #381 left the read before the count unpinned for want of a line to observe; AC3's case observes it.
  - **How a case sees a whole run.** A case copies the frame out of `$SUITE_FILES` by its markers into a script under `$TMP`, appends a body of its own (`report` calls, a failing step, a `sleep` it then signals) and the call to `suite_finish`, and runs it as a process: with `sh`, and with `dash` too where `dash` is installed. That is the one way to observe an `EXIT` trap, which does not run in a subshell. It reads the suite's text, as #381's lint case does, and for the same reason goes red if the markers are gone. #383 turns the frame into a file a case can source, and the markers go then.
  - Narrower, names only, or no list on an abort: the maintainer chose against both (Q1, Q2). Wider, a line per failure with the whole detail: one failing gate case would fill the twenty lines by itself.
- Affected modules and files, per `.steering/structure.md`: `scripts/test-gates.sh` only. Not shipped, so no version bump; it is on `- Source globs:`.
- Contract changes, and who else consumes them: the suite's output on a failing or aborted run, and its status on an abort that used to end 0. Read by people, by the gate's `tail -20`, and by CI as zero or not. No script in the repository reads the count line, by a search of every `.sh`, `.py`, `.yml`, `.json` and `.md` outside the logs. #383's proof is byte-identical output, which these lines are part of from here on.
- Risks and trade-offs:
  - A run that used to end 0 without its count now ends 1. That is the point, and it is the one way this can turn a green run red: a path that leaves the file early on purpose. None exists; the whole run under both shells is the check.
  - `awk` on CI is not the `awk` here. #381's lint case already runs under it, and CI is where this is first seen.
  - The traps change what a `HUP`, `INT` or `TERM` does to the suite's own shell: it now runs the trap, after the command in the foreground returns. A child still gets the default, since a caught signal is reset in every child.
  - The list is capped by lines, so a terminal that wraps shows more rows than twenty. The gate's block is counted in lines.
  - Unpinned by construction: the 2 s between the gate's `TERM` and its `KILL` is the gate's, and a case that timed it would be a case about the machine's load.
- What the implementation found, 2026-12-19:
  - A whole run prints `main`'s lines and then the eight new cases', under both shells: 542 passed, 0 failed, 1 skipped on `main` at `acda0aa`, and 550 here. No case that was there had to change.
  - The `ABORTED` line is on stdout, like the count it stands for. The failed cases above it are on stderr, like the lines where they failed.
  - A character that ends exactly at the cut is kept, and one the cut opened is dropped whole, for sequences of two, three and four bytes. A name is put on one line as a detail is.
  - A shell cannot trap a signal it was started ignoring, and a job started with `&` is started ignoring `INT`. The quality gate starts its check that way, so under the gate `HUP` and `TERM` are the two that end a run through its line, and `INT` stays ignored as it is today. The cases start each run with the three at their defaults, through a `python3 -c` of four lines, so that they do not depend on how the suite was started.
  - Under macOS `sh` an `INT` that reaches the shell alone is dropped when the child it waits on ends another way. A terminal and the gate's deadline signal the child too, so case 495 sends each signal to the run and to its child, where T3's line says "sent to a run waiting on a child".
  - `suite_exit` ignores the three while it prints, so a second signal does not cut the last lines short. Case 495 sends one from inside them.
  - The mark read before the count, which #381 recorded as unpinned, is pinned by case 494's last half.
  - On the suite itself: a `TERM` sent to a whole run's shell at its 61st case ended it within a second, and its last line was `test-gates: ABORTED by TERM after 61 cases, 0 of them failed; last case reported:` and that case's name.
  - A whole run's stderr holds one line, here and on `main`: `cat` given `scripts/claude-hooks/__pycache__`, a directory Python leaves there during the run. Not this issue's.
- Mutation record: measured on 2026-12-19 against the suite as T4 leaves it, 52 mutations, one at a time. Each ran the lines above `make_repo` with cases 486, 488 and 489 to 496 from an empty directory, under macOS `sh` and under `dash`, with the same result in both. Unmutated, every case passes.
  - Case 489 red, on the line a failed case leaves: "`report` keeps no line"; a detail that keeps its line breaks, its tab or its return, each alone; a name that keeps its line break; "a detail is not cut"; "the cut may fall inside a character", then a character of two, three and four bytes cut, each alone, and a cut that looks back one byte only; "a character that ends at the cut is dropped"; "the list goes to stdout"; "the frame's last marker is gone".
  - Case 490 red, on the lines above the count: "`suite_finish` prints no list", "the list comes after the count", "the cap is 19", "no line for the rest", "one line too many before it", "it counts one too few", "`suite_finish` prints two blank lines".
  - Case 491 red: "the count is never marked", "a counted run leaves `$TMP` behind".
  - Case 492 red, on the `ABORTED` line: "the EXIT trap says nothing", "the trap does not pass the status on", "an abort leaves with the shell's own status", "an abort always ends 1", "the count is marked from the start", "the line goes to stderr", "no blank line above it", "an abort leaves `$TMP` behind", "the last case is not kept", "a run with no case reported names an empty one".
  - Case 493 red: "the cap above `ABORTED` is 18", "an abort prints no list", "`ABORTED` counts the cases that passed only".
  - Case 494 red, each on its own half: `note_skip`, `report` and `suite_finish` not reading the fixture mark.
  - Case 495 red: no trap for `HUP`, for `INT`, for `TERM`, each alone; "the run does not ask for its signal traps"; `HUP`, `INT` and `TERM` ending the run with 1, each alone; "a signal is reported as a status"; "the last lines can be interrupted".
  - Case 496 red: "a stretch puts `TERM` back to its default", and the check reading no file, not reading `trap -`, and reading heredocs.
  - Not measured here: the cut under CI's `awk`, which the pull request's run is the first to show. Unpinned, as Risks says: the two seconds the gate leaves between its `TERM` and its `KILL`.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: a case that runs the frame as a process with failing reports, 1, 18 and 19 of them, one with a detail of several lines and one cut inside a character — red, the first time on the missing markers — then the markers, `suite_finish`, and `report` keeping its lines — green; the whole run compared with `main`'s under macOS `sh` and `dash` (AC1, AC2, AC4, AC6)
- [x] T2: cases for a run that ends early: `exit 0`, an unbound variable, a failed redirection on a special built-in, and a stopped fixture inside a `$(…)` followed by a skip, each with and without earlier failures, 11 of them once — red, then `suite_exit`, the counted flag and `note_skip` reading the mark — green (AC3, AC5, AC6)
- [x] T3: cases for `HUP`, `INT` and `TERM` sent to a run waiting on a child, and for a `TERM` after a stretch that ends as #304's do — red, then `suite_signals` and the three stretches' last lines — green (AC3, AC6)
- [x] T4: run each named mutation against its case and record the result under Design; the whole run compared with `main`'s under both shells once more; every validator on the `- Validators:` line and `sh hooks/harness-checks.sh` green (AC4, AC6)
