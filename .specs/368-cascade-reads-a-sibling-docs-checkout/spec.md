# Spec: check-document-cascade cannot verify a `- Docs:` path that names a sibling checkout
- Slug: 368-cascade-reads-a-sibling-docs-checkout   Issue: 368   Type: bug   Status: done
- Author: m0m0i   Date: 2026-12-05

## 1. Requirements (WHAT / WHY)
- Reproduction: #368's body, steps 1–3: a documentation repository `docs/` with `PRD.md`, `DESIGN.md` and `BACKLOG.md` reconciled against the PRD's commit, and a project `app/` beside it whose `.steering/tech.md` reads `- Docs: ../docs` and `- Mode: minimum`; run `check-document-cascade.py` from `app/`.
- Expected: the check passes, because `init` offers a path to a shared documentation repository as one of the two forms of `- Docs:`, and the six document skills say the line points there in a multi-repo product.
- Actual: `git status failed on ../docs/PRD.md: fatal: ... is outside repository`, exit 1, before any reconciliation line is read. `check-document-set.py` passes on the same tree.
- Impact: every multi-repo project that points `- Docs:` at a local sibling checkout and declares `minimum` or `full` is red at every turn end, since the harness checks run first in the quality gate. The only passing forms are `bootstrap` or a URL, which turns both document checks off. Observed on a four-repository product on gate-sdd 0.43.0 and 0.46.0.
- **Root cause:** both `git` calls run in the project's repository (the process cwd) with `<docs>/PRD.md` as the pathspec. A pathspec must lie inside the repository git is run in, and a sibling checkout's PRD lies in another one, so git refuses it. The check assumed the documents always live in the project's own repository, which the default `docs/` makes true and the multi-repo form does not.
- Acceptance criteria:
  - [x] **AC1:** WHEN `- Docs:` names a local directory that is, or lies inside, a git repository other than the project's — #368's sibling layout, or a `docs/` that is a git submodule of the project — THE SYSTEM SHALL read the PRD's latest commit and working-tree status from the repository that holds `<docs>/PRD.md`, and pass when the downstream documents are reconciled against that commit and fail, naming the document and both SHAs, when one is stale.
  - [x] **AC2:** WHEN `- Docs:` names a directory inside the project's own repository (the default `docs/`, or a subdirectory such as `product/docs/`) THE SYSTEM SHALL resolve the same commit it resolves today, so every existing cascade case in `scripts/test-gates.sh` still passes unchanged.
  - [x] **AC3:** WHEN `- Docs:` names a directory that exists but lies in no git repository THE SYSTEM SHALL fail, and the message SHALL name `<docs>/PRD.md` and carry git's reason.
  - [x] **AC4:** WHEN the sibling repository's `PRD.md` has uncommitted changes THE SYSTEM SHALL fail closed as it does for an in-repo PRD.
  - [x] **AC5:** `skills/init/references/ci-and-checks.md` says the PRD's commit is read from the repository that holds `<docs>`, and that a project whose `- Docs:` names a sibling checkout must check that repository out at the same relative path in CI, with full history, for the cascade check to run there; a `docs/` submodule needs the submodule checked out, with its full history, likewise.
  - [x] **AC6:** the regression cases for AC1, AC3 and AC4 fail before the fix and pass after; every validator on `.steering/tech.md`'s `- Validators:` line and `sh hooks/harness-checks.sh` exit 0.
- Out of scope:
  - Reporting a sibling checkout as not applicable, the way a URL is. #368 leaves that open; verifying it is the stronger answer, and the one the brief for this fix asked for.
  - #308 (shallow clones) and #338 (squash- and rebase-merged PRD changes). Both stay open against the same `git log` call; after this fix they apply to whichever repository holds the PRD, which for a sibling checkout is the documentation repository.
  - `check-document-set.py`, `assets/check-locks.py` and `scripts/check-backlog-tracker.py`: they read files under `<docs>` and run no git, so a sibling path already works for them (#368's run shows `check-document-set.py` passing). Nothing to change.

### Clarifications
None asked. #368's one open design question — verify a sibling checkout, or report it as not applicable — is answered by the brief that started this work (verify it, with `git -C <docs>`), and by `init` offering the path form as a supported value of the line. The version size is proposed under Design.

- 2026-12-05 — Amended before review: `docs/BACKLOG.md` row 4 says #368 "is decided with #338, not after it", because a history-free reconciliation stamp would remove #368 too, while a fix that reads history must run git in the repository holding `<docs>`. This fix takes the second branch now, ahead of #338, because a consumer's switch to `minimum` waits on it. It does not foreclose the first: if #338 settles on a stamp that needs no history, both `git` calls go and this fix goes with them. Row 4 also names a `docs/` git submodule as the same defect, so AC1 widens to it, with a test.
- 2026-12-05 — The maintainer accepted taking #368 ahead of #338 with `git -C <docs>` ("Yes, keep git -C"), settling the order row 4 had reserved.
- 2026-12-05 — Amended after review, on a peer session's reading of the owner's comment on #368: AC5 widens to the submodule layout. AC3 keeps git's own reason rather than a separate `git -C <docs> rev-parse --show-toplevel` probe, deliberately: `git status` fails first in that case with "not a git repository", and the message already names `<docs>/PRD.md`, so a third call adds no information.

## 2. Design (HOW)
- Fix approach, and why this rather than the narrower or wider fix: run both calls as `git -C <docs> status --porcelain -- PRD.md` and `git -C <docs> log -n 1 --format=%H -- PRD.md`. `-C` makes git discover the repository from `<docs>` itself, so the commit comes from the repository that owns the file, whether that is the project (`docs/`, `product/docs/`) or a sibling; a pathspec relative to `-C`'s directory resolves the same file in both. A directory in no repository fails with git's own "not a git repository" reason, which the existing message carries. Narrower — special-casing a path that starts with `..` — misses an absolute path and a sibling reached through a symlink. Wider — reporting sibling checkouts as not applicable in `harness-checks.sh` — leaves a project that wants its documents verified no way to have it, which is #368's complaint.
- Affected files: `assets/check-document-cascade.py`, `scripts/test-gates.sh` (cascade section), `skills/init/references/ci-and-checks.md`, and the version bump after the receipt.
- **Blast radius:** the check runs from `hooks/harness-checks.sh` on Claude Code and from the copied `.agents/hooks/` on Antigravity; both invoke it from the project root, which is unchanged. Messages keep naming `<docs>/PRD.md` as today. No other script runs git against `<docs>`.
- Why this cannot recur: the sibling-layout case in `scripts/test-gates.sh` builds two repositories side by side, so any return to a cwd-relative pathspec fails it.
- Version: minor, 0.46.0 → 0.47.0 — a `- Docs:` form that had no passing state under `minimum` or `full` becomes a verified one, which is a capability rather than prose (precedent: #309's adopted `bootstrap` was a minor). A step after the receipt.

## 3. Tasks (TDD-ordered)
> One task is one complete Red-Green-Refactor cycle, so one green commit. No task is sequenced after the review.
- [x] T1: regression cases in `scripts/test-gates.sh` — sibling layout passing and stale, a docs directory in no repository, a dirty sibling PRD, and an in-repo subdirectory — run red, then `git -C <docs>` in `assets/check-document-cascade.py` — green (AC1–AC4, AC6)
- [x] T2: `skills/init/references/ci-and-checks.md` names where the commit is read and what CI needs for a sibling checkout; every validator green (AC5, AC6)
