# ADR-14: The suite is a runner over a library and one file per subject
- Status: accepted; supersedes the single-file decision of 2026-08-24 (`.work_logs/2026-08-24.md`, #16)
- Date: 2026-12-21; #383

## Context
On 2026-08-24 the lock guard's cases went into `scripts/test-gates.sh` and not into a second suite, because a second suite "costs a CI step, an entry in the validator lists in two files, and a second place to look". The suite's header carried that sentence from then on, and every guard and gate since has put its cases in the one file.

By 2026-12-21 the file held 18,840 lines and 550 cases, and a whole run took about six minutes in one shell, against a `- Validator budget:` raised from 336 s to 480 s on 2026-11-20. A run past the budget blocks every source-changing turn in this repository. The time is flat across cases, so no case is worth making faster; running files side by side is the lever, and that needs files. The maintainer decided on 2026-11-13 that the split goes ahead (backlog row 3).

## Decision
`scripts/test-gates.sh` stays at its path and becomes the runner. The cases are in `scripts/test-gates/`, one file per subject, with the helpers every subject uses in `lib.sh`. The runner lists the files by name, in the order they run, and sources each in one shell.

The move was made by commit `73cd0be` without editing a case, a helper, a comment or a heredoc: the 47 files it made, in the runner's order, concatenate to lines 20 to 18,839 of the file as it was at `98545e7`, and a whole run printed the same output before and after under macOS `sh` and under `dash` (#383's spec holds the comparison). The last line each file now ends with, and `runner.sh`, came after it.

Of the three costs the 2026-08-24 decision named, two do not come back. There is still one CI step and one entry on the `- Validators:` line, because the entry point did not move. The third is paid: there is a directory to look in where there was a file.

- **The order is the runner's list, and a file's name carries no number.** A file that is missing can only be reported against a list. With the order in the names, a deleted file is fewer cases and a passing count.
- **A file's name is its subject and never the basename of the script it tests,** so a search for `quality-gate.sh` finds one file.
- **Each file ends with the line `suite_file_ran <name>`.** Under macOS `sh` a sourced file with a syntax error is skipped from the error on and the shell goes on. Under both shells a `return` outside a function ends a sourced file without a word, and a `break` or a `continue` outside a loop of the file's own acts on the runner's loop, so the rest of the file, or every file after it, is not run. The line is how the runner knows a file ran to its end.

## Consequences
- A run that reaches fewer cases than the suite holds does not reach its count. Before the first case the runner stops on a name that is not a file it can read, on a file that does not end with its own last line, and on a `*.sh` file directly in the directory that is not on the list. Before it sources the next file, and after the last, it stops if the last line of the file before did not run; that check is never after the file inside the loop, where a `break` or a `continue` from the file would skip it. Each stop is one line on stderr that names the file and a non-zero exit, and each has a case in `scripts/test-gates/runner.sh`.
- A new subject is a new file, a name on the runner's list and a last line. A `*.sh` file directly in the directory without one of the three stops the run by name before any case, so none can be forgotten quietly. A file in a directory below it, or one not named `*.sh`, is neither run nor reported.
- `git blame` on a file under `scripts/test-gates/` stops at `73cd0be` for most lines: `git blame -C` followed a moved line back in 9 of the 47 files when this was measured. A line's history before the move is `git blame 73cd0be^ -- scripts/test-gates.sh`, or `git log -S'<text of the line>'`.
- The cases still run in one shell and share its variables and helpers, so the run is no faster and a file cannot yet run alone. #385 and #386 change that; this decision is what they need.
- A branch cut before the move that adds a case to `scripts/test-gates.sh` conflicts when it merges, and moves the case to a subject file by hand.
- Added 2026-12-28, #384: the runner names the suite's Python files too, `scripts/test-gates/<name>.py` for each name on a second list, where a Python body of more than 40 lines lives. Before the first case it stops on a name that is not a file it can read, and on a `*.py` file directly in the directory that is not on that list. A Python file is not sourced, so it has no last line and is not among the files a case reads as the suite's text. So the sentence above, that a file not named `*.sh` is neither run nor reported, now holds for every name but `*.py`.

## Alternatives considered
- **Keep one file.** Rejected by the maintainer's decision of 2026-11-13: one file is one process, and the budget is what the suite's length keeps raising.
- **A second suite beside the first.** The 2026-08-24 costs in full: a second CI step and a second entry in every list of validators.
- **Number the file names and run them by glob.** No list to check a missing file against.
- **Check each file's syntax before the run, with no last line.** It keeps every file byte for byte the old text, and it misses a `return` outside a function. The maintainer chose the last line.
