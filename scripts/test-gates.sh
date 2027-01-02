#!/bin/sh
# test-gates.sh — deterministic tests for the gates and guards.
#
# The claim this repo makes is that its review gate is enforced rather than
# advisory. That claim is testable without a model and without cost, so it is
# tested here rather than asserted in a README.
#
# Builds throwaway git repositories, drives review-gate.sh and quality-gate.sh
# through every path, and asserts on exit code and on BOTH blocking channels.
#
# It also covers assets/check-locks.py. That is a guard rather than a gate — it fails a
# build instead of ending a turn — but it shares the property the gates are tested for:
# it can exit 0 having verified nothing, which is indistinguishable from working.
#
# This file is the runner. The cases are in scripts/test-gates/, one file to a subject, behind
# this one entry point: one CI step and one validator (#383, ADR-14).
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# Where this suite's text is: this file runs scripts/test-gates/<name>.sh for each name below, in
# this order, in one shell. A file is on this list or the run stops, and each ends with the line
# `suite_file_ran <name>` (#383).
SUITE_DIR="$ROOT/scripts/test-gates"
SUITE_NAMES='
lib
review-gate-first-cases
review-gate-repository-wide
review-gate-unavailable-object
unreviewed-work
task-reader
quality-gate-basics
quality-gate-source-changed
quality-gate-committed-work
gates-shared-library
gate-block-exit-codes
gate-block-json
harness-variable
block-addressee
plugin-gates
deadline-bounds
bounded-child
quality-gate-deadline
review-gate-deadline
locks
locks-contract
steering-anchors
assets-find-the-library
assets-validator-budget
assets-gate-switched-off
receipt-schema
templates
steering-digest-flow
markdown-fences
templates-live-specs
skill-contracts
document-set
reviewers-contract-path
contract-path
readme-claims
antigravity-hook-commands
hooks-from-a-subdirectory
antigravity-steering-digest
manifests
leakage
gh-guard
version-bump
release-packaging
reviewer-allow-list
quality-gate-validator-not-found
fixtures
run-ending
runner
'
# The Python the suite keeps in files of its own, one name to a line: scripts/test-gates/<name>.py.
# A body of more than 40 lines is a file; a shorter one is a heredoc beside the case that runs it (#384).
SUITE_PY='
gh-guard-harness
hooks-file-rerender
antigravity-reviewer-frontmatter
'
# A run that reaches fewer cases than the suite holds must not reach its count (#383). Before the
# first case: every name is a file that can be read, a *.sh one ends with its own last line, and
# every *.sh and *.py directly beside them is named. Then, of every file sourced: its last line ran. A syntax
# error under macOS sh, a `return` outside a function, and a `break` or a `continue` outside a loop
# of the file's own each skip that line without a word. The last two act on the loop that sources
# the file, so `suite_whole` is called at the top of each turn of that loop and after it, and never
# after the file inside it.
suite_stop() { printf 'test-gates: scripts/test-gates/%s %s\n' "$1" "$2" >&2; exit 1; }
suite_ran=""; suite_due=""; suite_at=""   # the names whose last line ran; the names sourced; the one sourced last
suite_file_ran() { suite_ran="$suite_ran $1"; }
suite_whole() { [ "$suite_ran" = "$suite_due" ] || suite_stop "$suite_at.sh" "did not run to its last line. The suite stops here."; }
# The files that hold this suite's text, one to a line, for the cases that read it (#381).
SUITE_FILES="$ROOT/scripts/test-gates.sh"
for suite_name in $SUITE_NAMES; do
  suite_file="$SUITE_DIR/$suite_name.sh"
  [ -f "$suite_file" ] && [ -r "$suite_file" ] || suite_stop "$suite_name.sh" "is named by the runner and is not a file it can read. No case ran."
  [ "$(tail -n 1 "$suite_file")" = "suite_file_ran $suite_name" ] || suite_stop "$suite_name.sh" "does not end with its last line, suite_file_ran $suite_name. No case ran."
  SUITE_FILES="$SUITE_FILES
$suite_file"
done
suite_py=""
for suite_name in $SUITE_PY; do
  suite_file="$SUITE_DIR/$suite_name.py"
  [ -f "$suite_file" ] && [ -r "$suite_file" ] || suite_stop "$suite_name.py" "is named by the runner and is not a file it can read. No case ran."
  suite_py="$suite_py
$suite_file"
done
for suite_file in "$SUITE_DIR"/*.sh "$SUITE_DIR"/*.py; do
  case "
$SUITE_FILES$suite_py
" in
    *"
$suite_file
"*) ;;
    *) suite_stop "${suite_file##*/}" "is not named by the runner. No case ran." ;;
  esac
done

for suite_name in $SUITE_NAMES; do
  suite_whole
  suite_due="$suite_due $suite_name"; suite_at=$suite_name
  . "$SUITE_DIR/$suite_name.sh"
done
suite_whole
suite_finish
