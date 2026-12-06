# Spec: a Tasks section the parser cannot see reads as a spec with nothing written
- Slug: 299-tasks-the-parser-cannot-see   Issue: 299   Type: bug   Status: done
- Author: m0m0i   Date: 2026-12-06

## 1. Requirements (WHAT / WHY)
- Reproduction: #299's body. A finished spec branch (every task ticked, source changed, no receipt) whose Tasks section is written with `*`, `+` or numbered items, with tab indentation, under `### Phase` sub-headings, or under `## Tasks` with no number. Run `sh hooks/review-gate.sh` on the branch, then from another branch, then `sh assets/check-unreviewed-work.sh` against it.
- Expected: a block in every reader, as for the same spec written `- [x] T1` directly under `## 3. Tasks` (case 2). Which list marker, indentation or sub-heading the author used is not a statement about whether the work was reviewed.
- Actual: `{}` and exit 0 at turn end and in the scan, and "holds no finished, unreviewed work" with exit 0 from the CI check.
- Impact: none of the shapes is exotic, and a Markdown formatter that rewrites `-` to `*` reaches the first with no author choice (`docs/reviews/2026-10-11-deep-review.md` §1 item 4). A spec in any of them never arms the gate at any point in its life, and the turn-end gate and the pull-request check go silent together because both read through one library. Under `- Owns: gates never fail open` that is the anchor's own defect.
- **Root cause:** `hooks/gate-lib.sh:839-856` defines a task as a hyphen after spaces only, between a heading that starts `3.` and the next heading of any level. Every other shape counts zero, and since #8 `gate_spec_review_state` reads a zero total as "nothing authored, stay silent" (`:1137`). That reading is right for a draft and is given to a finished spec, because the reader has one answer for "no task was written" and "no task was recognised". The same reader has no notion of a code fence, so a `# comment` line in a fenced block inside the section ends it, and a fenced `- [ ]` example is an open task forever.
- Acceptance criteria:
  - [ ] **AC1:** WHEN a finished spec with no receipt writes its tasks as list items marked `-`, `*`, `+`, `N.` or `N)`, indented by spaces or tabs, under sub-headings of its Tasks section, or under a heading named `Tasks` with no number or another number THE SYSTEM SHALL block the turn on that branch on both blocking channels, block in the scan naming the branch, and fail `assets/check-unreviewed-work.sh`, as it does for case 2.
  - [ ] **AC2:** WHEN a spec in any of AC1's shapes still holds an unticked task THE SYSTEM SHALL stay silent in all three readers, as it does for case 1.
  - [ ] **AC3:** WHEN the Tasks section holds a fenced code block THE SYSTEM SHALL read no line inside the fence as a heading or as a task: tasks written after a fenced `# …` line are counted, and a fenced `- [ ]` example does not keep a finished spec open.
  - [ ] **AC4:** WHEN the reader counts no task and the spec holds, outside its Requirements section, a line the reader could not place — a checkbox list item under a heading that is neither named `Tasks` nor numbered `3.`, a checkbox with no list marker in front of it, or a code fence that is never closed — THE SYSTEM SHALL block in all three readers, naming the spec and the line's number and saying which form of task the gate reads.
  - [ ] **AC5:** WHEN a spec holds no checkbox outside its Requirements section — cases 11 and 12, and the same draft under `## Requirements` with no number — THE SYSTEM SHALL stay silent, and unticked acceptance criteria are still never read as tasks (case 3).
  - [ ] **AC6:** WHEN a spec has a heading named `Tasks` and a different heading numbered `3.` (`## 3. Design`, `## 4. Tasks`) THE SYSTEM SHALL read the section named `Tasks`, and a checkbox under the other is not a task.
  - [ ] **AC7:** THE SYSTEM SHALL count tasks through one reader: the steering digest's "task(s) still open" figure and the live-spec scan in `scripts/check-templates.py` take a spec's task lines from the reader the gates use, so a task deferred until after the review fails that check in every shape AC1 names.
  - [ ] **AC8:** WHEN a branch is unborn and its receipt says `verdict=CLEAN` with no `reviewed_sha` THE SYSTEM SHALL block with case 175's "has no commits yet" message. This pins the half of the unborn check #232's mutation record lists as unpinned.
  - [ ] **AC9:** the regression cases for AC1, AC3, AC4 and AC6 fail before the fix and pass after, each case is red under a named mutation of the line it pins, and every validator on `.steering/tech.md`'s `- Validators:` line and `sh hooks/harness-checks.sh` exit 0.
  - [ ] **AC10:** WHEN the task reader does not run to completion — `awk` exits non-zero, or is not there — THE SYSTEM SHALL block in all three readers, saying the spec's tasks could not be read. A byte in the spec that is not valid UTF-8 does not stop the reader, whatever locale the hook inherits.
  - [ ] **AC11:** WHEN the reader counts no task and a task-shaped line sits inside a closed code fence that is not under Requirements — a Tasks section pasted with its fence, or a whole spec wrapped in one — THE SYSTEM SHALL block as AC4 does, naming the line. A fenced checkbox under Requirements stays silent, and AC3 is unchanged where tasks are counted.
  - [ ] **AC12:** WHEN a spec's lines end in CRLF THE SYSTEM SHALL read it as it reads the same spec with LF endings.
- Out of scope:
  - #311, the digest's "0 task(s) still open" for a spec with nothing written: the sentence is its subject. This spec changes where the digest's number comes from and not what it says.
  - #160, the acceptance-criteria checkboxes no skill ticks: the gate keeps ignoring them.
  - #117, the two subjects of `scripts/check-templates.py`. Its template half keeps its own walker over `skills/spec/templates.md`, which already fails when it parses no task line.
  - Making the scan's and CI's closing paragraphs depend on the state, the finding of #232's review: the per-branch sentence names the remedy here too.
  - A task list with no checkbox at all — a table, HTML inputs. The reader has nothing to notice, and the answer to that is a spec that says it is finished some other way (its `Status:` line), which no gate reads today.

### Clarifications
None needed on what must hold: the issue's Expected is unambiguous, and the measurements under Design settle which shapes the reader misses. 2026-12-06. Where Design goes beyond the issue's candidate fix or narrows it, the bullet says so, for the maintainer to accept or strike with the spec.

Amended 2026-12-06 after the first review (BLOCKED at `082f5fd`, 2 HIGH): AC10 to AC12, the "After the first review" bullet under Design, three Blast radius bullets and T7 to T9 are new. AC1 to AC9 are as approved.

## 2. Design (HOW)
- Fix approach, and why this rather than the narrower or wider fix:
  - One reader, `gate_tasks_text`, in `hooks/gate-lib.sh`: one `awk` run over the spec's text that prints a line per finding, `<line number> open`, `<line number> done` or `<line number> unplaced`. `gate_open_tasks_text` and `gate_total_tasks_text` count its output, so the names project scripts may call keep working, and `_gate_tasks_section_text` and its two `grep`s go.
  - **The section.** A heading named `Tasks` (any level, any case, with or without an `N.` or `N)` in front, with or without a trailing parenthesis) opens it, and it closes at the next heading of the same or a higher level, so sub-headings stay inside. A spec with no heading named `Tasks` falls back to the heading that starts `3.`, which is what the gate has read until now, so `## 3. タスク` and `## 3. Implementation` keep working. **Beyond the issue:** the candidate fix names `3. Tasks` or `Tasks` only, and the fallback and AC6's precedence are added so that no spec the gate reads today stops being read.
  - **A task line.** Optional spaces or tabs, a list marker (`-`, `*`, `+`, `N.`, `N)`), spaces or tabs, then `[ ]`, `[x]` or `[X]`.
  - **Fences.** A line opening a backtick or tilde fence starts a block that ends at a closing fence of the same character and at least the same length; nothing inside is a heading or a task. **Beyond the issue:** measured as two more doors of the same root cause (below), and the sub-heading rule and AC4 are both wrong without it.
  - **Requirements.** A heading named `Requirements` or `Acceptance criteria`, else the one that starts `1.`, with the same closing rule. Checkboxes there are never tasks and never unplaced.
  - **Unplaced.** A task line outside both sections, a checkbox with no marker or no space after its marker (`[x] T1`, `-[x] T1`, `- [] T1`) outside Requirements, or a fence still open at the end of the file. The reader reports each, and the state names the first.
  - `gate_spec_review_state` gains one state, `unplaced-task=<line number>`, printed where it returns the empty state for a zero total today. **Narrower than the issue:** the candidate fix blocks on any uncounted checkbox outside section 1. With tasks counted, the verdict does not depend on the stray line (the spec is open, or it is finished and the receipt is asked for), so blocking there would add only false blocks, on a design checklist or a follow-up list under a later heading.
  - `check_spec_here`, the current-branch reader in `hooks/review-gate.sh`, and `gate_review_state_sentence` each gain an `unplaced-task=*` arm: the spec has no task the gate can read, yet line N looks like one; a task is a checkbox list item under a heading named Tasks, and acceptance criteria belong under Requirements. The state carries the line's number and not its text, which is author-controlled and would need truncating inside a JSON reason.
  - `hooks/steering-digest.sh:96` drops its private copy of the section rule and calls `gate_open_tasks`.
  - `scripts/check-templates.py`'s live-spec scan asks the library for a spec's task lines (`sh -c '. hooks/gate-lib.sh; gate_tasks_text …'`) and reads those line numbers from the text it already holds; a reader that cannot be run is a failure, not zero lines. `TASK_PREFIX` accepts every marker the reader does. A Python copy of the rule kept in step by hand is what the issue's own "one parser per format" citation argues against.
  - Narrower, widening the two `grep`s and the `awk` start pattern only: each shape the next author or formatter produces is this issue again, because zero would still mean both things.
  - Wider, a gate that reads `Status: done` as finished whatever the Tasks section holds: it closes the residue named under Out of scope, and it is a second definition of "finished" that #93 shows the skills do not yet write consistently. Row 5's design pass (CAP-9) is where a spec's lifecycle becomes machine-read.
- After the first review, which found two ways the reader above still read a finished spec as nothing written, and two ways it misread an ordinary one:
  - **A reader that fails.** `gate_tasks_text` runs `awk` under `LC_ALL=C`, as the library's other `awk` calls do, so an invalid byte cannot abort it. `gate_spec_review_state` reads the reader's exit status, and non-zero is a new state, `tasks-unread=<status>`, with an arm in `check_spec_here` and in `gate_review_state_sentence`. `main` dropped the status too, but streamed, so the tasks before a bad byte still counted; this reader does its work at the end of input, so without the status one bad byte silenced every reader.
  - **Tasks inside a closed fence.** A task-shaped line inside a fence is unplaced unless the fence sits under Requirements and not under Tasks. `main` counted inside fences, so a spec whose tasks were pasted with the template's fence blocked there and was silent here. Counting inside fences again would bring back the fenced-example defect AC3 fixes; unplaced keeps both, because it is read only where no task is counted. A heading inside a fence is still not a heading, so a spec wrapped whole in a fence has no sections and blocks on its first checkbox.
  - **CRLF.** The reader drops one trailing carriage return from each line. Without that no fence line ending in CRLF closed, and every fenced block read as a fence left open.
  - **Line numbers in `scripts/check-templates.py`.** The scan reads the spec's bytes and splits on newlines alone, as `awk` does. Python's text mode turns a lone carriage return into a line break, so every line number after one named the wrong line. A reported line that is not task-shaped is a failure, as a reader that did not run is.
  - Measured on 2026-12-06 against the reader at `082f5fd`, by calling `gate_tasks_text` on text: a `\377` byte under `LC_ALL=en_US.UTF-8` gives `awk` exit 2 and no output; a Tasks section wholly inside a closed fence gives no output; a CRLF spec with a fence under Design gives `4 unplaced` for the fence line. In the locale these sessions inherit (`LC_CTYPE=C`) the invalid byte is read normally.
- Measured, 2026-12-06, on `main` at `0f9aea9`, the reader at `gate-lib.sh:839-856` beside a prototype of the one above (macOS `awk` 20200816, under `sh` and `dash`; each spec finished, total / open as the reader counts them):
  - The issue's rows: `### Phase 1` and `### Phase 2`, `*`, `+`, `1.`, tab indentation and `## Tasks` each read 0 / 0 on `main` and 1 or 2 / 0 in the prototype. `1)` and `## 4. Tasks` read the same way.
  - A fenced `# run the suite` before the tasks: 0 / 0 on `main`, silent. A fenced `- [ ]` example after a ticked task: 2 / 1 on `main`, open forever.
  - A fence left open before a ticked task reads 1 / 0 on `main`, because `main` counts inside fences. Skipping fences alone would turn that into 0 / 0, which is why an open fence is unplaced and not ignored.
  - This repository's 100 specs under `.specs/`: 99 read identically, one counts 7 tasks where `main` counts 6 (all ticked, verdict unchanged), and none holds an unplaced line, counted or not.
  - Measured again with the shipped `gate_tasks_text` at `ab2d675`, over the 101 specs the tree then held: 100 read identically, the same one differs in the same way, and none holds an unplaced line.
- Affected files: `hooks/gate-lib.sh`, `hooks/review-gate.sh`, `hooks/steering-digest.sh`, `scripts/check-templates.py`, `scripts/test-gates.sh`, and `assets/shipped-texts.json`, rebuilt in each commit that changes a hook (`CONTRIBUTING.md`). `assets/check-unreviewed-work.sh` is unchanged: it reads the sentence. The version bump is a step after the receipt.
- **Blast radius:**
  - Every finished, unreviewed spec in a shape AC1 names starts blocking, on its branch, in the scan and in CI. That is the fix. The scan includes branches merged by squash and not yet deleted only where their skip does not fire, as today.
  - Lines under a sub-heading of the Tasks section are now inside it. An unticked checkbox there keeps a spec open that `main` reads as finished, which is the author's own text read as written.
  - A draft with a checkbox outside both sections blocks where it was silent, naming the line. A spec whose Requirements heading is neither named so nor numbered `1.` is the likely case, and moving the line or naming the heading clears it.
  - A spec with tasks under `## タスク`, or any other heading that is neither named `Tasks` nor numbered `3.`, moves from silent to that block.
  - A project whose `review-gate.sh` predates 0.48.0 beside a newer `gate-lib.sh` has neither the new arm nor #176's default arm, and passes on the current branch; from 0.48.0 the default arm blocks and says to re-copy. Claude Code runs both from the plugin and `init` copies both together.
  - The `awk` program uses no interval expression and no POSIX character class, which `mawk` lacks. It has been run under BWK `awk` only: this machine has neither `mawk` nor `gawk`, and CI's workflow does not say which `awk` its runner resolves. A dialect that rejects the program blocks as `tasks-unread=` (AC10); it does not pass.
  - Every heading named `Tasks` opens a Tasks section, not only the first. A later `## 4. Tasks for a follow-up` holding an unticked box keeps a spec open that `main` read as finished, in the same way a sub-heading's box does.
  - A draft with a fenced checkbox example outside Requirements, and no task written yet, blocks naming the line (AC11). So does any spec wrapped whole in a code fence, finished or not, until the fence lines are removed.
  - A machine where `awk` cannot run blocks every spec the gates read, as `tasks-unread=`, where `main` passed them all.
  - `scripts/check-templates.py` now needs `sh` and `hooks/gate-lib.sh` beside it, in this repository and in its fixtures. It is not shipped.
- Why this cannot recur: zero no longer has two meanings wherever the spec shows a checkbox, so the next shape nobody listed blocks with a line number in place of passing. The digest and the template check lose their copies, so a later change to the rule cannot leave them behind. What stays open is named under Out of scope: a task list with no checkbox.
- Version: minor, the next free one when the receipt is written (0.49.0 today). The gates block where they passed.
- Mutation record: measured on 2026-12-06 on a mirror of the tree at `ab2d675`, one mutation at a time, against cases 11 to 13, 175 and 464 to 472. Unmutated, all pass. Case 464's JSON check and case 467's message check were added afterwards, and the fence mutation was run again with the second.
  - "a task is a hyphen after spaces": 464 and 465 red for star, plus, dot, paren and tab, and 470. The finished shapes still block, as `unplaced-task=`, so 464 is red on its message and 465 on a block where silence is wanted.
  - "the section closes at any heading": 464 and 465 red for subheadings, and 470.
  - "the section opens at `3.` only": 464 and 465 red for named and renumbered, and 466.
  - "an unticked task is a hyphen after spaces": 465 red for star, plus, dot, paren and tab, and 470.
  - "the heading numbered `3.` is read beside one named Tasks": 466 red on its finished half.
  - "a line inside a fence is read as any other line": 467 red on both halves, and 468 for its fence shape.
  - "a spec with no task counted is a draft": 468 red for all three shapes, silent in every reader.
  - "delete the `unplaced-task=*` arm in `check_spec_here`": 468 red on the branch's message; the default arm still blocks.
  - "delete the `unplaced-task=*` arm in `gate_review_state_sentence`": 468 red on the scan's and the CI check's message; the default sentence still blocks.
  - "a task-shaped line outside both sections is not unplaced", "a checkbox with no list marker is not unplaced" and "a fence still open at the end is ignored": 468 red for its heading, marker and fence shape respectively, each silent in every reader.
  - "Requirements is the heading numbered `1.` only": 469 red on its draft, which blocks.
  - "a checkbox under Requirements is unplaced": cases 11 and 12 red, and 468 and 469.
  - "an unplaced line is reported whatever was counted": 469 red on both of its stray-box halves, and 466 on its open half.
  - "the digest counts hyphens under `3.` itself": 470 red, "0 task(s) still open".
  - "the scan parses `- [ ]` under `## 3. Tasks` itself": 471 red on every accusing fixture, and 472.
  - "a reader that fails yields no task lines": 472 red, both fixtures exit 0.
  - "the unborn check accepts only `uncompared=`": 175 red on its second half, `{}` and exit 0.
- Mutation record, second round: measured on 2026-12-06 on a mirror of the tree at `95f895d`, against cases 11 to 13, 175 and 464 to 477. Unmutated, all pass. The nineteen mutations above were run again and each is red in the cases recorded for it, with one change: "a fence still open at the end is ignored" now leaves 468's fence shape blocking and red on its message, which names line 9, the fenced task, where line 8 is wanted. The nine below are new.
  - "the reader's exit status is not read": 473 red, silent in every reader.
  - "delete the `tasks-unread=*` arm in `check_spec_here`": 473 red on the branch's message; the default arm still blocks.
  - "delete the `tasks-unread=*` arm in `gate_review_state_sentence`": 473 red on the scan's and the CI check's message.
  - "the reader runs awk in the inherited locale": 474 red on its message, the block being `tasks-unread=` where the missing receipt is wanted. Red-capable where `awk` is BWK's, which aborts at the byte; this machine's is.
  - "a line inside a fence is never unplaced": 475 red on both accusing fixtures, silent in every reader.
  - "a fenced checkbox under Requirements is unplaced": 475 red on its control, which blocks.
  - "a trailing carriage return is part of the line": 476 red on both halves.
  - "the scan reads the spec in text mode": 477 red, the failure being the numbering guard's and not the deferred task on line 9.
  - "a line the reader names is judged whatever it holds": 477 red on its second half, exit 0 for a reader that names a heading.
- Measured after the fixes, at `95f895d`: the three reproductions under "After the first review" now give `7 done`, lines 8 and 9 unplaced, and `9 done`. Over the 101 specs, 100 still read identically and none holds an unplaced line, fenced lines included.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: cases for each shape in AC1 on the current branch, in the scan and in `check-unreviewed-work.sh`, with AC2's open-task controls and AC6's pair — red, then `gate_tasks_text`, the two counters over it and the rebuilt table — green (AC1, AC2, AC6)
- [x] T2: cases for a fenced `#` line before the tasks and a fenced `- [ ]` example after them — red, then fences in the reader — green (AC3)
- [x] T3: cases for the three unplaced shapes in all three readers, with AC5's drafts as controls — red, then the `unplaced-task=` state and its two arms — green (AC4, AC5)
- [x] T4: a digest case counting an open `*` task under a sub-heading, and a `check-templates.py` case for a deferred task in that shape — red, then both read through the library — green (AC7)
- [x] T5: the second half of case 175, a CLEAN receipt with no `reviewed_sha` on an unborn branch — green as written, red under "the unborn check accepts only `uncompared=`" (AC8)
- [x] T6: run each named mutation against its case and record the result under Design; every validator and `sh hooks/harness-checks.sh` green (AC9)
- [x] T7: a case with an `awk` on `PATH` that fails for the task reader alone, and a spec holding an invalid byte under a UTF-8 locale — red, then `LC_ALL=C`, the status read, the `tasks-unread=` state and its two arms — green (AC10)
- [x] T8: cases for a Tasks section inside a closed fence and for a spec wrapped whole in one, with a fenced checkbox under Requirements as the control — red, then fenced task-shaped lines reported as unplaced — green (AC11)
- [x] T9: cases for a CRLF spec in the gates and for a lone carriage return in `check-templates.py` — red, then the carriage-return strip and the byte-wise read — green (AC12, AC7)
- [x] T10: the mutations for T7 to T9 run and recorded under Design; the full suite under `sh` and `dash`, every validator and `sh hooks/harness-checks.sh` green (AC9)
