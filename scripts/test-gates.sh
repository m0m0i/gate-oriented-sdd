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
# it can exit 0 having verified nothing, which is indistinguishable from working. A
# second suite was considered and rejected; one file, one CI step, one place to look.
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# Where this suite's text is: this file runs scripts/test-gates/<name>.sh for each name below,
# in this order, in one shell (#383).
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
'
# The files that hold this suite's text, one to a line, for the cases that read it (#381).
SUITE_FILES="$ROOT/scripts/test-gates.sh"
for suite_name in $SUITE_NAMES; do
  SUITE_FILES="$SUITE_FILES
$SUITE_DIR/$suite_name.sh"
done

for suite_name in $SUITE_NAMES; do
  . "$SUITE_DIR/$suite_name.sh"
done
suite_finish
