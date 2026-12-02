---
name: init
description: Set up this SDD harness in a project — detect the toolchain, interview for what cannot be inferred, and write .steering, .specs, .work_logs, a project-specific reviewer, and the hooks. Use once per project, or to migrate a project that already has parts of the harness.
---

# init — Install the harness into a project

Runs **inside** the target project. It interviews the repository first and the user second, because most of what varies is discoverable and asking about it wastes the one resource the user actually spends: attention.

Migration is the common case. **Treat a greenfield repo as the special case, not the default.**

## Step 1 — Detect, don't ask

Read before asking anything:

| Signal | Tells you |
| :-- | :-- |
| lockfiles, `package.json`, `pyproject.toml`, `pubspec.yaml`, `go.mod`, `Cargo.toml`, `Gemfile` | language and package manager |
| scripts/tasks in those files, CI workflow files | the real validator commands — the ones that already pass |
| existing test directories and naming | the test runner and where tests live |
| `git log --format=%s -50` | the commit convention actually in use, not the one in CONTRIBUTING |
| `.github/ISSUE_TEMPLATE/`, existing labels | the issue taxonomy already in use — adopt it rather than imposing one |
| `git remote -v`, existing PR templates | the tracker and default branch |
| existing `.claude/`, `.agents/`, `CLAUDE.md`, `GEMINI.md`, `AGENTS.md`, `.specs/` | what is already installed, which harness is active, and what you must not overwrite |
| a reviewer in `.claude/agents/` or `.agents/agents/` — the one `- Reviewer:` names, or any `<name>.md` with a `<name>/rules/` beside it — its `rules-lock.json`, and `<docs>/CONTRACT.md` | the rules this project compiled for itself, which step 3 keeps rather than replaces, and the Judgment ids its contract cites, which the installed rulebook must define |

**Detect the target harness before asking.** Check filesystem markers (`.claude/` or `CLAUDE.md` indicates Claude Code; `.agents/` or `GEMINI.md` indicates Antigravity; both indicates dual-target) and runtime environment signals (environment variables like `CLAUDE_CODE`, `ANTIGRAVITY`, or agent tool availability). If signals are unambiguous, proceed with the detected target harness(es) without asking.

**Run each candidate validator before adopting it.** A command copied from a README that fails on a clean checkout will make the quality gate block every turn from day one, and the user will disable the gate rather than debug it. If a validator fails on a clean tree, say so and ask whether to fix it, omit it, or record it as known-failing.

## Step 2 — Ask only what is left

If target harness signals are ambiguous or neither is detected, confirm target harness(es):
`Which harness(es) should this project configure? [1] Claude Code, [2] Antigravity, [3] Both`

At most five questions, highest consequence first, each with a recommended answer:

1. **What quality property does this project own?** Correctness, latency, safety, accessibility, cost — the one a defect would most damage. This anchors every severity in the reviewer, so it is the question worth spending the most on. There is no good default; ask.
2. **Is there a source of truth above this repo** — a design hub, an ADR set, a shared contract — and how are its documents referenced?
3. **Which validators are gating** (block a turn) versus advisory (report only)?
4. **Confirm the detected commit convention and branch naming.**
5. **Anything the reviewer must never flag** — a deliberate deviation it would otherwise read as a violation.

## Step 3 — Write

**Before writing `- Mode:`, `- Target:`, or `- Specs before bootstrap:` in `.steering/tech.md`, read [`references/document-modes.md`](./references/document-modes.md).** It defines the 10-of-13 minimum skill set vs the opt-in three, fresh-install `bootstrap`, pre-mode adoption (`- Specs before bootstrap:`), upgrade-only rules, and when to ask and record `- Target:`.

- **`.steering/product.md`** — what this project is, who uses it, what it deliberately is not, and a `- Owns: <quality property>` line the reviewer and the digest both read.
- **`.steering/tech.md`** — the stack, and the exact commands, with these machine-read lines:
  ```
  - Validators: <the gating commands, comma-separated>
  - Reviewer: <reviewer name>
  - Source globs: <git pathspecs for reviewable source, space separated, e.g. :(glob)**/*.ts :(glob)**/*.py>
  - Docs: <where inception documents live — `docs/` by default, or the path/URL of a shared documentation repo in a multi-repo product>
  - Mode: <bootstrap|minimum|full — which document set this project signed up for, or bootstrap until it has one>
  - Target: <minimum|full — the set the operator chose, read only while Mode is bootstrap; omit it if they have not chosen>
  - Specs before bootstrap: <the spec directories a project adopted with specs already had, comma-separated, read only while Mode is bootstrap; omit it on a project with no spec yet>
  - Validator budget: <whole seconds the quality gate gives the validators before it blocks, 1 to 590; omit it unless they need more than the default 170; step 4 measures the suite and writes it when they do>
  ```
  The gates parse these, so a project changes its enforcement by editing steering rather than by editing hooks. Two consequences worth stating, because both fail silently:

  - **Each value must stay on one physical line.** The gates read them with `sed ... | head -1`, so a wrapped value is truncated at the first newline and the rest is lost without complaint.
  - **`Source globs` is a git pathspec, and `:(glob)` earns its place.** The value is interpolated unquoted so that each glob reaches git as its own pathspec, and the gates disable pathname expansion across that split (#1, #254), so a bare `*.py` reaches git as written rather than being matched against the repository root by the shell. `:(glob)` is still the form to write: a plain pathspec's `*` matches `/` as well, so a bare glob is wider than it reads, where `:(glob)**/*.py` says exactly what it means.
- **`.steering/structure.md`** — where code belongs, and where tests mirror it.
- **The harness checks and CI workflows** — **before configuring harness checks or CI, read [`references/ci-and-checks.md`](./references/ci-and-checks.md).** It covers how `check-steering-anchors.sh`, `check-locks.py`, `check-document-set.py`, `check-document-cascade.py`, and `check-unreviewed-work.sh` run on Claude Code vs Antigravity, the `.gate-sdd/` CI checkout, and `GATE_SDD_HOOKS` / `GATE_SDD_PLUGIN_ROOT`.
- **`.specs/README.md`**, **`.specs/_archive/README.md`**, **`.work_logs/README.md`** — each stating its contract. Copy them from the plugin's `assets/directory-contracts/`, where each sits at its destination path with the leading dot dropped: `specs/README.md`, `specs/_archive/README.md`, `work_logs/README.md`. Copy rather than write: they state what the skills already assume — the status lifecycle and what the review gate reads in `.specs/`, the sweep that fills `_archive/`, append-only in `.work_logs/` — and a contract each install words for itself is one no two projects share. One that already exists is the project's, and the Rules below cover it.
- **`.github/ISSUE_TEMPLATE/` and the reviewer** — **before touching issue templates or installing, refreshing, or restoring the project reviewer, read [`references/reviewer-and-templates.md`](./references/reviewer-and-templates.md).** Copy the reviewer contract to `.claude/agents/_shared/reviewer-contract.md` for Claude Code and `.agents/agents/_shared/reviewer-contract.md` for Antigravity; the reference covers absorbing existing issue templates before copying, preserving project reviewers, `upgrade-install.py` contract/frontmatter refresh, lock re-pinning, and stripped-history recovery.
- **The hooks and version migrations** — **before configuring Antigravity or Claude Code hooks, running `upgrade-install.py`, or migrating a pre-0.23.0 or pre-0.41.0 install, read [`references/hooks-and-migrations.md`](./references/hooks-and-migrations.md).** It covers Antigravity's `upgrade-install.py` + `assets/shipped-texts.json` copy set and `.agents/hooks.json` groups/timeouts, Claude Code's plugin-run hooks and `.claude/settings.json` declaration, pre-0.23.0 hook migration, and `#340` `scripts/` guard migration.
- **`AGENTS.md`**, always canonical. Point to it with CLAUDE.md for Claude Code, GEMINI.md for Antigravity, or both for a dual-target project. **On Claude Code, `CLAUDE.md` imports it with a line reading `@AGENTS.md`**, not a sentence telling the agent to read it. Under Claude Code's default **Project instructions** setting, a `CLAUDE.md` turns off native `AGENTS.md` reading, and a prose pointer loads the file only if the model decides to open it, so a session starts without the project's canonical context and nothing says so (#239, `docs/verified.md`). The import works under every setting except `managed-only`. Where the project already has a `CLAUDE.md`, add the line to it and show the diff first; leave the rest of the file as it is. **On Antigravity, `GEMINI.md` is a symlink to `AGENTS.md`** (`ln -s AGENTS.md GEMINI.md`): Antigravity expands no `@AGENTS.md` import, follows no prose pointer, and reads no project `AGENTS.md` on its own, while a symlinked `GEMINI.md` loads (#239, `docs/verified.md`). Where the project already has a `GEMINI.md` of its own, show the diff of moving its content into `AGENTS.md` and get agreement before the symlink replaces it; replacing it without that discards the project's rules.

**Populate every file. Never leave a `TODO` in a steering file.** An unpopulated steering file is worse than none: it teaches the agent that steering files are noise, and that lesson generalises to the ones you did fill in.

## Step 4 — Prove it works before declaring success

Do not report completion on files written. **Before declaring success, read [`references/verification.md`](./references/verification.md) and run all five verification checks in order:** time the validators and harness checks to size `- Validator budget:`, compare bare validator names against the minimal hook `PATH`, arm the quality gate on a green tree, confirm the review gate exits silently and a trivial lint violation blocks, verify the reviewer is spawnable (advising restart before the first `implement` if not), and report everything verified plus any `PATH` warnings.

## Rules

- **Never overwrite, rename or move an existing `.steering/`, `.specs/`, `.work_logs/`, `AGENTS.md` or `.github/ISSUE_TEMPLATE/` file without showing a diff and getting agreement.** Merge into what is there, or absorb it into the canonical name where step 3 says so — but never without the diff first. The verb matters as much as the list: `.github/ISSUE_TEMPLATE/` is here because step 3 now *renames* a file the project owns, and a rule that said only "overwrite" would not have reached it.
- The directory names `.specs/`, `.steering/`, and `.work_logs/` are fixed. They are not configurable, because every skill body references them literally, and that is precisely what lets one copy of a skill serve every project without templating.
- If the project already has a harness from an earlier version, upgrade it rather than reinstalling: an Antigravity install (`.agents/agents/<name>.md` frontmatter included) and the reviewer contract on either harness through `upgrade-install.py` as the hooks bullet says; on Claude Code otherwise through the migrations above.
- **A project that already carries a `- Mode:` line is an upgrade, never a fresh install.** Read the line first and offer to move it up, never down: `bootstrap` to `minimum` or `full` once the inception documents exist, `minimum` to `full` by running the three opt-in skills — and change nothing else. Re-running the scaffold over a project that already chose would recreate documents its author deliberately declined, which is the failure the mode was recorded to prevent.
- **A project with no `- Mode:` line, specs on disk and the inception documents not all written is an adoption** — neither a fresh install, which has no spec, nor an upgrade of a mode it never declared. Step 3 routes it, and the line it writes names only the specs already there.
- **Stop before adding configuration for its own sake.** If you find yourself designing a file that describes how to describe a language, the harness has drifted from its purpose: three concrete reviewers people copy beat one abstraction people configure.
