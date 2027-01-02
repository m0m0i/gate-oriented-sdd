# gate-oriented-sdd

[![gate-sdd](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fm0m0i%2Fgate-oriented-sdd%2Fmain%2Fplugin.json&query=%24.version&prefix=v&label=gate-sdd&color=blue)](./plugin.json)

*[日本語はこちら →](./README.ja.md)*

**Spec-driven development where the review gate is enforced by a hook, not requested by prose.**

One plugin directory, installing into both [Claude Code](https://claude.com/claude-code) and [Google Antigravity](https://antigravity.google/).

---

## The problem this solves

Most spec-driven setups are a folder convention plus instructions asking the model to follow them. That works until it doesn't. Instructions are advisory: late in a long session, on a task that is nearly finished, a model can simply not run the review step — and nothing notices, because the thing that was supposed to notice was also an instruction.

The result is a process that reports compliance it did not achieve. Which is worse than no process, because you stop checking.

## The idea

Sort every rule by **how much it can be talked out of**, and put it at the layer that matches.

| Layer | Mechanism | Can it be skipped? |
| :-- | :-- | :-- |
| **Process** | skills — `spec`, `clarify`, `implement`, `worklog`, `archive` | Yes. It is guidance, and that is appropriate. |
| **Judgment** | a read-only reviewer subagent with a hash-pinned rulebook | It can be skipped — so a receipt records whether it ran. |
| **Determinism** | `Stop` hook: format, lint, types, and receipt freshness — and, for the last of those, a pull-request check the hook's own weaknesses do not reach | **No.** |

The bottom row is the only one that is a guarantee, and it takes two places to be one. The `Stop` hook is the fast local half; a check on the pull request is the half with no working tree to step out of. Until #26 there was only the hook, and it asked whether you were *standing on* a finished spec branch rather than whether the repository *held* one — so `git checkout main` turned the only enforced rule off and left no trace. The design work is deciding what earns a place in this row — and keeping that list short enough that the gate stays welcome.

### Two things worth stealing even if you don't use this

**The rulebook lives inside the reviewer's directory.** A reviewer's rules sit in `<reviewer>/rules/` beside the reviewer — `reviewers/<reviewer>/rules/` in this plugin, `.claude/agents/<reviewer>/rules/` or `.agents/agents/<reviewer>/rules/` once `init` has installed it — not in `AGENTS.md` (or `CLAUDE.md` / `GEMINI.md`) and not in session context. A normal session never loads them; only the reviewer does, and only the files the diff calls for.

That is measurable rather than asserted. On 0.49.0, `claude plugin details gate-sdd` reports **~740 tokens always-on** for the entire harness — thirteen skills, and no agents ([`docs/verified.md`](./docs/verified.md) holds the run). The three reviewers, their rulebooks and the reviewer contract are several thousand tokens more, and contribute **zero** to that figure, because the plugin registers none of them: they are files `init` copies into a project. There, the one reviewer the project installed adds its description alone, and its rulebook is read only when it reviews.

The seven inception skills account for ~410 of that always-on total while firing perhaps once per project — a real cost against the same principle this section argues. It is small enough to accept today; if the inception set grows, it should split into a second plugin rather than quietly inflate every session. Reference material you pay for on every turn is reference material you will eventually delete.

**The rulebook is pinned, and pinned honestly.** `rules-lock.json` distinguishes **vendored** files — upstream text reproduced byte-for-byte, whose hash must match upstream — from **derived** files, which are rules written here that cite first-party sources. Upstream moving does not make a derived rule wrong; it makes it *unverified*, which is a different problem with a different fix. Hashing live documentation HTML was tried and rejected: it changes for navigation edits, and an alarm that fires for non-reasons gets switched off.

### Why the gate is narrow

A gate that fires on ordinary turns gets disabled, and a disabled gate protects nothing. So `review-gate.sh` is silent unless this repository holds a branch whose spec has every task ticked and no fresh clean review. It skips merged branches, mid-implementation turns, and the documentation commits that legitimately land *after* a review. What it does not skip is a branch you are not standing on: narrow is a property of the condition, not of where HEAD happens to point, and the difference is what #26 was. `quality-gate.sh` is the other half. The only commands it carries are the harness checks — `check-steering-anchors.sh`, `check-locks.py`, `check-document-set.py` and `check-document-cascade.py`, which check the harness's own files — and it runs them first, through `harness-checks.sh` from the tree the gate itself came from (#340); after them it runs the `- Validators:` line from `.steering/tech.md`, so what else it enforces is a property of the project rather than of the hook. It runs them whenever the source matching `- Source globs:` has changed since the validators last passed, committed or not, and skips a turn that changed none of it — except after a failed run, when every turn end runs them until one passes. The pass is remembered per worktree under the git directory (`gate-sdd/quality-pass`), so a fresh clone or worktree runs once. **Both gates keep a deadline of their own** (#304), because neither harness turns a `Stop` hook it timed out into a block: each runs its check under a watchdog and, at a budget no later than 10 s before the shortest hook `timeout` it can see, blocks, naming what it did not finish. A run cut off that way records no pass. The quality gate's budget is 170 s, or what `- Validator budget:` in `.steering/tech.md` says, up to 590; the review gate's is 110 s. `init` times the validators when it runs them before arming the gate, and writes that line, at twice the measured time, when the suite takes more than 85 s. A file outside the globs that a validator reads is not re-checked until source changes; CI, which always runs the line, is the backstop. The gates' and guards' behaviours are [tested deterministically](./scripts/test-gates/) with no model in the loop.

## The flow

**Inception — once per project:**

```
northstar ──▶ prd ──▶ design-doc ──▶ roadmap ──▶ backlog ──▶ sprint
   metric      capabilities  architecture   demos     ordered,    1 item :
                                                      coarse      N issues
        └───────────────▶ contract ◀────────────────┘
                    coding rules, compiled
                    into the reviewer's rulebook
```

`backlog` produces the **product backlog**: not a pile of known tasks, but the whole of what the product has to achieve, in one ordered list. **Ordered, not prioritized** — a position weighs value, risk, cost, and dependency together rather than flattening them into a label. The ordering is the entire value; a list of everything that must be built is an inventory, not a backlog.

It creates nothing. `sprint` decomposes the top of it into tracker issues — **one backlog item usually becomes several**, since the change, the test coverage it turns out to need, and the migration it forces are different issues with differently shaped specs. Ordering is cheap and reversible; an issue is a commitment, and that is why the two are separate steps.

**Delivery — once per issue:**

```
spec ──▶ clarify ──▶ implement ──▶ reviewer ──▶ worklog ──▶ one PR, closing the issue
         ≤5 questions  Red/Green/Refactor  receipt

archive ····· beside the chain, not a step in it: a sweep of shipped specs out of
              .specs/, run when the directory has grown noisy — not after every merge
```

The issue, the branch, the spec directory, and the PR all share one slug, and the PR closes the issue. The rule is **no issue, no spec**. `sprint` creates typed issues from templates; `spec` refuses to start without one rather than quietly creating it, because a spec written without an issue is something being built that nobody chose. The gate checks it mechanically: the slug is `<issue>-<title>`, so a spec directory without a numeric prefix blocks the turn. `spec` reads the type — `feature`, `bug`, or `chore` — and writes a differently shaped spec for each. A bug pushed through feature scaffolding produces a user story that does not exist and acceptance criteria that are fiction, so the type is not decoration: it decides what the first task is.

**The chain ends at one pull request.** The spec is that PR's first commit rather than a pull request of its own, the work-log entry is one of its last, and the merge is the end — there is no follow-up PR to open. `archive` sits beside the chain for that reason: a `git mv` does not earn a branch, a review and a merge of its own, and nothing mechanical waits on it. The review gate does now look past the branch you are standing on, so a shipped spec left in `.specs/` is within its view — it stays silent about one because the branch is merged, whatever its receipt says, which is silence earned — or, where the branch has been deleted, because there is no branch left to read the spec from, which is not. Sweeping is therefore paid per noisy directory, not per merge.

Each inception skill has to terminate in something the harness mechanically uses, or it does not ship: `northstar` produces the quality anchor the reviewer reads for severity, `contract` compiles its enforceable rules into the rulebook, `backlog` orders the list from which `sprint` creates the typed tracker issues `spec` consumes, `design-doc` writes `.steering/structure.md` and the ADRs the reviewer escalates to. A document that ends in prose alone is one this repo has no business generating.

One issue = one spec = one branch = one PR. `clarify` is the phase most setups lack: the dominant failure of spec-driven development is not too little structure, it is a confident spec built on a misread requirement — and review cannot catch that, because the document reads the same either way.

## The minimum set

Thirteen skills is not thirteen required documents, and reading it that way is the fastest route to dismissing this as over-engineering. **Ten of the thirteen are in a minimum install**, and between them they produce **five documents and three issue templates**. Skills and documents are different units, and the two counts do not line up — which is exactly the confusion this section exists to prevent.

```text
skill:     prd   design-doc   backlog  sprint   spec implement worklog
            ↓        ↓           ↓        ↓      ↓      ↓        ↓
produces:  PRD → design doc → backlog → Issue → spec → code → worklog
                                          ↑         + receipt
                               issue templates: feature / bug / chore

also mandatory, off the chain: init, clarify, archive
```

The templates sit **inside** that chain rather than beside it: the Issue step is where the type is decided, and the type is what shapes the spec. Without them the chain still runs — it just produces feature-shaped specs for bugs, with a user story that does not exist and acceptance criteria that are fiction.

Five of the ten produce a document and five do not, which is why counting documents finds the wrong set. `sprint` and `implement` are on the chain even so, because an Issue and a receipt are steps in it without being documents. `init`, `clarify` and `archive` are on it nowhere — `init` installs the harness, `clarify` writes a section inside a spec, `archive` is a `git mv` and a `Status` flip — and all three are mandatory regardless. `archive` is not opt-in for being small: the phase with the least ceremony is the one that accumulates dead specs fastest.

Opt-in, and worth adding when the project justifies it — three skills, each for a different reason:

| Skill | Why it is opt-in |
| :-- | :-- |
| `northstar` | `init`'s interview already produces the `- Owns:` anchor by another route |
| `roadmap` | nothing consumes what it commits to mechanically: under `full`, `check-document-cascade.py` checks only that it is reconciled against the PRD (#166) |
| `contract` | run before there are commits and review findings to compile, it produces a *worse* rulebook rather than an absent one |

**Every skill is always available.** `init` detects the active harness (Claude Code, Google Antigravity, or both) and installs `.steering/`, `.specs/`, `.work_logs/`, the issue templates, the appropriate rule pointers (`CLAUDE.md` / `GEMINI.md`), the reviewer, and the hooks — never the skills themselves, which ship with the plugin, and on Claude Code not the gates either: the plugin ships them, and `init` writes only the settings that enable it, beside the per-language fast check. The choice above governs which documents get created and which skills are in the flow, never whether one can be run.

**The choice is recorded, not inferred.** `init` writes `- Mode: bootstrap`, `- Mode: minimum` or `- Mode: full` into `.steering/tech.md`, and a harness check the quality gate runs before the `- Validators:` line verifies the filesystem against it whenever the gate runs — and in CI, which is where it actually bites, because the gate runs only when source has changed since it last passed, and a document is never source. Declared rather than worked out later from which files happen to exist, because that derivation cannot tell a deliberate omission from an abandoned install — and telling those two apart is the only reason the line exists. **A fresh install is `bootstrap`** — the harness is in place and the inception documents are not written yet, which is neither of the other two and used to be recorded as one of them, so every first install armed its own gate red (#127). It expires at the first spec, because that is where a document starts being cited: a state that never ended would be a switch-off with a note attached. A project that adopted the harness with specs already shipped — any installed before the `- Mode:` line existed — declares `bootstrap` with a `- Specs before bootstrap:` line naming them, and its window ends at the first spec that line does not name (#309). **And the choice survives that window.** `init` also records `- Target: minimum` or `- Target: full` — what the operator signed up for, as distinct from what is true yet — and the checker names that target's documents, with the skill that writes each, both in the advisory line and in the block at the first spec. The target changes no verdict: what is required still comes from `- Mode:` alone, so a mistyped target can misdescribe what you owe and can never let a document go unchecked.

**Nothing about enforcement differs between the modes.** Same gates, same reviewer, same receipt, same TDD loop. What differs is how much planning is written before the first spec. The mode is also not a final choice: a `minimum` project runs `contract` the moment review findings start repeating, and `init` re-run against a project that already declared a mode offers the upgrade instead of reinstalling. It moves up, never down.

The middle of that chain is not this plugin's invention — it is **GitHub's**. Issues, branches, pull requests, closed by their PR. They work from pair-programming scale upward; a team of thirty is not the threshold.

## The skills

| Skill | Does | Ends in |
| :-- | :-- | :-- |
| `init` | sets the harness up in a project — detects the toolchain and active harness, asks only what it cannot infer | everything below, wired |
| `northstar` | the metric, its levers, the quality laws in order | the `Owns:` anchor the reviewer reads for severity |
| `prd` | users, capabilities with stable ids, the boundary | ids that specs cite |
| `design-doc` | architecture, its seams, the decisions worth recording | `.steering/structure.md` + ADRs |
| `roadmap` | major versions as content commitments with demos | release milestones |
| `backlog` | one ordered list — ordered, not prioritized | the order `sprint` takes from |
| `sprint` | decomposes the top into issues, 1 item : N issues | typed tracker issues |
| `contract` | coding rules, tiered by how they can be checked | the reviewer's rulebook |
| `spec` | one reviewable spec, shaped by the issue's type | the contract `implement` executes |
| `clarify` | ≤5 questions ranked by blast radius, before any design | ambiguity recorded in the spec |
| `implement` | TDD loop, then the mandatory reviewer pass | a receipt the gate checks |
| `worklog` | append-only session record | decisions with their reasons |
| `archive` | shipped specs out of `.specs/`, swept on request | `.specs/` means live work |

Plus three read-only reviewers — TypeScript, Python, Dart/Flutter — and a template for a stack none of them fit. They are reference implementations: `init` copies the closest one into the project, and the plugin registers none of them as an agent. Every reviewer's Bash policy allow-list is strictly bounded to read-only evidence gathering — diff/log, clock, installed version checks, the harness checks and the project's turn-end validators, plus any source a reviewer file names with its reason, such as the hash for its lock check — and a dedicated guard prevents silent drift between `.steering/tech.md`'s `- Validators:` line and the reviewer's allow-list.

## Layout

What the harness writes into a project, and where: [`docs/layout.md`](./docs/layout.md). `.specs/`, `.steering/`, and `.work_logs/` are fixed names; `docs/` is the one location that moves, so a multi-repo product can keep product-level truth in one shared place.

## Install

**Claude Code**

```bash
claude plugin marketplace add m0m0i/gate-oriented-sdd
claude plugin install gate-sdd@gate-oriented-sdd
```

Then run `init` in a project. On Claude Code it writes this declaration into the project's committed `.claude/settings.json`, beside the per-language fast check:

```json
{
  "extraKnownMarketplaces": {
    "gate-oriented-sdd": {
      "source": { "source": "github", "repo": "m0m0i/gate-oriented-sdd" },
      "autoUpdate": true
    }
  },
  "enabledPlugins": { "gate-sdd@gate-oriented-sdd": true },
  "env": { "FORCE_AUTOUPDATE_PLUGINS": "1" }
}
```

That puts the harness in front of everyone who opens the repository, except where the drift table below says otherwise. The gates run from the plugin (verified, V1 in [`docs/verified.md`](./docs/verified.md)), so a fix to a gate, or to a harness check the quality gate runs from the same tree (#340), reaches the project by plugin update, with no pull request in it; whether and when the update arrives is under **Keeping the gates current**. The `env` line keeps that update's pass on in a session the Claude desktop app starts, which runs none without it (verified: U2, and the line restoring the pass from a desktop session's shell, F2, and in a session the app itself started, F3, in [`docs/verified.md`](./docs/verified.md)); a collaborator who wants it off sets the same key to `"0"` in their own `.claude/settings.local.json`, which outranks the project's file (documented, not run). `claude plugin install gate-sdd@gate-oriented-sdd --scope project` is not a substitute, because it writes only the `enabledPlugins` entry (verified, M1 in [`docs/verified.md`](./docs/verified.md)).

**Google Antigravity** — install either from a standalone release archive or a clone:

*Option 1: Standalone release archive (recommended — excludes repo-internal tooling):*
Download and extract `gate-sdd.zip` from [GitHub Releases](https://github.com/m0m0i/gate-oriented-sdd/releases/latest), then:

```bash
agy plugin install /path/to/extracted/gate-sdd
```

*Option 2: Direct clone:*

```bash
git clone https://github.com/m0m0i/gate-oriented-sdd
agy plugin install ./gate-oriented-sdd
```

Then run `init` inside a project, as on Claude Code. On either harness it reads the repo before it asks you anything, runs each validator before adopting it, and verifies the gate is silent before declaring success. That check runs in the session's own shell, with the session's `PATH`, which a hook need not have: the gate first runs under the hook's `PATH` at the first turn end after an edit. `init` warns, and blocks nothing, when a validator's command resolves in the session's shell but not under the system directories alone.

### Keeping the gates current

Each claim below carries one of three marks. **Verified** names the run in [`docs/verified.md`](./docs/verified.md) or the case in the suite under [`scripts/test-gates/`](./scripts/test-gates/), which `scripts/test-gates.sh` runs, that produced it. **Documented** names the Claude Code documentation it comes from, and means nothing here ran it. **Not run** means neither. An issue number beside a claim names an observation made downstream, not a run here.

**Why `"autoUpdate": true` is required.** A third-party marketplace does not auto-update by default. Without it a project stays on whatever version each machine installed, and gate fixes stop arriving: the copy drift 0.23.0 removed, back in a quieter form. With it, an interactive session refreshes the marketplace after its first message, following a random delay of up to ten minutes, and updates the plugin on disk. The running session keeps what it loaded, and the new version loads at the next launch or on `/reload-plugins`. The plugin's manifest pins its version, so an update arrives per release, not per commit. The first of these that is set decides: `autoUpdate` on the marketplace's entry in a settings file, where the highest-precedence file's entry is used whole, so inside the project its own declaration decides; then the toggle under `/plugin` → **Marketplaces**; then the default, off. `DISABLE_UPDATES=1`, `DISABLE_AUTOUPDATER=1` and `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1` turn the pass off unless `FORCE_AUTOUPDATE_PLUGINS=1` is also set. Documented ([plugin loading](https://code.claude.com/docs/en/plugins/loading#when-auto-update-runs), [settings](https://code.claude.com/docs/en/settings-reference#extraknownmarketplaces)). The Claude desktop app starts every session with `DISABLE_AUTOUPDATER=1`, so no session in its Code tab runs the pass (verified, U2 in `docs/verified.md`). With `FORCE_AUTOUPDATE_PLUGINS=1` in a settings file's `env`, which the declaration above carries since 0.25.0, the pass runs there too (verified, F2 and F3 in `docs/verified.md`).

**What each kind of drift does.**

| Situation | What happens | Evidence |
| :-- | :-- | :-- |
| A teammate opens the repository for the first time and trusts the folder | The declared marketplace is cloned, and the plugin fetched because its marketplace entry is a relative path. If `/plugin` shows `Plugin "gate-sdd" is enabled in project settings but isn't installed here`, `claude plugin install gate-sdd@gate-oriented-sdd --scope project` once fixes it. | documented ([plugin loading](https://code.claude.com/docs/en/plugins/loading#enabled-in-project-settings-but-not-installed)); not run, though M2b logged `Skipped auto-recording … enabled only by repo-authored settings` before the marketplace was registered |
| The plugin enabled at user scope and at project scope, unpinned | One plugin id at one cache path, loaded once. | verified, V4 |
| The user scope declared by `marketplace add`, which writes no `autoUpdate`, and the project declaring it with `autoUpdate` | Inside the project the project's entry is used whole, so auto-update is on there, and the one install it updates is the one every project on the machine loads. | documented ([settings](https://code.claude.com/docs/en/settings-reference#extraknownmarketplaces)); verified, M1 and V4 |
| Every session on a machine is started from the Claude desktop app, and the project's declaration predates 0.25.0, with no `env` line | No pass runs, so the plugin stays at the version installed, and a gate fix released since does not arrive, until a by-hand update, a session started in a terminal, or the line is added. | verified, U2 and U4; a terminal session's pass seen once (U3); the line restoring the pass, F2 and F3 |
| The machine's install predates 0.23.0 and the project is migrated | The first session there runs no `Stop` gate, and nothing says so: no version before 0.23.0 ships a Claude Code hook. With the `env` line, that session's pass updates the plugin and the gates load at the next session; without it, a by-hand update. `claude plugin list` shows the version. | read from the cached manifests 0.21.3 to 0.24.1 (#274); not run in a session |
| The project pins a `"ref"` on a machine that already knows the marketplace | The pin is ignored, and the shared clone does not move. | verified, V3 |
| The project pins a `"ref"` on a machine that does not know the marketplace yet | The pin is honoured and becomes the machine's registration, so every project on that machine is held at the tag, and a later unpinned declaration of the same name does not replace it. | verified, M2c (honoured, for the whole machine, from `--settings`) and V3 (a later declaration of a known name ignored); not replaced, documented ([settings](https://code.claude.com/docs/en/settings-reference#extraknownmarketplaces)); the trust dialog in front of a project's own file not run |
| The same repository declared under a second marketplace name | A second plugin id. The harness does not deduplicate hooks (V2), and the stand-down reads only the project's settings, so both plugins' gates would run; whether two plugins of one name both load is undocumented. Do not. | not run |
| The project still holds pre-0.23.0 copies in `.claude/hooks/`, with the `Stop` entries that run them | When an entry in the settings the session read names its copy by a relative or absolute path, or through `$CLAUDE_PROJECT_DIR`, and the copy is on disk, the plugin's gates stand down and the copies run, stale, until `init` migrates the project. An entry that reaches the copy any other way does not stand them down, so both sets run. Copies with no entry do not stand them down either. | verified, `test-gates.sh` "plugin-gate stands down on a settings entry for the same gate and event, and on nothing less", "plugin-gate stands down on an entry that names the copy through `$CLAUDE_PROJECT_DIR`, and on nothing less" and "plugin-gate reads the settings a launch below the git root reads, and resolves from where it was launched"; `init`'s file-guarded form inferred, not cased; no live session yet |
| A clone whose folder is not trusted, or where the plugin is turned off in `.claude/settings.local.json` | No gate runs on turn end, and nothing says so. CI's validators and `check-unreviewed-work.sh` still run on the pull request. | documented ([settings](https://code.claude.com/docs/en/settings-reference#extraknownmarketplaces)); M2b saw an untrusted folder's declaration ignored |
| A cloud session — claude.ai/code, `claude --cloud`, a routine | A cloud session runs the repository's own settings hooks and installs none of the plugins it enables, so a migrated project runs no gate there (#260). | documented ([cloud environments](https://code.claude.com/docs/en/cloud-environments#what-carries-over-from-your-setup)); not run |
| Antigravity | Unchanged: `init` copies the gates into `.agents/hooks/`, with the harness checks and their runner beside them, and a fix arrives by refreshing the copies. | verified, the copies blocking (`docs/verified.md`, Antigravity hooks); a refresh by re-running `init` run on a v0.36.0 fixture and a real 2026-09 install on CLI 1.4.12, the re-rendered gates blocking after it (#343's section) |

**Pinning.** Do not pin a project. `init` writes the declaration unpinned, and that is the recommendation as well as the default. A `"ref"` in the project's declaration does not hold the project: it holds a machine, and only a machine that met it first (the two pin rows above). One commit then holds some teammates and not others, and holds every other project on the machines it does hold. Not every release is tagged either, so a pin can name only a release with a `gate-sdd--v<version>` tag.

**Updating.**

- **Claude Code, before the next auto-update.** `claude plugin marketplace update gate-oriented-sdd`, then `claude plugin update gate-sdd@gate-oriented-sdd`, then a new session. `/reload-plugins` loads the updated gates into the running session (documented), but after one neither the reload nor a later resume set `GATE_SDD_PLUGIN_ROOT` for a by-hand check (verified, R1), so a by-hand check needs the new session. Documented ([install](https://code.claude.com/docs/en/plugins/install#update-plugins-now)).
- **A Claude Code project installed before 0.23.0** still has the copies. This prints them, and nothing once the project is migrated:

  ```bash
  ls .claude/hooks/ 2>/dev/null; grep -nE '"(Stop|SessionStart)"' .claude/settings.json
  ```

  Run `init` again. It removes `gate-lib.sh`, `quality-gate.sh`, `review-gate.sh` and `steering-digest.sh` and their `Stop` and `SessionStart` entries, keeps the `PostToolUse` fast check, and writes the declaration with its `env` line, which makes it the last pull request a gate fix needs in that project. A project migrated before 0.25.0 has the declaration without the line; add it by hand, or run `init` again. It also migrates the guards, as the next bullet says, which takes off the `- Validators:` line the pre-0.23.0 copies of the checks that would otherwise block every turn that changes source; adds the plugin checkout and `GATE_SDD_HOOKS` to every CI job that runs a harness check or `check-unreviewed-work.sh`; and searches the project for anything else that read `.claude/hooks/`, showing each change as a diff first (#263). Inside a Claude Code session, the session's digest names the command that runs the harness checks by hand, on its `- Harness checks:` line; it finds the plugin through `GATE_SDD_PLUGIN_ROOT`, which the plugin sets when the session starts. A terminal outside a session sets `GATE_SDD_HOOKS` to the plugin's `hooks/` and runs `sh "${GATE_SDD_HOOKS:?set it to the hooks/ of a plugin checkout}/harness-checks.sh"` (#264). For `docs/verified.md`, one real Claude Code project was migrated by following these steps as #263 stated them, without running the `init` skill itself, and its gates, its validators by hand and in a subagent, and its CI all passed. That run added the newest instruction: CI's plugin checkout goes in `.gitignore`, or a linter that walks the tree fails on it. A migrated project runs no gate in a cloud session (#260), a gap that is out of scope for now.
- **A project installed before 0.41.0, on either harness,** has the harness checks and `check-unreviewed-work.sh` copied into `scripts/`, with the four harness checks named on its `- Validators:` line. Run `init` again. Its migration makes sure every gate copy has the runner, `harness-checks.sh`, beside it, removes the copies (asking first about any the project edited), drops the line's entries that name a harness check, points CI at the runner (the plugin checkout on Claude Code, `.agents/hooks/` on Antigravity) and proposes the runner to the reviewer's allow-list, then searches the project for anything else that names a copy. For `docs/verified.md`, one real Claude Code project was migrated by following these steps by hand, without running the `init` skill itself; its harness checks passed locally and in its CI, and its quality gate locally. Until a project migrates, the old entries run beside the checks of any gate that has the runner, where a stale copy can only add a block, and the session's digest says so.
- **Antigravity** has no update command: `agy plugin` at 1.2.16 lists none (verified, #257's section of `docs/verified.md`). Uninstall and install again from a fresh clone or release archive, as `agy plugin uninstall gate-sdd` and `agy plugin install <path>` (run on CLI 1.4.12, #343's section of `docs/verified.md`), then run `init` again, which refreshes the copies through the plugin's `assets/upgrade-install.py`. To see first what it would change, or to check several projects at once, run the script yourself; it writes nothing without `--write` (#343):

  ```bash
  P=/path/to/gate-oriented-sdd   # the clone or extracted archive you installed from
  python3 "$P/assets/upgrade-install.py" --project .
  ```

  It reports each copied file as current, an earlier text of this plugin (replaced), missing (added) or your own edit (shown as a diff, replaced only with `--replace <path>`), rewrites only the YAML frontmatter of the project's SDD reviewer in `.agents/agents/` to Antigravity's schema while leaving its body and rulebook untouched (`--replace <path>` if you edited its frontmatter, #362), and re-renders `.agents/hooks.json` from the template that wrote it, keeping your fast check, matcher and groups. It copies the set its table, `assets/shipped-texts.json`, names, and writes the copies only when the hooks file will be current after the run, because each gate blocks against a `gate-lib.sh` older than itself and an older hooks file holds the gates to its `timeout`s. It checks every file can be written before writing any, and a write that still fails part way exits 1 and names what it wrote.

- **What a plugin update does not reach.** On Claude Code, the reviewer contract `init` copied to `.claude/agents/_shared/reviewer-contract.md`, which the session's digest reports when it differs from the plugin's, and the reviewer and its rulebook. The harness checks and `check-unreviewed-work.sh` are no longer among them: the gate runs the checks from the plugin, and CI runs both from its checkout of the plugin, which moves only as far as the `ref` its workflow names. On Antigravity, nothing `init` copied: the contract, the reviewer, and the `.agents/hooks/` set the bullet above refreshes. Run `init` again, or `upgrade-install.py` as above: it replaces a contract text this plugin shipped, asks before replacing one you edited, and on Antigravity repairs `.agents/agents/<name>.md`'s YAML frontmatter without touching its Markdown body or rulebook (#362). The re-run was run on a v0.36.0 fixture and on a real 2026-09 install (`docs/verified.md`, #343). In both, the CLI's terminal sandbox refused the first write into `.agents/hooks/` and nothing was written, and the write went through once the sandbox was bypassed. Never overwrite the reviewer's body or rulebook: it was adapted to the project, so take what applies by hand and re-pin, with `python3 "${GATE_SDD_PLUGIN_ROOT:?is unset; start a new Claude Code session}/assets/check-locks.py" --update` in a Claude Code session or `python3 .agents/hooks/check-locks.py --update` on Antigravity. On Antigravity it does not reach the `timeout`s in `.agents/hooks.json` either, which `init` renders: a project rendered at 180 s and 30 s that refreshes only the scripts in `.agents/hooks/` keeps them, and the gates then hold themselves to 170 s and 20 s, which blocks a slower check rather than passing it (#304). Run `init` again to render them at 600 and 120. On Claude Code they are in the plugin's own hooks file and arrive with the update, except in a project whose `.claude/settings.json` still runs pre-0.23.0 copies, which keeps its own `timeout`s until it migrates.

  ```bash
  # P: as above on Antigravity; on Claude Code, the installPath of gate-sdd@gate-oriented-sdd
  # in ~/.claude/plugins/installed_plugins.json. Antigravity's contract is under .agents/agents/.
  diff -q "$P/reviewers/_shared/reviewer-contract.md" .claude/agents/_shared/reviewer-contract.md
  ```

## Fidelity between the two harnesses

Each row says what was run, and says so where a part of it was not. Method, versions, and open questions: [`docs/verified.md`](./docs/verified.md).

| Capability | Claude Code | Antigravity |
| :-- | :-- | :-- |
| Skills | full | full — same path, same format |
| Reviewer and rulebook | full — `init` copies them into `.claude/agents/`, and the reviewer is invoked by name | full — the same files, copied into `.agents/agents/` with frontmatter rewritten by `upgrade-install.py` (`tools: [read_file, run_command, manage_task]`) and invoked by name via `invoke_subagent`, with `define_subagent` (`EnableWriteTools: true`, prompt-write-banned) as the unloaded fallback (#362) |
| Rules discovery | the project's root `AGENTS.md`, imported by `CLAUDE.md` (`@AGENTS.md`), measured in #239's section of `docs/verified.md` | the project's root `AGENTS.md` through `GEMINI.md` symlinked to it, measured in the same section; the plugin itself ships no `rules/` (#364) |
| Quality gate on turn end | full — `Stop`, exit 2 | full — `Stop`, `{"decision":"continue"}` |
| Review-receipt gate | full | full |
| Gate delivery | from the plugin — `.claude-plugin/hooks.json` runs the gates (V1, V2), and the quality gate runs the harness checks from the same tree (#340), and a fix to either arrives by plugin update, whose pass a session the Claude desktop app starts runs only with the `env` line `init` writes (#274); a live session on a migrated project verified (#263's section of `docs/verified.md`), an update arriving not run (#265); the line restoring the pass verified from a desktop session's shell (F2) and in a session the app itself started (F3) | copied into `.agents/hooks/` by `init`, the harness checks and their runner with them, and a fix arrives by refreshing the copies, and the `timeout`s rendered into `.agents/hooks.json` only by re-running `init` (#304); a refresh by re-running `init` run on CLI 1.4.12 (#343's section of `docs/verified.md`) |
| Per-edit fast feedback | full — `PostToolUse`, a failing check's output on stderr with exit 2, which Claude Code's hooks page says reaches the model; that delivery not run in a session (#324) | partial — `PostToolUse` runs after each write, observe-only, so its output reaches no model; in a group of its own, switched off without the gates (#324, #330) |
| Steering digest | full — `SessionStart` | full — `PreInvocation` (turn 0 step injection) |
| Context re-injection after compaction | full — `SessionStart` | **none** — no session compaction hook |

The last row is a real gap, not a rounding error. Re-injecting steering after context compaction mid-session has no hook event on Antigravity; initial turn 0 injection is handled via `PreInvocation`.

## Status

**Pre-release.** A reference implementation with a tested-against version matrix, not a supported product. The [eval suite](./evals/) is under development: its four cases are authored, but `claude plugin eval` now rejects them at load, because a `case.yaml` must declare `graders`, so they are still unrun.

Tested against: Claude Code 2.1.300 (2026-10-16) and Antigravity CLI 1.4.7 (2026-10-26, the per-edit fast check) and 1.3.3 (2026-10-12, the rest) · macOS.

What *is* verified: the gates' and guards' behaviours, tested deterministically with no model in the loop ([`scripts/test-gates/`](./scripts/test-gates/), run by `scripts/test-gates.sh` — the count is the suite's, not a number maintained here); Antigravity's `Stop` hook genuinely blocking, run rather than read from documentation ([`docs/verified.md`](./docs/verified.md)); both plugin manifests, the rulebook hashes, and the leakage guard, all in CI; every one of the thirteen skills executed at least once — the inception chain and `init` against this repository or a scratch clone of a real project, `spec`, `clarify`, `implement` and `worklog` on every spec since #17, and `archive` as repeated sweeps of this repository's own shipped specs — with what the inception and `init` runs found recorded in [`docs/verified.md`](./docs/verified.md) and filed as issues; and a review receipt on every spec since #17, under `.specs/`, from a spawned reviewer on all but three, which were reviewed inline and whose receipts say so.

What remains open is tracked in [`docs/verified.md`](./docs/verified.md) and in the issues.

## License

Apache-2.0.
