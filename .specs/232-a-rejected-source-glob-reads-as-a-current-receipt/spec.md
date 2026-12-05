# Spec: a `- Source globs:` value git rejects makes a stale receipt read as current
- Slug: 232-a-rejected-source-glob-reads-as-a-current-receipt   Issue: 232, with #176   Type: bug   Status: done
- Author: m0m0i   Date: 2026-12-05

## 1. Requirements (WHAT / WHY)
- Reproduction:
  - #232's body: a spec branch whose `.steering/tech.md` reads `- Source globs: :(globs)src/**/*.txt`, every task ticked, a CLEAN receipt at commit A, and a commit B on top that changes `src/main.txt`. Run `sh hooks/review-gate.sh` on the branch, then from another branch, then `sh assets/check-unreviewed-work.sh` against it.
  - #176's triage comment: with `gate_spec_review_state` made to print a state no arm names, run `sh hooks/review-gate.sh` on the spec branch.
- Expected: a block in every reader. A receipt that could not be compared with the code in front of it is not a current receipt, which `gate_spec_review_state` already says of a `reviewed_sha` it cannot resolve; and a state the gate does not recognise is an answer it could not read, under `- Owns: gates never fail open`.
- Actual: `{}` and exit 0 in all three readers for #232. For #176, `{}` and exit 0 on the spec branch, while the scan blocks on the same state from another branch.
- Impact: #232 is reached by any project whose `- Source globs:` value git rejects, with nothing damaged; the line is consumer-authored and no check judges whether git accepts it. Every finished spec whose receipt is behind its tip then reads as reviewed, at turn end, in the scan and in CI, so source changed after the review ships unreviewed. #176 is latent: every state has an arm today, and it becomes live with the first state added without one, which #232's fix is.
- **Root cause:** `gate_spec_review_state` runs the staleness diff with git's stderr discarded and reads only whether stdout is empty. A git that refuses the pathspec exits 128 having printed nothing, so "git could not compare" and "git compared, and no reviewable source moved" are one value, and the function returns the empty state that means reviewed and current. #182 fixed this shape one function down in `gate_work_reached_base` (case 140) and #297 fixed the quality gate's copy (case 244); the staleness diff was left. Separately, `check_current_branch` reads the state through a `case` with an arm per known state and no default, so a state it does not name falls through to `gate_pass`, while `gate_review_state_sentence`, which the scan and CI read, has a default arm that blocks.
- Acceptance criteria:
  - [ ] **AC1:** WHEN a finished spec carries a CLEAN receipt whose `reviewed_sha` resolves and is not the tip, and git fails to compare reviewable source between the two — #232's reproduction — THE SYSTEM SHALL block the turn on that branch, on both blocking channels, with a message that says the review could not be compared with the code here, names the `- Source globs:` line in `.steering/tech.md`, and carries git's own reason.
  - [ ] **AC2:** WHEN the same spec is read from another branch by the scan, or by `assets/check-unreviewed-work.sh`, THE SYSTEM SHALL block, respectively fail, naming the branch and saying the same thing in the third person.
  - [ ] **AC3:** WHEN the comparison succeeds and no reviewable source moved since the receipt — the same fixture with `:(glob)src/**/*.txt` and a documentation-only commit after the receipt — THE SYSTEM SHALL stay silent in all three readers, as today.
  - [ ] **AC4:** WHEN the branch is unborn and its receipt names another branch's commit (case 175) THE SYSTEM SHALL block with the message it gives today, unchanged.
  - [ ] **AC5:** WHEN `gate_spec_review_state` returns a state `check_current_branch` has no arm for THE SYSTEM SHALL block the turn on that branch, naming the state, so the current-branch reader and the scan agree on an answer neither recognises (#176).
  - [ ] **AC6:** the regression cases for AC1, AC2 and AC5 fail before the fix and pass after, each is red under a named mutation of the line it pins, and every validator on `.steering/tech.md`'s `- Validators:` line and `sh hooks/harness-checks.sh` exit 0.
- Out of scope:
  - `hooks/quality-gate.sh`'s half of #232, widened in the issue's 2026-10-15 comment: shipped with #297, pinned by case 244.
  - #178, `git for-each-ref` read by emptiness in `review-gate.sh`: the same shape, placed in backlog row 7.
  - Judging ahead of time whether git accepts a `- Source globs:` value, in `assets/check-steering-anchors.sh`. That is the question #303 and #122 put to the same check, later in this backlog row; this fix makes the gates fail closed whether or not that check ever names the typo first.

### Clarifications
None needed — requirements were unambiguous. 2026-12-05. The one choice the sources leave open is how a failed comparison is reported, and it is a design call: #232's 2026-10-15 comment rules out reusing `unresolved-sha=` and allows either #176's default arm or an arm of the state's own. Design takes the second and says why.

## 2. Design (HOW)
- Fix approach, and why this rather than the narrower or wider fix:
  - `gate_spec_review_state` keeps the staleness diff's exit status. Non-zero prints a new state, `uncompared=<sha> <git's reason>`, the reason being the first line git writes to stderr, read by running the same command again on the failure path only. Zero with nothing printed stays the empty state.
  - `gate_review_state_sentence` and `check_current_branch` each gain an `uncompared=*` arm. Both say the comparison could not be made, name the `- Source globs:` line as the usual cause, and carry git's reason; the second-person one says to correct the line, and that the receipt stands if no source moved.
  - `check_current_branch` gains a `*)` arm that blocks and names the state (#176).
  - The unborn check in `check_current_branch` accepts `uncompared=*` beside the empty state. On an unborn branch the diff has no tip to compare against, which the function now reports where it used to hide it (AC4).
  - Narrower, reusing `unresolved-sha=`: its message blames the receipt and asks for a new review, which changes nothing about the line git rejects. Narrower still, leaving the new state to #176's default arm: that arm's remedy is for a library and a gate from different versions.
  - Wider, refusing the line before any gate reads it: out of scope above.
- Affected files: `hooks/gate-lib.sh`, `hooks/review-gate.sh`, `scripts/test-gates.sh`, and `assets/shipped-texts.json`, rebuilt in each commit that changes a hook (`CONTRIBUTING.md`). `assets/check-unreviewed-work.sh` is unchanged: it reads the sentence. The version bump is a step after the receipt.
- **Blast radius:**
  - All three readers of the state. Under a line git rejects, every finished spec whose receipt is behind its tip now blocks: the current branch at turn end, each such branch in the scan, and the pull request in CI. The scan includes squash-merged branches not yet deleted, whose skip case 140 already leaves unfired under the same line. Correcting the one line clears all of them.
  - The scan's and CI's closing paragraphs still say to run the reviewer and write a receipt, and for this state that advice clears nothing. Both read the receipt from the branch's tree, where a committed receipt cannot name the commit that holds it, so the diff always runs. The per-branch sentence is what names the line; making the closing paragraphs depend on the state is not done here.
  - Any other reason git fails this diff takes the same state: a pathspec outside the repository (measured, exit 128), or an object git cannot get. The message carries git's reason, so it does not claim the line is at fault.
  - A project whose `review-gate.sh` is older than its `gate-lib.sh` has no arm for the new state and passes on the current branch, which is #176 in an installed copy. Claude Code runs both from the plugin, and `init` copies both together on Antigravity, so it takes a hand-mixed install.
- Why this cannot recur: case 462 is red under "discard the diff's status", so this line cannot return to reading emptiness. The default arm makes the next state added without an arm block, so #176's shape is closed for every later state, not only this one. What stays open is the class: `rg_refs` in `review-gate.sh` is still read by emptiness (#178).
- Version: minor, the next free one when the receipt is written (0.47.0, or 0.48.0 if #368's pull request merges first). The gates block in a state where they passed, which is behaviour, not prose.
- Mutation record: measured on 2026-12-05 on a copy of `hooks/` at `07ea7a0`, one mutation at a time, against cases 175 and 461 to 463. Unmutated, all four pass.
  - "discard the diff's status in `gate_spec_review_state`": 462 and 463 red, `{}` and exit 0.
  - "delete the `uncompared=*` arm in `check_current_branch`": 462 red on its two message halves; the default arm still blocks.
  - "delete the `uncompared=*` arm in `gate_review_state_sentence`": 463 red on its two message halves; the default sentence still blocks.
  - "delete the `*)` arm in `check_current_branch`": 461 red, `{}` and exit 0.
  - "the unborn check accepts only the empty state": 175 red on its message; the block it gives is the `uncompared=` one.
  - Unpinned: the empty-state half of the unborn check. Narrowed to `uncompared=*` alone, the suite stays green, because case 175's receipt names a commit and so arrives as `uncompared=`. The state that half answers is a CLEAN receipt with no `reviewed_sha` on an unborn branch, and no case builds it.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: case 461, a state no arm names blocks on the current branch — red, then the `*)` arm in `check_current_branch` and the rebuilt table — green (AC5)
- [x] T2: cases 462 and 463, the rejected-glob pair on the current branch, in the scan and in `check-unreviewed-work.sh` — red, then the status read, the `uncompared=` state, its two arms, the unborn condition and the rebuilt table — green (AC1–AC4)
- [x] T3: run each named mutation against its case and record the result under Design; every validator and `sh hooks/harness-checks.sh` green (AC6)
