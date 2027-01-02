# Verified behaviour

Both target harnesses move fast, so nothing in this repo is designed against documentation alone. Every row below was produced by running the thing on a real install. Re-verify when the version column moves.

Last **updated**: 2026-11-30 — this field records the most recent addition, not a re-run of every row. Each section carries its own provenance; the Antigravity CLI rows below reflect the 2026-10-11 verification run (A1–A14), the #324 section re-ran `PostToolUse` and named groups on CLI 1.4.7, and the #362 section verified `.agents/agents/<name>.md` custom-subagent discovery, tool sets, and `define_subagent` on CLI 1.5.18 and 1.5.20. Antigravity IDE has been discontinued and is removed from the active target matrix.

The version table below carries a date beside each row. Claude Code's row was re-dated to 2.1.252 on 2026-09-05 on the strength of the runs recorded in the dated sections below — subagent reviews, the gates on every turn, and `init` in a scratch clone all ran under it — which is what #48 asked for and got: a run, not a re-typed number. The Antigravity CLI row carries the date it was verified. Re-dating a row on the strength of nothing is still the failure this file exists to prevent.

## Versions tested against

| Component | Version |
| :-- | :-- |
| Claude Code | 2.1.358 — the #397 section of 2027-01-02, which ran `claude plugin details` and no session. 2.1.326 — the #361 section's registered runs of 2026-11-19, in the copy the desktop app bundles. 2.1.325 — the #361 section of 2026-11-16. 2.1.300 — the #304 section of 2026-10-16. 2.1.296 — the #239 section of 2026-10-12. 2.1.294 — the #274 section of 2026-10-10: the terminal CLI, started from a desktop-app session whose own copy was 2.1.295; its F3 ran on the maintainer's second machine, the app's copy 2.1.295 and its terminal CLI 2.1.296. 2.1.293 — the #263 and #264 section of 2026-10-08, and #265's of 2026-10-08 and 2026-10-09. 2.1.292 was the #257 section of 2026-10-07, and the session #265's U1 records. 2.1.290 was the #256 section of 2026-10-06 and 2026-10-07. 2.1.289 was the maintainer's run of 2026-10-06 on gate-sdd 0.22.0 and the 2026-10-05 section. The 2026-09-05 sections were run at 2.1.252, and the 2026-08-21 rows at 2.1.238 |
| Antigravity CLI (`agy`) | 1.5.18 and 1.5.20 — the #362 section of 2026-11-30, whose P1–P3 tool-matrix probes ran on 1.5.18 and whose V1–V4 reviewer runs ran on 1.5.20. 1.5.6 and 1.5.7 — the #355 section of 2026-11-13, whose E1 ran on 1.5.6 and whose E2 and E3 ran on 1.5.7. 1.4.7 — the #324 section of 2026-10-26, whose R0 ran on 1.4.0. 1.3.3 — the #239 section of 2026-10-12, and verified 2026-10-11 (A1–A14 run sheet from 2026-10-11 deep review, headless `agy -p` in trusted scratch fixture). 1.2.16 was the maintainer's run of 2026-10-06 on gate-sdd 0.22.0, the #256 section's V5, and #257's `agy plugin help`. The 2026-08-21 rows were run at 1.1.17 |
| Antigravity IDE | Discontinued; removed from active target matrix. (Historical: 2.3.1 verified 2026-08-21) |
| Platform | macOS (darwin, arm64) |

**The 2026-10-06 run has no section of its own.** It is the maintainer's report, not a recorded session: on Claude Code 2.1.289 and Antigravity CLI 1.2.16, with gate-sdd 0.22.0, the plugin installed and loaded, `init` ran on a project, both gates blocked a turn, the project's reviewer ran and produced a receipt, and the plugin is in use in active development. Which of those were exercised on which of the two tools was not recorded, so no item under **Still to verify** is ticked on its strength.

## Claude Code subagent invocation

**Subagent invocation is asynchronous, and a turn can still wait for it.** Claude Code 2.1.238.

**The provenance of these rows differs and that matters.** Rows 1 and 2 were observed while implementing #27. Row 3 was *not* — it was written into this file as observed before it had been done, which is the exact failure this document exists to prevent, caught in review. It was confirmed afterwards, on 2026-08-25: a turn held open across twelve read-only tool calls while a spawned reviewer ran, emitting no final message until its result arrived, and the `Stop` gate did not fire. The reviewer confirmed the same from its side. **Row 4 was observed in that same run** — completion arrived as an unrequested notification, and the running-agent listing was polled repeatedly while waiting. It is called out separately because it was added in the same commit as this paragraph and the paragraph did not originally mention it, which is the omission this accounting exists to stop.

| Question | Observed |
| :-- | :-- |
| Does spawning a reviewer return immediately? | **yes** — it returns an id and notifies on completion |
| Is there a blocking/synchronous invocation? | **no** — none is offered |
| Can a turn stay open until the result lands? | **yes** — a turn ends on a final message with no tool call, so continuing to issue read-only calls keeps it open |
| How does the caller learn it finished? | completion arrives as a notification without being asked for; the agent listing reports `running` until then, so it can also be polled |

The third row is the one that matters, and it was asserted false in #27's first draft before being checked. `review-gate.sh` fires on `Stop`; a turn that has not ended does not reach it. So a spawned review *can* be waited for without tripping the gate — the mistake that produced the twenty-five turn loop was emitting a short "still waiting" message between checks, each of which ended the turn and re-armed the gate.

## Antigravity hooks

**Where `hooks.json` is read from.** Three locations, all confirmed by the CLI's own loader log (`hooks_manager.go: loaded N named hooks from N hooks.json file(s)`):

| Location | Scope | Confirmed |
| :-- | :-- | :-- |
| `~/.gemini/config/hooks.json` | global, shared between TUI and backend | **yes** — loaded and fired |
| `<workspace>/.agents/hooks.json` | workspace | path is correct, but **did not load** in a scratch directory. The CLI changelog notes workspace hooks load *after trusting a folder*, so an untrusted directory silently loads zero files |
| `<plugin>/hooks.json` | plugin-shipped | documented, and observed in an installed first-party plugin |

The `.agents/` vs `.agent/` question is settled: it is **`.agents/`**.

**The schema is mixed, and this is the trap.** Tool events and non-tool events take *different shapes*, and one malformed entry invalidates the entire file with `invalid hook "<name>": command hook must specify 'command'` — which reads like a missing field rather than a wrong shape.

```jsonc
{
  "<hook-set-name>": {
    "enabled": true,

    // Tool events: NESTED. The matcher is a regex over tool names.
    "PreToolUse":  [ { "matcher": ".*",
                       "hooks": [ { "type": "command", "command": "…", "timeout": 10 } ] } ],
    "PostToolUse": [ { "matcher": ".*",
                       "hooks": [ { "type": "command", "command": "…", "timeout": 10 } ] } ],

    // Non-tool events: FLAT. These ignore matchers, and giving them a nested
    // form is what produces the misleading parse error above.
    "Stop":           [ { "type": "command", "command": "…", "timeout": 10 } ],
    "PreInvocation":  [ { "type": "command", "command": "…", "timeout": 10 } ],
    "PostInvocation": [ { "type": "command", "command": "…", "timeout": 10 } ]
  }
}
```

**Which events fire.** All five confirmed firing with the correct shape, in `agy -p` print mode:

| Event | Fires | Can block |
| :-- | :-- | :-- |
| `PreToolUse` | yes (nested form, tool actually invoked) | yes — JSON `decision`: allow / deny / ask |
| `PostToolUse` | yes (nested form) | no — observe-only |
| `PreInvocation` | yes | no — can inject steps |
| `PostInvocation` | yes | no — step injection, termination control |
| `Stop` | yes | **yes** |

**`Stop` genuinely blocks — tested, not assumed.** A `Stop` hook printing `{"decision": "continue", "reason": "…"}` on stdout made the agent re-enter the loop and act on the reason after it had already produced its final answer. That is the mechanism this harness's review gate depends on, and it works.

The reason text reaches the model, so a gate message on Antigravity carries the same information as stderr does on Claude Code.

> A hook that continues unconditionally will spin the agent forever. The probe used a one-shot sentinel, and production gates must be equally certain to stop asking — this repo's gates are silent unless a spec branch is finished and unreviewed, which is a condition the model can actually clear.

**Known-issue status.** A [public report](https://discuss.ai.google.dev/t/stop-and-posttooluse-hooks-in-agents-hooks-json-never-fire-antigravity-ide-1-107-0-windows/178288) says `Stop` and `PostToolUse` in `.agents/hooks.json` never fire. On the versions above that is **not reproducible via the global path** — both fire. The CLI changelog carries a fix reading *"lets `Stop` hooks run at all instead of sitting unreachable behind the built-ins"*, so the report predates the fix. Workspace-local `.agents/hooks.json` remains unconfirmed here, pending a trusted-folder test.

## Blocking signal differs between harnesses

| | Claude Code | Antigravity |
| :-- | :-- | :-- |
| Block a turn ending | exit code `2` | stdout `{"decision": "continue", "reason": "…"}` with exit `0` |
| Message to the model | stderr | the `reason` field |
| Non-blocking pass | exit `0` | `{}` |

One gate script serves both: `gate_block` emits the JSON on stdout and stderr, then reads `GATE_SDD_HARNESS` from the hook file, and only without it the environment (`ANTIGRAVITY_CONVERSATION_ID` or `ANTIGRAVITY_AGENT`; #302), to exit 0 on Antigravity (where non-zero exit fails open; A1, A2, #282) and exit 2 on Claude Code.

## The inception chain — northstar, prd, epics

**Run on 2026-08-29/30, gate-sdd 0.4.0, against this repository.** Not a cold start: the harness was already installed, `.steering/` populated, and 16 issues already open. That shapes what these rows can claim — `init` was not run, the cold interview was not exercised, and the `- Docs:` path was left at its default rather than probed. Those belong on a throwaway repo and are still unobserved.

Every row below was produced by running the skill and reading the result. Where a row says a seam was **not exercised**, that is the observation — it is recorded because the run set out to test it and could not, and a table showing only what worked would be the failure this file exists to prevent.

Full working record: `.specs/55-run-northstar-prd-epics/observations.md`. Spec: #55.

| Question | Observed |
| :-- | :-- |
| Does `northstar` write a parseable `- Owns:` line? | **not exercised** — step 5 derived the value already present, so nothing was written. The collision path is unobserved. |
| Does `northstar` preserve an existing `Owns:` it disagrees with? | **unknown.** It agreed. This run shows only that it does not gratuitously rewrite an anchor it accepts. |
| Does an id prefix chosen in `northstar` survive downstream? | **partly.** `LV-` reached `PRD.md` intact. It never reaches `EPICS.md`, which cites capabilities, not levers — so the question does not arise there. |
| Does the harness impose an id vocabulary? | **yes, for epics.** `northstar` says "the harness does not impose a vocabulary; pick one and keep it", and the `epics` template hardcodes `EPIC-<n>`. The chosen prefix governs levers and capabilities; epic ids are the template's. |
| Does `prd` check that every lever is served? | **no.** It checks the forward direction only — that each capability names a real lever. The first draft left `LV-2` served by nothing and passed. |
| Does `epics` check that every capability has an epic? | **no.** Same asymmetry. The first draft left CAP-3 and CAP-4 served by nothing while their work sat in three epics under other `Serves:` lines. |
| Does `prd` say what to do when `.steering/product.md` already has content? | **no.** Step 7 says "summarise into". The additive merge here — 19 insertions, 0 deletions, `Owns:` intact — came from the operator. Replacing the file would be equally compliant with the text. |
| Same question for `northstar` step 6? | **no**, identically. Two skills write that file; neither states a merge rule. |
| Can `epics` describe a product that already ships? | **no.** Step 6, its red flag, and the `Walking skeleton: yes \| no` field all assume greenfield. This system's skeleton shipped weeks ago and the skill offers no way to say so. |
| Do `PRD.md` and `EPICS.md` have a mechanical consumer here? | **no.** Nothing cites a capability or epic id, and no check requires one to exist. Both carry `Status: draft` saying so. See #22. |
| Did running the chain falsify anything already written down? | **yes, two things.** `docs/BACKLOG.md`'s preamble ("`epics` has never run… `docs/` holds none of the inception documents") is false at this tip — #58. And `CAP-1`…`CAP-7` collide with `check-leakage.sh`'s tier-2 pattern, which guards `CAP-[a-z]` while its comment says the numbered forms are the ones that matter — #57. |
| Did the gates and guards survive the run? | **yes.** Eight validators at exit 0 and `test-gates.sh` at 52/0, before and after; `- Owns:` byte-identical; `check-steering-anchors.sh` at 5 of 5 throughout. |

### Two consequences the run created and did not notice

Both were found by the reviewer, not by the run. That is worth recording as plainly as the findings themselves: the section above argues that citation seams are only ever checked forward, and this section is the same defect in the run's own record — AC7 required "any seam that did not join" and the run recorded only the seams it went looking for.

- **#58** — `docs/BACKLOG.md`'s preamble is now false by construction. The file was correctly not edited; the run's job was to say so, and it did not.
- **#57** — the `CAP-` ids this run established collide with `check-leakage.sh`'s tier-2 pattern. The run took deliberate care choosing `LV-` because it appeared nowhere in the repository, and applied none of that care to `CAP-`, which appears in a guard.

### What this run does not support

**The interviews are untested.** The spec chose propose-then-correct: drafts derived from the repository, put to the author for correction. Counting every point at which the run stopped and put a question to the author, there were **four pauses carrying six questions** — four product decisions (the metric, the non-negotiable, CAP-6's falsifier, the third user) and two spec amendments (AC8, AC5). **All six were accepted as recommended.** That cannot distinguish "the drafts were right because the repository already encodes these decisions" from "a plausible answer was accepted because it arrived first with a recommendation" — which is precisely what `northstar`'s own last rule warns about: *"ask the user, and record their answer rather than a plausible one."*

So: this run tests the skills' mechanics and the seams between them. It says nothing about whether they elicit good product decisions from someone who does not already have the answers.

## The inception chain, second half — contract, design-doc

**Run on 2026-09-05, gate-sdd 0.4.2, Claude Code 2.1.252, against this repository.** Second half of the run above, same protocol, and the same shaping fact: not a cold start. What this half could test that the first could not is each skill meeting state it did not write — a hand-authored rulebook of sixteen rules, and a live `structure.md`. Neither skill put a single question to the author; both are derivation from the repository, so the interview caveat below is not weakened by this run, it is simply absent from it.

Full working record: `.specs/56-run-contract-design-doc/observations.md`. Spec: #56.

| Question | Observed |
| :-- | :-- |
| Does `contract` read the rulebook it will write into? | **not by instruction.** Step 1 lists `tech.md`, linter and formatter config, the code, the last fifty commits and review comments; the existing rulebook is not on the list. It was read anyway, and the result was a merge by appending — but the merge came from the operator, as `northstar`'s `product.md` merge did above. |
| What does step 4 do to a rulebook it did not author? | **appended two rules, changed nothing.** All sixteen ids at their severities, `+3/−0` lines. The two new rules continued the existing `C-` series; the template's `PFX-001` form was not adopted and the skill gives no rule for which wins. |
| What does "re-pin the lock" do on a reviewer with no lock? | **prints success and exits 0.** `./assets/check-locks.py --update`, run after the rulebook edit: `check-locks: 6 pinned file(s) match their locks in .claude/agents, agents`, exit 0, no lock created, the edited rulebook never hashed. #19 live — and since #16 the message names `.claude/agents` as a directory it verified, which it did not. A consumer following the step gets a green line and an unpinned rulebook. |
| Would step 6's sentence have been true? | **no.** *"Record… that the rulebook is generated from"* the contract. Here the contract was compiled from the rulebook. Written the true way round, deviation recorded; this was decided before the run (spec clarification 2), not during it. |
| Does the tier table fit a project with no linter? | **partly.** The Mechanical tier's stated home is "linter, formatter, type checker config"; here it is nine validators, CI, a `PostToolUse` hook and a test case. Tiered as Mechanical with the real enforcer named. Step 5 had nothing to move. |
| Can three tiers express this repo's third layer? | **no.** Process enforced by a skill has no tier but Narrative, whose definition is "nothing enforces it". |
| Does the contract's table create a fact stated twice? | **yes.** Every Judgment row indexes a rulebook rule; the lock pins the rulebook, not `CONTRACT.md`, and nothing compares them. |
| Does `design-doc` say what to do with a `structure.md` that exists? | **no.** Step 5 says "write". It was reconciled, `+5/−2`, and the reconciliation found the `docs/` row had been false since #55 through two runs and a review. |
| Does the reviewer's reconciliation clause escalate to an ADR? | **no.** `grep ADR` is 0 across the reviewer file, the shared contract and the rulebook. The clause says "a written decision". The reviewer can now reach `docs/decisions/` through `structure.md`, which its load order reads first; whether it does is unobserved. |
| Does the ADR template fit a decision recorded after it was taken? | **no.** One `Date:` field; every ADR here carries two. Greenfield does not have this problem, as with `epics`' walking skeleton. |
| Did either skill create a second id vocabulary? | **one did.** `contract`'s table forced `M-`/`N-` ids on Mechanical and Narrative rows nothing cites. `design-doc`'s seam ids are conditional on multi-repo and were not created. |
| Did running the chain falsify anything already written down? | **yes, and found five things already false.** `DESIGN.md` cites every capability id, so `product.md` and `PRD.md` no longer truly say nothing does; and the reread found both READMEs claiming no reviewer has reviewed a real diff, the Japanese README mistranslating that line, two files citing closed #16 as the reason the dogfood lock is absent, and `layout.md`'s picture of `docs/`. Table with owners: `observations.md`, T4. |
| Did the gates and guards survive the run? | **yes.** Nine validators at exit 0 and `test-gates.sh` at 54/0 before and after; all five anchor lines byte-identical; the three shipped locks byte-identical; nothing under a shipped path changed, so no version bump. |

### What the first half's record gets wrong now

The row above reading *"Nothing cites a capability or epic id"* is half false after this run: `DESIGN.md` cites the capabilities in prose. *No mechanical consumer* is still the true statement, for both.

### What this run does not support

Neither skill paused. `contract` derives everything from the repository, and `design-doc`'s one open judgment — which decisions were contested — was made by the operator and is corrected at pull-request review, not in an interview. So this half says nothing about eliciting decisions, and the caveat above stands unchanged.

## The inception chain, third — backlog

**Run on 2026-09-05, gate-sdd 0.4.2, Claude Code 2.1.252, against this repository**, the first refinement with epics to read. One pause — the whole order — accepted as drafted with zero changes, so the interview caveat stands as for the two halves above.

Full working record: `.specs/58-regroom-the-backlog/observations.md`. Spec: #58.

| Question | Observed |
| :-- | :-- |
| What does "start from the walking skeleton — it is always first" do when there is none? | **binds nothing.** `EPICS.md` records that no epic is one and names EPIC-1 to lead; the refinement led with the test-queue runs instead, by decision. The skill has no instruction for this case. |
| Do "Next up" and "Not ready" exist? | **not in the template.** The rules and red flags name both; the template defines neither, so a consumer following it cannot trip those red flags. _Discharged by #174 on 2026-09-21: the rule now names `Why here` and the red flag `## Unshaped`, both of which the template defines. The observation stands as what the 0.4.2 run saw — #74 remains open on its other two bullets._ |
| Does the `Blocks` column's `#3, #7` form survive a repository whose items are issues? | **no.** It reads as issue numbers. Written as `row n`. |
| Can the backlog carry work that is not an issue yet? | **yes, two rows** — the `sprint` and `init` runs, and the `epics` re-run. The other twelve rows are issues or pairs of issues; the inversion the file's preamble names is reduced, not undone. |
| Did the epics reach the backlog? | **yes.** Every row cites an `EPIC-n` or `—`; seven issues postdate `epics` and two of them sit in rows under an epic that does not list them, recorded for the re-run. |
| Did running the skill falsify anything already written down? | **yes.** `EPICS.md:4` and the row above reading *"Nothing cites a capability or epic id"* — the `Epic` column cites epics, as `DESIGN.md` cites capabilities. Still in prose, still no check. |
| Did #61's predicted regression fire? | **no.** The template sentence at `skills/backlog/SKILL.md:41` did not re-introduce a hand-wrapped line. |
| Did the gates and guards survive the run? | **yes.** Nine validators at exit 0 and 54/0 before and after; nothing but `BACKLOG.md`, this file and the spec directory changed; no issue created. |

## The inception chain, fourth — sprint

**Run on 2026-09-05, gate-sdd 0.4.2, Claude Code 2.1.252, against `docs/BACKLOG.md` rows 1 and 2**, the first `sprint` run on this repository. `sprint` writes no file, so this section is its only record; the notes are `.specs/77-record-the-sprint-run/observations.md`. Spec: #77.

Two decisions were the author's, made before the run: `sprint` ran directly rather than through an issue of its own, because issues are what it produces; and the iteration was rows 1 and 2, with row 13 left in the backlog because taking it skips rows 3–12.

| Question | Observed |
| :-- | :-- |
| What did "take from the top" do when the top row is the sprint run itself? | **decomposed its own row.** Row 1 became #77 (record this run) and #76 (the `init` run). The skill has no sentence for the self-reference, and nothing broke. |
| How did rows 1 and 2 decompose? | **two new, one new plus three re-scoped.** Row 1 (~2 issues) → #76, #77. Row 2 (~3 issues) → #78 new, and #48, #72, #47 already one-PR sized, so the work there was scoping by comment rather than splitting. Open issues 20 → 23; the before list is the twenty numbers at the top of `observations.md`, kept there rather than here because a list in a cell is noise and the after list is this row. |
| Can the tracker apply an issue template non-interactively? | **no.** `gh issue create` cannot combine a template's body with `--body-file`; the chore shape was reproduced by hand from `.github/ISSUE_TEMPLATE/chore.md`. A CLI-driven `sprint` does the same or produces an untemplated body. |
| Do the type and label vocabularies agree? | **no.** Types are `feature`, `bug`, `chore`; labels are `enhancement`, `bug`, `task`. The mapping lives only in each template's `labels:` line, and `spec` has read `task` as `chore` on #55, #56, #58 by convention with no sentence stating it. |
| What did step 6's milestone amount to? | **a label with a description.** GitHub has no sprint container; milestone 1 was created by API and six issues assigned one at a time. Nothing hangs off it, as the skill says. |
| What was left out, and was it said? | **row 13 and rows 3–12, and yes.** Row 3 (#26) is displaced again by the refinement's decision, not by selection here. The README-version guard #48 raises belongs with #23, row 10. |
| Did a red flag fire? | **one, inverted.** "Every issue is a feature" — every issue was a chore, because the iteration is observation work. Not a defect. |
| Did running the skill falsify anything already written down? | **yes, by construction.** `BACKLOG.md` row 1 says *no issue yet* for work that is now #76 and #77, and row 2 omits #78. `sprint` writes no file and `backlog` refines occasionally, so the backlog is stale from the moment `sprint` runs until the next refinement, and neither skill says so. Filed after this record landed as #79. |
| Did `BACKLOG.md`'s own `sprint` trigger fire? | **partly.** Row 1 was a plan and decomposed into two issues; row 2 was three existing issues and was scoped, not split. The next refinement's fired-triggers section takes it from here. |
| Did the gates and guards survive the run? | **yes.** Nine validators at exit 0 and 54/0; nothing but this file and the spec directory changed in the repository, while the tracker gained three issues, one scope comment and one milestone. |

### What this run does not support

A backlog item that decomposes into different types, "take from the top" against an author who wants a lower row, and unplanned work labelled mid-iteration — none arose.
## `init` on a scratch clone of a real project, and `northstar` after it

**Run on 2026-09-05, gate-sdd 0.4.2, Claude Code 2.1.252**, inside a local clone of a real, unrelated Python project of the maintainer's — `uv`, `ruff`, `mypy`, `pytest`, a `src/` layout — with the harness state it already carried stripped and its own `AGENTS.md`, templates and tool configuration kept. The last skill in the queue that had never run. Nothing was pushed; the clone was discarded. The target is described by toolchain and counts only.

Full working record: `.specs/76-run-init-on-a-scratch-clone/observations.md`. Spec: #76.

| Question | Observed |
| :-- | :-- |
| Does `init` run each candidate validator before adopting it? | **yes, when the operator does.** Five commands from the CI workflow run on the clean clone, all at exit 0, four adopted — the suite is offline by design and passed in 6.28 seconds. The known-failing path at step 1 was not exercised. |
| Does it detect what is already installed? | **yes, and met a shadow.** The kept `AGENTS.md` still pointed at the stripped `.steering/` and hooks, and at a surviving `docs/CONTRACT.md` citing fifteen rule ids whose rulebook was gone. Detection saw an earlier install, not a blank project. |
| How many questions, and how were they answered? | **five, all as recommended.** The recommendations came from the project's own kept files, so this was not the cold interview; the record says so. Step 3's separate offer of the optional set was taken up for `northstar`. |
| Did step 3 merge rather than replace? | **yes, trivially.** The four issue templates were byte-identical to the plugin's assets; `AGENTS.md` was already canonical and needed no diff. Neither merge path was really exercised. |
| Did `init` arm the gate on a green tree? | **no.** `quality-gate.sh` exited 2 on the tree step 3 had just written: `ruff format --check`, then `ruff check`, named one file — `scripts/check-locks.py`, the copy `init` installs from `assets/`. Import order, a `datetime.UTC` alias, a 101-column line, and formatting. CAP-4's falsifier, produced by the harness's own file; the project's earlier copy of the same script was clean. Fixed in the clone per the author's answer; an issue here. |
| Do both gates then behave? | **yes.** Quality gate exit 0 on the clean tree; review gate silent on `main`; a probe with an unused import made the fast check exit 1 and the quality gate exit 2 with `F401` on stderr and the JSON line on stdout; the revert returned both to 0. |
| Is the reviewer spawnable after `init`? | **no, as the skill says.** The reviewer written into the clone is not registered in this session; a first `implement` there would review inline until a restart. The skill's instruction to say so is right, and the operator said so. |
| Does the shipped reviewer find its contract? | **not by its own text.** `python-reviewer.md` says to read `agents/_shared/reviewer-contract.md`, a path that exists only in the plugin repository; the skill says "next to it", the earlier install had it beside the reviewer, `docs/layout.md` draws it there, and this run put it under `.claude/agents/_shared/` and edited the line. Three placements for one sentence, and a reviewer that cannot find its contract is told by that contract to stop. |
| Can the stripped path restore a project's compiled rulebook? | **no.** `docs/CONTRACT.md` cites fifteen `MEAS-`/`PRV-`/`ADK-` ids; the reference rulebook carries none, and `init` has no step that reads an existing contract. After this install the contract points at rules the reviewer does not have. The upgrade path, out of scope here, is the one that would have kept them. |
| Where do the three READMEs come from? | **nowhere the consumer has.** `.specs/README.md`, `.specs/_archive/README.md` and `.work_logs/README.md` are "each stating its contract" with no template in the plugin; they were copied from this repository's own dogfood files. |
| `northstar` after `init`: did the `Owns:` write-back meet a line it disagrees with? | **no, again.** The derivation from the laws produced the value `init` had written from the interview's first answer minutes earlier; `product.md` byte-identical before and after. On this skill order the write-back can never be the first write, so the collision needs a value the author changes between the two — still unobserved. |
| Did the gates and guards here survive the run? | **yes.** Nine validators at exit 0 and 54/0 before and after; the branch touches this file and the spec directory only. |

### What earlier records get wrong now

- The first half's opening paragraph above says `init` "belong[s] on a throwaway repo and [is] still unobserved". It has now run on one; the cold interview and the `- Docs:` probe are still unobserved. Left as written, superseded here, as #56's section did for the row before it.
- `docs/BACKLOG.md`'s "What would change this order" pre-registered *"`init` blocking a first turn on the scratch clone"* as a trigger. It fired — the quality gate exited 2 on the tree `init` armed, #81 — and row 1 of that list is now half done. The file is rightly untouched by this branch; the next refinement records the trigger as fired and moves what #81 is.

### What this run does not support

The greenfield path — a project with no `AGENTS.md`, no templates and no earlier install — was not run; this target had all three, by the author's choice, because merge is the path consumers hit. The interview was answered by someone who wrote the project, from drafts derived from its files. The upgrade path, `init` on the unstripped clone, is the next thing to run and is named as a candidate for the next sprint.

## `init` at 0.7.0 on a synthetic TypeScript project

Run 2026-09-12 (#126), gate-sdd 0.7.0 (`skills/` identical to the installed copy), Claude Code 2.1.252. Full record in `.specs/126-run-init-on-a-scratch-project/observations.md`.

**What this run is weak evidence for, stated in the row rather than a footnote.** The target was **synthetic** — built for the run with a linter, a type checker, tests, a `src/` layout, an existing issue template and a commit convention. CAP-4 is *"installation into a repository that already has opinions"*, and a repository whose opinions were chosen by the installer cannot prove it. **#76's run against a real project is not superseded, and a fresh one is still owed.**

| Question | Observed |
| :-- | :-- |
| Does step 1 check every signal in its table? | **yes — checked; four had nothing to detect.** Found: manifest, scripts, test layout, commit convention from `git log`, issue templates and their labels, branch. Absent on this target: no lockfile (so the package manager was *inferred*, not proved), no CI workflow, no remote (so the tracker was correctly left to step 2), no prior install. |
| Does it run each candidate validator before adopting it? | **yes** — all three ran on the clean tree and were adopted. The project's validators were separately confirmed to *fail* on a real violation, so adoption meant something. |
| Does step 2 ask only what step 1 could not detect? | **yes**, five questions in the listed order. **Self-answered** — the operator built the target — so this is evidence that the questions are asked and in what order, and evidence for **nothing** about whether they are the right questions. |
| Does step 3 merge into existing issue templates rather than replacing? | **yes**, and the merge leaves `spec` unable to read a type — #128. |
| Does step 3 write the three `.specs/`/`.work_logs/` READMEs it lists? | **no source exists for them** — #83, confirmed at 0.7.0. They were written by hand. |
| Does step 3 create the mandatory document set it opens by promising? | **no.** Not one of its ten bullets creates `PRD.md`, `DESIGN.md` or `BACKLOG.md` — #127. |
| Does step 4's first proof pass? | **no, and for two independent reasons.** `check-document-set.py`, which step 3 installs, fails on the documents step 3 never wrote (#127) — and behind that, hidden by its fail-fast, it also requires a literal `bug.md` that step 3's merge bullet told the installer not to create (#130). **Fixing #127 alone would not turn this proof green** on a project with a differently-named bug template. The gate is armed **red** by the harness's own file — CAP-4's falsifier — and lies dormant until the first source edit. |
| Does `review-gate.sh` stay silent on an ordinary branch? | **yes**, exit 0, empty stderr. |
| Do both gates block when they should? | **yes** — `quality-gate` exit 2 naming the failing validator; `review-gate` exit 2 naming the project's own reviewer and receipt path, then exit 0 once a CLEAN receipt sits at HEAD. |
| **Do the contract paths a shipped reviewer names resolve, unedited, from the project root?** | **yes.** Attempted rather than read — resolved by the operator, in the order the file names them; no reviewer was spawned: `_shared/…` misses, `.claude/agents/_shared/…` **opens**, `.agents/…` misses. This is the observation `1.0.0` was waiting on, and it confirms **#82's Claude Code half** on a real install. The `.agents/` destination #82 also added has never been opened by anything — see *Still to verify*. |

**Not exercised, and why:** the reviewer was not *spawned* (needs a session restart in the target; verified on #76 and unchanged here). #84 could not fire — it needs an existing `CONTRACT.md` citing rule ids, and a clean install has none, so "not reproduced" says nothing about whether it is fixed. #81's check is `ruff`, which was not installed. Antigravity entirely. The cold interview.

**Filed from this run:** #127, #128, #129 — and, from its review, #130 (the second cause above) and #131 (this reviewer's allow-list has drifted from the `- Validators:` line, so only 9 of 11 validators were independently re-run).

## `assets/` under a consumer's linter

**Run on 2026-09-26 (#81), ruff 0.16.9 and shellcheck 0.11.0 through `uvx`**, on this repository rather than on a consumer's: the commands are the ones `.github/workflows/ci.yml`'s `lint` job runs, executed by hand in detached worktrees at the branch's merge-base and at its tip. The configuration is the one that reddened #76's consumer — line length 100, `E,F,I,UP,B,SIM,RUF` — with `--isolated`, so no configuration file in either tree could reach it.

| Question | Observed |
| :-- | :-- |
| Was the tree red under a consumer's linter before the fix? | **yes, at the merge-base (`38b913f`).** `ruff check`: four findings — `I001` and two `E501` in `check-locks.py`, one `E501` in `check-document-set.py` — exit 1. `ruff format --check`: both files would be reformatted, exit 1. `shellcheck -s sh assets/*.sh`: clean, exit 0. `UP017` appears only at `--target-version` py311 and later; it is the finding #76's row above records as "a `datetime.UTC` alias". |
| Is it green at the tip, and at every plausible target version? | **yes.** All three exit 0. `ruff check` also exits 0 at `--target-version` py39, py310, py311 and py313 — the `UP017` construct was removed rather than suppressed, so no target version reaches it. |
| Did the fix change what the two guards do? | **no, measured rather than assumed.** Same stdout, stderr and exit status on this repository before and after. `check-locks.py --update`, run with the old and the new script on a deliberately drifted shipped lock in a scratch worktree, re-pinned it and wrote `generatedAt` in the same 20-byte form both times, and the two timestamp expressions are byte-identical at the same instant. `test-gates.sh` 163 passed / 0 failed / 0 skipped before and after. |
| Does the `lint` job run on GitHub? | **not before its pull request opened.** The demonstration above is the job's commands run locally; the pull request's own check is the first GitHub run, and this file does not say it passed until it has. |

**What is mechanical now:** every `*.py` under `assets/` is clean under `ruff check` and `ruff format --check` with the configuration above, and every `*.sh` under `assets/` under `shellcheck -s sh`, at the pinned versions, on every pull request and push to `main`. A file added to `assets/` tomorrow is covered the day it lands — which is how `check-document-set.py` escaped in September.

**What is not, stated rather than implied:** a consumer selecting rules outside `E,F,I,UP,B,SIM,RUF`, or running a `ruff` newer than the pin, can still find something this job does not; the job narrows the window rather than closing it. `scripts/` is not linted, for the reasons on #81's spec; `hooks/` is not either, for the reasons in `.steering/tech.md`'s `lint` section — its deliberate word-splits are suppressed and pinned (#207), and the rest waits on the guard sweep. And `init` still does not run the validators it adopts before declaring the gate armed — step 4.1 says it, nothing checks it, and that is #54.

## What a plugin's `agents/` directory registers, and what the plugin registers without one

**Run on 2026-10-05 (#235), Claude Code 2.1.289 (npm's latest that day) and Antigravity CLI 1.2.16**, on this repository. "Before" is `322e6cf`, with the reviewers under `agents/` and `CLAUDE.md` at the root. "After" is #235's branch at `6fcb968` plus its documents, with the reviewers under `reviewers/` and `.claude/CLAUDE.md`. Registration was read from the `agents` list of a headless session's `init` message (`claude -p --plugin-dir <tree> --output-format stream-json --verbose`), with the installed copy of the plugin disabled and hooks off, because `claude plugin details` reported three agents for a tree whose session registered twelve.

| Question | Before | After |
| :-- | :-- | :-- |
| What does a Claude Code session register from the plugin? | **twelve agents:** the three reviewers, six rulebooks, `_shared:reviewer-contract`, `_template:rules:starter` and `_template:{{REVIEWER_NAME}}` | **none**, and all thirteen skills |
| Does `claude plugin validate . --strict` pass? | **no.** Nine warnings: eight "No frontmatter block found" on the files above that have none, and one for `CLAUDE.md` at the plugin root. This is #235's own run at `022372b`, which also has 2.1.288 passing the same tree; it was not repeated here without the `agents` key | **yes**, with no warning |
| Does the manifest's `agents` key fix it? | measured with the three reviewers listed, on `322e6cf` for registration and `dbf51df` for the validator: registration falls to **three**, and the validator still raises all nine warnings | not used |
| What does `agy plugin validate .` report? | `agents : 8 processed`, ok | `agents : skipped (not found)`, `skills : 13 processed`, ok |
| What does `claude plugin details` report as always-on? | ~1,325 tokens, thirteen skills and three agents | ~1,028 tokens, thirteen skills and no agents |
| Is `AGENTS.md` in a session's context at start, under `claude-md-or-agents-md`? | yes, through the root `CLAUDE.md`'s import (#237) | **yes**, through `.claude/CLAUDE.md` importing `@../AGENTS.md`: two facts only `AGENTS.md` states, answered in one turn with no tool available |
| Do a project's own rulebooks and contract register as agents? | **no.** This repository has `.claude/agents/gate-sdd-reviewer/rules/*.md` and `.claude/agents/_shared/reviewer-contract.md`, none with frontmatter, and a session here lists `gate-sdd-reviewer` alone | unchanged |

**The acceptance criteria this table does not carry.** AC3 and AC4 are two cases in `scripts/test-gates.sh`, each red before its guard existed. AC6 is `check-locks.py` reporting the same six pinned files, now `in .claude/agents, reviewers`, with the suite green. The second half of AC2, CI installing the CLI unpinned, was not exercised: the pull request's own `validate` run is the first.

**Where the figures in the READMEs come from.** `claude plugin details` on the "before" tree lists the three reviewers at ~100, ~90 and ~90 tokens always-on, which is the difference between ~1,325 and ~1,028 and the "about 100" a project's one installed reviewer adds. Their on-invoke costs, ~700, ~660 and ~720, sum to the "about 2,100". The ~5,900 for the rulebooks and the contract is older than this run and was not re-measured.

**What earlier records get wrong now.** `README.md` said ~1,300 tokens always-on for "thirteen skills and three reviewers", and that the rulebooks "are not registered components at all": the first figure is now ~1,000 and the second sentence was false until this branch. `docs/fidelity.md` said Antigravity "does not auto-discover arbitrary agent files on disk", which its plugin loader contradicts. The reviewer's C-7 named `agents/*/rules/*.md` and called the risk "phantom subagents"; in the plugin it was nine real registrations. All three are corrected on this branch.

**What this run does not support:** that a rulebook *with* frontmatter registers as an agent in a project's `.claude/agents/`. The guard and five documents say so, from Claude Code's behaviour in a plugin's `agents/` and from a project's frontmatter-less files not registering; the positive case in a project was not run. Nor what the Antigravity runtime does with the files its loader processes. `agy plugin validate` is a validator, and no Antigravity session was started. Which eight of the twelve files it counted was not established either. Whether a plugin-registered reviewer, invoked before `init`, fails on its missing contract or guesses a path was read from the reviewer's text and not run. And `.claude/CLAUDE.md` with a relative import was measured in this repository only, which is evidence for #239 and not an answer to it.

## What `claude plugin details` reports for 0.49.0 (#397)

**Run on 2027-01-02 (#397), Claude Code 2.1.358**, as `claude plugin details gate-sdd`, on a machine with gate-sdd 0.49.0 installed (`gate-sdd 0.49.0`, `Source: gate-sdd@gate-oriented-sdd`). The shipped paths on `main` at `f300e1f` do not differ from the `gate-sdd--v0.49.0` tag: `git diff --stat gate-sdd--v0.49.0..f300e1f -- skills reviewers hooks assets plugin.json .claude-plugin` prints nothing. The command printed `Skills (13)`, `Agents (0)`, `Hooks (2)  Stop, SessionStart` and `Always-on: ~741 tok`, and this table, in its own order:

| Skill | Always-on | On-invoke |
| :-- | --: | --: |
| `init` | ~70 | ~3.1k |
| `contract` | ~70 | ~1.4k |
| `design-doc` | ~60 | ~970 |
| `archive` | ~60 | ~740 |
| `roadmap` | ~40 | ~990 |
| `backlog` | ~60 | ~3.4k |
| `clarify` | ~60 | ~510 |
| `worklog` | ~50 | ~470 |
| `spec` | ~50 | ~1.8k |
| `prd` | ~60 | ~990 |
| `implement` | ~50 | ~2.5k |
| `sprint` | ~60 | ~1.6k |
| `northstar` | ~60 | ~820 |

The command calls the per-skill figures rounded and all of its counts estimates. The thirteen always-on figures sum to 750 against the ~741 it reports, so the READMEs write the total as ~740. The seven inception skills (`northstar`, `prd`, `design-doc`, `roadmap`, `backlog`, `sprint` and `contract`) sum to ~410.

**What this replaces in the READMEs.** "~1,000 tokens always-on" was the ~1,028 of the 2026-10-05 run above, and "~580" for the inception skills was set by #219 on 2026-09-30. Both READMEs now give ~740 and ~410, and name 0.49.0 as the version they were measured on.

**What it could not measure, and what the READMEs say instead.** The command lists what the plugin registers, and since #235 that is no agent. So it gives no figure for the three reviewers ("about 2,100" on invoke), for the description of the one reviewer a project installs ("about 100"), or for the rulebooks and the contract ("~5,900", which the section above already calls older than its run). The READMEs now state all three without a number, as "several thousand tokens" together. What was measured for that phrase is size on disk at `f300e1f`: the three reviewers are 7,524 bytes, their six rulebooks 15,382 and the contract 9,534, which is 32,440 bytes.

**The acceptance criteria this table does not carry.** AC1, AC2 and AC5 are sentences changed in both READMEs, and nothing mechanical reads them. They were read place by place: a word diff of each README against `f300e1f` shows the same six sentences changed in each, and nothing else. `check-readme-claims.py`, `check-markdown-fences.py` and `check-leakage.sh` pass on the result, `check-version-bump.py f300e1f` reports that no shipped file changed, and the suite printed 557 passed, 0 failed, 1 skipped under macOS `sh`, in the author's run and in the reviewer's.

### What this run does not support

- **That a session's context grows by ~741 tokens.** The figure is the command's projection. No session's usage was read.
- **A token count for the reviewers, their rulebooks or the contract.** Bytes on disk are not tokens, and no tokenizer was run over them.
- **Why the always-on figure fell from ~1,028.** Which change between the two runs moved it, in the skills' descriptions or in how the command counts, was not traced.
- **Antigravity.** Nothing was run there.

## The Claude Code gates from the plugin — V1 to V5 (#256)

**Run on 2026-10-06 and 2026-10-07, Claude Code 2.1.290 and Antigravity CLI 1.2.16**, before #256's spec was written, because its design rests on these and #245 listed them as undocumented. V1, V2 and V5 ran in scratch directories and touched no user-scope state. V3 and V4 ran against the maintainer's own user-scope install, with permission, and the state was restored afterward: the one project-scope entry the run created was uninstalled, and the marketplace clone was confirmed at the commit it started on.

**V1 — a plugin-shipped `Stop` or `SessionStart` hook runs with the project as cwd. Holds.** A scratch plugin with `"hooks": "./.claude-plugin/hooks.json"` in its manifest, whose `Stop` and `SessionStart` commands appended `pwd` and `$CLAUDE_PLUGIN_ROOT` to files, was loaded with `--plugin-dir` into a headless session (`claude -p --tools "" --strict-mcp-config --max-turns 1`) in a scratch git project. Both hooks fired once; both wrote the project directory as cwd and the plugin directory as `CLAUDE_PLUGIN_ROOT`. The manifest field with a path under `.claude-plugin/` was loaded, which is what the plugin now relies on.

**V2 — the same event defined by the plugin and by the project's `.claude/settings.json`. Both run.** The same session had a project-level `Stop` hook as well. It fired once, beside the plugin's. So the harness does not deduplicate, and `hooks/plugin-gate.sh`'s stand-down is what keeps a gate from running twice.

**V3 — a project-scope `#ref` pin under a marketplace name the user scope already knows. Ignored, and it cannot move the shared clone.** The user scope held `gate-oriented-sdd` unpinned with `"autoUpdate": true` and `gate-sdd@gate-oriented-sdd` installed at 0.22.0. A scratch project declared the same marketplace name with `#gate-sdd--v0.21.5` and enabled the plugin. A session there loaded the cached 0.22.0 (`Attempting to load skills from plugin gate-sdd default skillsPath: …/cache/gate-oriented-sdd/gate-sdd/0.22.0/skills`); the marketplace clone stayed at `ab518af`; no cache directory for 0.21.5 appeared; `known_marketplaces.json` did not change; `installed_plugins.json` gained a project-scope entry at the existing 0.22.0 path. `claude plugin install gate-sdd@gate-oriented-sdd --scope project` inside that project answered `already installed (scope: project)` and moved nothing. **Not run:** a machine where only the project declares the marketplace, pinned. That is the branch where a pin could act, and the README (#257) says so rather than guessing.

**V4 — two versions cached for one plugin id. Could not be produced.** Every scope entry for `gate-sdd@gate-oriented-sdd` pointed at the one cached 0.22.0, and the session loaded that path. The pin that would have produced a second version was ignored (V3), so which of two versions loads inside a project is unanswered here.

**V5 — Antigravity and `.claude-plugin/hooks.json`. Not seen, at the validator level.** A scratch copy of this repository's shipped tree, before: `agy plugin validate .` reports `hooks : skipped (not found)`. After adding `.claude-plugin/hooks.json` and the manifest's `"hooks"` field: the same line. With a root `hooks.json` as a control: `hooks : 1 processed`. The runtime loader's log line (`hooks_manager.go: loaded N named hooks …`) was not read, so this is the validator's view and not the loader's; `scripts/check-manifests.py` refuses a root `hooks.json` and a `hooks/hooks.json` either way.

### What this run does not support

Whether auto-update actually delivers a new plugin version to a project between sessions: the run installed and loaded, and never waited for an update. What a clone sees when the `enabledPlugins` prompt is declined, or the marketplace clone fails: that path was not run, and ADR-8 records it as a consequence rather than a measurement. Whether a gate run from the plugin behaves identically to the copy in every respect: `scripts/test-gates.sh` runs the wrapper against the real gates in fixtures, and the maintainer's next real session on a migrated project is the first live run. V3's unrun branch, above.

## What the install commands write, and V3's other branch (#257)

**Run on 2026-10-07, Claude Code 2.1.292**, for #257's README, which would otherwise have marked both as unverified. Every run used a plugins root of its own under a scratch directory (`CLAUDE_CODE_PLUGIN_CACHE_DIR`), and M1 to M2b an isolated `CLAUDE_CONFIG_DIR` as well, so no run read or wrote the maintainer's user-scope plugin state: their `known_marketplaces.json` and `installed_plugins.json` were last updated before the runs and unchanged after them.

**M1 — what the two install commands write. `marketplace add` declares without `autoUpdate`; `install --scope project` writes `enabledPlugins` and nothing else.** In a fresh config and an empty git project, `claude plugin marketplace add m0m0i/gate-oriented-sdd` printed `Successfully added marketplace: gate-oriented-sdd (declared in user settings)` and wrote `extraKnownMarketplaces.gate-oriented-sdd` with the GitHub source and no `autoUpdate` into user settings, and the same into `known_marketplaces.json`. `claude plugin install gate-sdd@gate-oriented-sdd --scope project` then printed `Successfully installed plugin: gate-sdd@gate-oriented-sdd (scope: project)`, wrote `{"enabledPlugins": {"gate-sdd@gate-oriented-sdd": true}}` as the project's whole `.claude/settings.json`, left user settings as they were, and cached 0.23.0. So the command does not stand in for the declaration `init` writes: it carries neither the marketplace nor `autoUpdate`.

**M2a — the settings form of a pin.** In a second fresh config, `claude plugin marketplace add 'm0m0i/gate-oriented-sdd#gate-sdd--v0.22.0'` wrote `"ref": "gate-sdd--v0.22.0"` inside the `source` object, in user settings and in `known_marketplaces.json`. The clone's HEAD was `336c663`, the commit tagged `gate-sdd--v0.22.0`, and `install` cached 0.22.0. That is the form a pin takes in any settings file.

**M2b — a project's declaration in an untrusted folder. Ignored, without a message.** A third fresh config, and a project whose `.claude/settings.json` declared the marketplace pinned to `gate-sdd--v0.22.0` with `"autoUpdate": true` and enabled the plugin. `claude plugin marketplace list` there did not list it, and `install --scope project` failed with `Plugin "gate-sdd" not found in marketplace "gate-oriented-sdd"`. With the folder's trust seeded in that config, a headless session ended at `Not logged in` before it reconciled anything; its debug log had reached `[reconcile] 1 marketplace(s): gate-oriented-sdd(install)`, and had logged `Skipped auto-recording gate-sdd@gate-oriented-sdd — enabled only by repo-authored settings`.

**M2c — V3's other branch: a pinned declaration on a machine that does not know the marketplace. Honoured, for the whole machine.** The maintainer's login, a fresh plugins root, `--setting-sources project,local` so that user settings were not read, and the same pinned declaration with `"autoUpdate": true` passed as `--settings`, in two headless sessions held open thirty seconds each. The first session's debug log: `[reconcile] 1 marketplace(s): gate-oriented-sdd(install)`, `git clone: url=git@github.com:m0m0i/gate-oriented-sdd.git ref=gate-sdd--v0.22.0`, `Added marketplace source: gate-oriented-sdd`, `Synced autoUpdate=true from settings for marketplace: gate-oriented-sdd`. `known_marketplaces.json`, which is one file per user, then recorded the source with its `ref` and `"autoUpdate": true`, and the clone's HEAD was `336c663`. The second session recorded the install at 0.22.0 (`Added gate-sdd@gate-oriented-sdd with scope user`); its cache directory was not yet populated when that session ended. With V3, the pin's effect depends on which declaration a machine met first: ignored where the name was known, and where it was not, recorded as that machine's registration, which the documentation says is not replaced by a later declaration of the same name ("Claude Code registers each marketplace it doesn't already know", `settings-reference`).

**`agy plugin` has no update command, at Antigravity CLI 1.2.16.** `agy plugin help` lists `list`, `import`, `install`, `uninstall`, `enable`, `disable`, `validate`, `link` and `help`. An Antigravity install is therefore refreshed by uninstalling and installing again, which no run here has done.

### What this run does not support

The trust dialog. M2c's declaration came from `--settings`, which needs no trust, and M2b's trusted session could not log in, so no run saw a trusted project's own `.claude/settings.json` reconcile a pinned marketplace. The documentation says a trusted project's entries are honoured and an untrusted one's ignored, and M2b observed the second half. Also not supported: a populated cache for M2c's install, which a third session or `/plugin` would have completed, and anything about auto-update actually delivering a version, which nothing here waited for.

## Where the plugin is, from the session's own shell (#263, #264)

**Run on 2026-10-08, Claude Code 2.1.293**, before #263's spec chose a mechanism, because #264 is a check that passes at turn end and fails in the shell `implement` and a reviewer use, and the documentation answers half of why. It says `CLAUDE_PLUGIN_ROOT` and the other path variables "aren't present in the environment of commands Claude runs through the Bash tool, in the main session or in a subagent" (`plugins/manifest-reference`). It lists `CLAUDE_ENV_FILE` for `SessionStart` hooks, but not among the variables a plugin's hooks receive. And it says `bin/` "at the plugin root [is] on the `PATH` of the Bash tool's shell while the plugin is enabled", with "claude.ai and Cowork don't install a plugin that has a top-level `bin/` directory" (`plugins/components`).

The method: a scratch plugin with a `SessionStart` hook, a `Stop` hook and one executable in `bin/`, loaded with `--plugin-dir` into headless sessions (`claude -p --setting-sources project,local --strict-mcp-config`, Bash and Agent allowed) in a scratch git project. `--setting-sources project,local` kept the user-scope install of this plugin from loading beside it. The `SessionStart` hook logged `CLAUDE_ENV_FILE` and appended one `export` to it; the `Stop` hook logged whether either mechanism had reached it.

**P1 — a plugin's `SessionStart` hook gets `CLAUDE_ENV_FILE`, and its export reaches every Bash command of the session. Holds.** The hook received `~/.claude/session-env/<session id>/sessionstart-hook-0.sh`. The exported value was present in the main session's Bash, and in the Bash of a general-purpose subagent spawned through the Agent tool. It was still present after a `cd` into a subdirectory, after `git worktree add` and a `cd` into the new worktree, and after a `cd` outside the project, which the tool reset to the project root.

**P2 — it survives `/compact` and `--resume`, and accumulates.** The session was resumed with `/compact`, then resumed again to read the variable. It was present. The `SessionStart` hook fired for each, and the file, kept across all three, held one copy of the line per `SessionStart`. `hooks/plugin-gate.sh` therefore appends only when the last line it wrote differs.

**P3 — a plugin's `bin/` is on the Bash tool's `PATH`, with the same reach.** The executable ran by bare name in the main session, in the subagent, and after each `cd` above.

**P4 — neither reaches a `Stop` hook.** The `Stop` hook found no executable on its `PATH` and no exported variable. At turn end the gate has `CLAUDE_PLUGIN_ROOT` (V1), so each of the two variables the checks read is set in exactly one of the two places. Observed in passing: that `Stop` hook ran with the subdirectory the Bash tool had last `cd`ed into as its cwd, not the project root. The gates anchor to `git rev-parse --show-toplevel` before anything else, so they are unaffected.

**The reproduction, at `9dd73bc`, in a scratch tree with `.steering/` and no hooks directory.** The 0.22.0 copy of `check-steering-anchors.sh`, taken from the cached 0.22.0 plugin, exited 1 (`cannot find gate-lib.sh in hooks/, .claude/hooks/ or .agents/hooks/`), with `CLAUDE_PLUGIN_ROOT` unset and with it set to the installed 0.23.1. The branch base's copy exited 1 in this session's own Bash, where neither variable is set, and 0 with `CLAUDE_PLUGIN_ROOT` set.

### What this run does not support

A mid-session `/reload-plugins` after an update. If it does not fire `SessionStart`, the env file keeps the old root until the next one, and ADR-9 records that as a limit. #265's R1 found the variable still unset after a reload and a resume, following an update from 0.23.1: unset rather than old. A person's own terminal, which neither mechanism reaches: there the checks say to set `GATE_SDD_HOOKS`. Whether two `SessionStart` hooks share one env file: the probe had one hook, and the file's name, `sessionstart-hook-0.sh`, suggests one file per hook. Whether `CLAUDE_ENV_FILE` stays available to plugin hooks in later versions, since that is measured here, not documented. The migration itself, which is the next section's.

## A Claude Code project installed before 0.23.0, migrated as #263 states it

**Run on 2026-10-08, Claude Code 2.1.293, gate-sdd at #263's branch (`229f19a`)**, on a real Python project of the maintainer's: uv, ruff, mypy and pytest, with GitHub Actions CI. Its `.claude/hooks/` held the four copied gate scripts, its settings ran them on `Stop` and `SessionStart`, and its `scripts/` held the 0.22.0 anchor check, byte-identical to the cached 0.22.0. Its `- Validators:` line is `ruff check`, `ruff format --check`, `mypy`, `pytest` and the anchor check. The work was done in a worktree on a new branch, opened as a draft pull request so that CI ran, and nothing was merged.

**M1 — before.** All five validators and `check-locks.py` exited 0.

**M2 — step 1 alone is #263, in a real project.** With the copies and their entries removed and the declaration written, the 0.22.0 anchor check exited 1 (`cannot find gate-lib.sh in hooks/, .claude/hooks/ or .agents/hooks/`), both with and without `CLAUDE_PLUGIN_ROOT`.

**M3 — steps 2 to 4, applied as written, found one gap.** Step 2 re-copied the two checks. It also refreshed `check-locks.py` and the reviewer contract, which both differed from the plugin's, and the lock still passed. Step 3 as first written turned CI red: the plugin checkout at `.gate-sdd/` sits inside the workspace, and the project's `ruff check` and `ruff format --check` walk the whole tree, so both failed on the plugin's own files, while its scoped `mypy` and `pytest` passed. A `.gitignore` entry fixed it, and `init` now says so. Step 4's search found four context files that the deletion made false: the agent context file and the development contract, which said the gates live in `.claude/hooks/`; a `.gitignore` comment, which listed that directory as committed wiring; and a steering paragraph naming `quality-gate.sh`, which made a claim 0.22.1 had already fixed. Each change was shown as a diff and agreed before the commit.

**M4 — live sessions, with the branch's plugin loaded.** The sessions ran as `claude -p --plugin-dir <this branch> --setting-sources local`. The migrated settings enable the installed 0.23.1, and `local` kept it out.
- At `SessionStart` the plugin's digest printed the project's facts, and the session's env file held exactly one `export GATE_SDD_PLUGIN_ROOT=…`, naming this branch's root.
- In the session's own shell `GATE_SDD_PLUGIN_ROOT` was set and `CLAUDE_PLUGIN_ROOT` unset, and all five validators exited 0 by hand.
- A general-purpose subagent ran the same five, plus `printenv`, and every result was the same.
- At the turn end after a valid source change, the transcript's `stop_hook_summary` shows the plugin's quality gate (2.7 s) and review gate running with no error.
- A second session planted an unused import. The turn end was blocked with ``Quality gate: a gating validator failed. … --- uv run ruff check F401 `os` imported but unused``, and after the revert the next turn end passed.

**M5 — the pull request's CI.** All five jobs were green. Both lint-and-test legs checked the plugin out at `.gate-sdd` (`ref: main`) and printed `check-steering-anchors: 5 of 7 anchor(s) resolved, none unreadable`, with ruff clean. The unreviewed-work job printed `… carries no spec … no review to demand`, which it can reach only after sourcing the library through `GATE_SDD_HOOKS`.

### What this run does not support

- **`init` as a skill.** An agent followed step 3's text, so detection, the interview and the skill's own reading of it did not run.
- **The installed plugin delivering the fix.** 0.24.0 was not released, so the branch was loaded with `--plugin-dir`, and no plugin update arrived between sessions.
- **Other installs.** No Antigravity or dual-target project was migrated, and neither was a project carrying a `- Mode:` line: this one predates it, and the document-set check was not added.

## Which settings a launch reads, and where its hooks run (#262)

**Run on 2026-10-08, Claude Code 2.1.293**, before #262's design. The stand-down in `hooks/plugin-gate.sh` reads the project's settings and resolves the paths they name, so it depends on which files Claude Code read and where it ran their hooks. The method: a scratch plugin and a scratch git project, each `Stop` hook logging `CLAUDE_PROJECT_DIR` and its cwd, in headless sessions (`claude -p --tools "" --strict-mcp-config --setting-sources project,local --plugin-dir <scratch plugin>`).

**L1 — the plugin's hook and the project's see one value. Holds.** Both saw `CLAUDE_PROJECT_DIR` set to the launch directory, and both ran with that directory as cwd. So the wrapper can resolve an entry's `$CLAUDE_PROJECT_DIR` to the value in its own environment.

**L2 — a launch below the git root reads three of the four files.** Launched from `sub/` of a git repository, Claude Code read `sub/.claude/settings.json`, `sub/.claude/settings.local.json` and the root's `.claude/settings.local.json`. It did not read the root's `.claude/settings.json`. Every hook ran with `sub/` as both cwd and `CLAUDE_PROJECT_DIR`. The control, launched from the root, fired the root's `settings.json` hook. The settings documentation says the shared file is read "from the session's primary working directory". That the local file is read at the root is measured, not documented.

**The consequence, at `37f86b7`.** The wrapper read the git root's two files and resolved a relative path from the root. A launch below the root could therefore stand the plugin down on a root `settings.json` entry Claude Code never ran, and with the plugin enabled at user scope no gate ran. Since #262 the wrapper reads L2's files, and resolves a relative path from the directory the hook started in. That is not always `CLAUDE_PROJECT_DIR`: P4 above saw a plugin's `Stop` hook run in the subdirectory the Bash tool had last `cd`ed into. The wrapper resolves from there on the inference that the project's own hook starts in the same directory, so its shell resolves the entry's path from there too.

### What this run does not support

- **A worktree session.** The hooks documentation says `CLAUDE_PROJECT_DIR` "stays put" at the session's start. Not measured here.
- **A project hook's cwd after a Bash `cd`.** P4 saw a plugin's hook follow the `cd`, and no project settings hook was measured there. If the project's hook stays at the launch directory, resolving from the start directory finds nothing the entry runs, and both gate sets run: the noisy direction.
- **The wrapper in a live session.** The probe's hooks only logged. `scripts/test-gates.sh` holds the wrapper to these results in fixtures, under "plugin-gate stands down on an entry that names the copy through `$CLAUDE_PROJECT_DIR`, and on nothing less" and "plugin-gate reads the settings a launch below the git root reads, and resolves from where it was launched".
- **Later versions.** That the root's `settings.local.json` is read below the root is measured on one version, not documented.
- **User and managed settings**, which the wrapper does not read.

## Auto-update, the desktop app, and what a reload reruns (#265)

**Observed on 2026-10-07, and measured on 2026-10-08 and 2026-10-09, Claude Code 2.1.292 and 2.1.293**, on the maintainer's machine. #265 recorded that 0.23.0 did not arrive by auto-update and left the cause unmeasured. Nothing was installed, updated or refreshed to measure it: the by-hand updates in U1 and R1 were made in the course of other work, and are recorded as observed. The sources are `~/.claude/plugins/known_marketplaces.json` and `installed_plugins.json`, the marketplace clone's reflog, `ps eww` on running Claude Code processes, the timestamps and `entrypoint` field of the session transcripts under `~/.claude/projects/`, and V3's debug log, which survived in a scratch directory. The maintainer's by-hand update of 2026-10-09 02:22, after U4's reading, re-cloned the marketplace, so its reflog no longer shows the positions U1 and U4 give. All times are UTC. The pass is read against its documentation: "In an interactive session, after you send your first message, Claude Code waits a random delay of up to ten minutes. It then refreshes every marketplace with auto-update on and updates the plugins installed from them on disk", and the new versions "load on your next launch" (`plugins/loading`).

**U1 — 0.23.0 did not reach the machine for three hours.** The `gate-oriented-sdd` marketplace is declared in user settings with `"autoUpdate": true`. Its `lastUpdated` was 2026-10-06 21:46:14, written by V3's `claude plugin install gate-sdd@gate-oriented-sdd --scope project` at 21:46:03. An install named as `<plugin>@<marketplace>` refreshes that marketplace first, and the refresh "doesn't depend on the marketplace's auto-update setting or on `DISABLE_AUTOUPDATER`" (`plugins/loading`), so it was not a pass. V3 records the session before the install as leaving `known_marketplaces.json` unchanged, and the install as moving nothing, which holds for the clone and the installs: only `lastUpdated` moved. 0.23.0 (#256) merged at 2026-10-07 03:25:07, and its release was published at 03:29:59. A terminal session on 2.1.292, whose first message was at 06:37:28, found the marketplace clone at the commit before the merge and both installs, user scope and one project scope, at 0.22.0. From 06:42:07 it ran `claude plugin marketplace update gate-oriented-sdd`, then `claude plugin update gate-sdd@gate-oriented-sdd`, and the same with `-s project` in the other project, which moved both to 0.23.0. `update` printed `Restart to apply changes.`

**U2 — a session the Claude desktop app starts runs no pass.** On 2026-10-08, `ps eww` on three Claude Code processes the desktop app had started, one per Code-tab session at 2.1.293, found `DISABLE_AUTOUPDATER=1` and `CLAUDE_CODE_ENTRYPOINT=claude-desktop` in each environment. A `claude` started in a terminal had neither. Neither variable is set in the shell profiles or in user settings, so the app sets them. The documentation says that under `DISABLE_AUTOUPDATER=1` "the whole pass is off … unless you also set `FORCE_AUTOUPDATE_PLUGINS=1`" (`plugins/loading`), and describes `FORCE_AUTOUPDATE_PLUGINS` as "Set to `1` to force plugin auto-updates even when the main auto-updater is disabled via `DISABLE_AUTOUPDATER`" (`env-vars`). V3's debug log comes from a headless 2.1.290 run started in a desktop session's shell, which carries that session's environment. It has `Plugin autoupdate: skipped (auto-updater disabled)`. The desktop session that measured this sent its first message at 2026-10-08 09:38:46, and no marketplace was refreshed in the ten minutes after it, or by 2026-10-09 02:12.

**U3 — a terminal session's pass, seen once.** On 2026-10-08 `lastUpdated` moved to 08:52:24 for `claude-plugins-official` and to 08:52:28 for `gate-oriented-sdd`. Those are the two marketplaces with auto-update on, the first by its default and the second by the declaration, and the two with it off kept theirs. A terminal session whose process started at 08:42:48 had sent its first message at 08:44:31, 7.9 minutes before, and the transcripts show no other terminal session typing in those ten minutes. Nothing newer than the installed 0.24.0 had been released, so the pass refreshed and installed nothing.

**U4 — no session that runs a pass started in #265's window, or in 0.24.1's.** From 0.23.0's release to 06:37:28, every typed message in the transcripts came from a desktop session (U2). The observing session's own pass was due within ten minutes of its first message, and its by-hand update came 4.7 minutes in. 0.24.1 was published at 2026-10-08 09:31:08. At 2026-10-09 02:12, the marketplace clone and the user-scope install were still at 0.24.0, with `lastUpdated` still at 08:52:28. Every session that had typed since the release was a desktop session, or U3's terminal session, whose pass had already run. The maintainer then updated by hand.

**R1 — neither `/reload-plugins` nor the resume after it set `GATE_SDD_PLUGIN_ROOT`.** A terminal session on 2.1.293 had started under 0.23.1, whose hook writes no such variable. From 2026-10-08 04:57:39 it ran `claude plugin marketplace update` and `claude plugin update`, which moved the user scope to 0.24.0. A headless session started at 04:58:24 printed the variable as the 0.24.0 root. The maintainer ran `/reload-plugins` in the first session at 05:36:29, and that process exited after 05:37:53. A new process resumed the session at 08:27:23. The transcript records no `SessionStart` hook output for the resume, though it does for the session's start. At 08:27:45 the resumed shell had the variable unset. P2 kept the env file across a resume, so a line written by either step would have reached that shell, and neither wrote one. The resume is the unexpected half, since P2 saw `SessionStart` fire on one.

### What this run does not support

- **A pass installing a new version.** U3's pass found nothing newer, so the #256 section's open item on auto-update delivering a version stays open, and so does the **Still to verify** item on an update arriving between sessions.
- **`FORCE_AUTOUPDATE_PLUGINS=1`**, and from which place it reaches the pass: the process environment, a settings file's `env`, or neither. That is #274, answered for the process environment and a `--settings` `env` block by F1 and F2 below.
- **A headless session that nothing disables.** V3's log shows a headless run evaluating the pass. Whether one runs it without the variable was not seen.
- **The desktop app elsewhere.** One machine on macOS, with the app's Claude Code at 2.1.293, and a 2.1.290 CLI started from a desktop session's shell, by V3's log.
- **A session that left no transcript** under `~/.claude/projects/`. U3 and U4 could not see one.
- **Which of R1's two steps should have set the variable.** The reading came after both. Whether its resume fired `SessionStart` at all, against P2, was not seen.
- **R1 between two versions that both write the variable.** There the env file would name the old root, as ADR-9 expected. Not run.

## `FORCE_AUTOUPDATE_PLUGINS=1`, and from where it reaches the pass (#274)

**Measured on 2026-10-10, Claude Code 2.1.294, the terminal CLI, started from a desktop-app session at 2.1.295**, on the maintainer's machine, and F3 on the maintainer's second machine, from readings pasted into this session. The session's own process carried `CLAUDE_CODE_ENTRYPOINT=claude-desktop` and `DISABLE_AUTOUPDATER=1` (`ps eww`, as U2), and its Bash printed both. Every run below is a headless `claude -p` started from that shell, so it inherited the app's variable, which is V3's shape: a CLI started from a desktop session's shell, not a session the app launched. Each run had its own plugin root through `CLAUDE_CODE_PLUGIN_CACHE_DIR`, where `known_marketplaces.json` and `installed_plugins.json` also land, and `--setting-sources project,local` kept user settings out; the machine's own `~/.claude/plugins/` files kept their 2026-10-09 timestamps throughout. The pass is read against the documentation the #265 section quotes, and its decision from `--debug-file`: `Plugin autoupdate: skipped (auto-updater disabled)` at startup when the variable reaches it, and otherwise nothing until `Plugin autoupdate: checking installed plugins` when the pass starts. All times are UTC.

**F1 — the check at startup.** Five one-turn runs with `--tools ""`. With the shell's environment and nothing else, at 00:38:38 and again at 00:41:27 with the root already populated: `Plugin autoupdate: skipped (auto-updater disabled)`. With `--settings '{"env":{"FORCE_AUTOUPDATE_PLUGINS":"1"}}'` at 00:38:42, with `FORCE_AUTOUPDATE_PLUGINS=1` in the process environment at 00:38:49, and with `DISABLE_AUTOUPDATER` unset at 00:38:55: no `Plugin autoupdate` line of any kind, each process having exited within seconds.

**F2 — the pass, in sessions held open.** Three runs started at 00:41:31, each held open twelve minutes by an open stdin in `--input-format stream-json` mode, each declaring the marketplace with `"autoUpdate": true` and enabling the plugin through `--settings`. Each cloned the marketplace into its root between 00:41:33 and 00:41:36 (`git clone … ref=default`, `Added marketplace source: gate-oriented-sdd`, `Synced autoUpdate=true from settings for marketplace: gate-oriented-sdd`) and wrote `known_marketplaces.json` with `"autoUpdate": true` and that time as `lastUpdated`. `installed_plugins.json` stayed `{"plugins": {}}` in all three: the headless install installed the marketplace and not the plugin. Control, with the shell's environment: `skipped (auto-updater disabled)` at 00:41:32 and nothing after, through 00:53:31. `FORCE_AUTOUPDATE_PLUGINS=1` in the process environment: no skip line, then `Plugin autoupdate: checking installed plugins` at 00:44:06, 2.6 minutes after the first message. The same in `--settings` `env`: no skip line, then the same line at 00:45:25, 3.9 minutes after. Nothing followed that line in either log, and neither root's `lastUpdated` moved: with no plugin installed there was nothing to update, and whether the pass refreshes a marketplace with none was not seen.

**F3 — a session the desktop app itself started, with the line in the project's local settings. The pass ran.** On the maintainer's second machine, a MacBook Air, later on 2026-10-10, from readings the maintainer pasted; nothing on it was run from here. Its `known_marketplaces.json` entry for `gate-oriented-sdd` had no `autoUpdate` field, the shape M1 records for a registration made by `marketplace add`, so the pass would have skipped the marketplace there whatever the variables said: a second cause on that machine, beside the app's, and the one the 2026-10-09 work log said to look for. Before 08:07 the maintainer set `"autoUpdate": true` on the entry in user settings and wrote `{"env": {"FORCE_AUTOUPDATE_PLUGINS": "1"}}` to the checkout's gitignored `.claude/settings.local.json`. A terminal `claude` session (2.1.296, transcript `entrypoint` `cli`) was started in the checkout first, by mistake: its Bash printed `FORCE_AUTOUPDATE_PLUGINS=1` and neither of the app's two variables, its first message was at 08:07:15, and `lastUpdated` moved to 08:08:27, 72 seconds later, which is a terminal session's pass, the second seen after U3, and the local file's `env` reaching a session. The maintainer exited it, read 08:08:27 as the baseline, and started a session from the Claude desktop app's Code tab in the same checkout. Its transcript records `version` 2.1.295 and `entrypoint` `claude-desktop`; its Bash printed `CLAUDE_CODE_ENTRYPOINT=claude-desktop`, `DISABLE_AUTOUPDATER=1` and `FORCE_AUTOUPDATE_PLUGINS=1`, and `claude --version` there gave the terminal CLI on PATH, 2.1.296. Its first message was at 08:09:17. At 08:29:56 `lastUpdated` read 08:20:46, 11 minutes 29 seconds after that message, with no other session on the machine. So with the line in the project's local settings file, a session the app itself starts runs the pass. The delay is 89 seconds past the documented "up to ten minutes" after the first message; whether the clock starts at the send or at the end of the first turn, which ran a command, is not documented and was not isolated.

### What this run does not support

- **The ten-minute figure.** F3's pass came 11 minutes 29 seconds after the first message, past the documented delay, on one machine and once. What the clock counts from is not documented.
- **The committed project file.** `--settings` is the layer F1 and F2 measured, and the checkout's `.claude/settings.local.json` is F3's. The template writes `.claude/settings.json`, which the documentation applies the same way, from project and local settings after trust, or at startup in `-p` mode (`settings-reference`); a session reading the line from the committed file was not run.
- **A pass installing a newer version.** F3's refreshed the marketplace with nothing newer than 0.24.1 released, and the isolated roots had no plugin at all, so the #256 section's item on delivery stays open.
- **The transcript's `entrypoint` field as a source.** It is inherited: F1 and F2's runs, the terminal CLI started from a desktop session's shell, are recorded as `claude-desktop`. U4 read that field to classify the sessions of #265's window, so a terminal CLI started from a desktop session's Bash would have counted there as a desktop session.
- **The opt-out**, a local file's `"0"` outranking the project's `"1"`: documented precedence, not run.
- **Other spellings** of the disabling variables. The desktop app sets `1`, which is what was run; `hooks/plugin-gate.sh` reads the documented spellings only.
- **Other versions and platforms.** Two machines on macOS: 2.1.294 for F1 and F2 and 2.1.295 for the session they were started from; for F3 the app's copy 2.1.295 and the terminal CLI 2.1.296.

## How a consumer's `CLAUDE.md` brings `AGENTS.md` into a session (#239)

**Run on 2026-10-12, Claude Code 2.1.296**, in two scratch projects outside any repository with a `CLAUDE.md` above them. Each was a fresh `git init` with the same `AGENTS.md`, which stated two facts no other file states. `claude -p --tools "" --strict-mcp-config --model sonnet --output-format json` ran with `--settings` set to `disableAllHooks` and `agents-md@builtin`'s `instructionFiles` pinned to `claude-md-or-agents-md`, the default. With no tools and no MCP server, an answer can only come from what loaded at start. Both runs answered in one turn.

| Root `CLAUDE.md` | Q1 | Q2 |
| :-- | :-- | :-- |
| `@AGENTS.md`, the form `init` step 3 now writes | answered from `AGENTS.md` | answered from `AGENTS.md` |
| one line of prose linking `AGENTS.md` | `NOT-IN-CONTEXT` | `NOT-IN-CONTEXT` |

The prose run explained itself: the project's `CLAUDE.md` only points to `AGENTS.md`, whose contents were not loaded. This is #237's measurement of this repository's `.claude/CLAUDE.md` (`@../AGENTS.md`), repeated in the shape a consumer gets: a root `CLAUDE.md` importing a root `AGENTS.md`.

**Antigravity CLI 1.3.3, the same day, run by the maintainer.** It used the same question, with different facts, in scratch `git init` projects under the system temp directory, each with an agy session started inside it. The prompt forbade tools, and each answer named its source file.

| Root `GEMINI.md` | Q1 | Q2 |
| :-- | :-- | :-- |
| the two facts written in it, the positive control | answered, from `GEMINI.md` | answered |
| a symlink to `AGENTS.md`, the form `init` step 3 now writes | answered, from `GEMINI.md` | answered |
| `@AGENTS.md` | `NOT-IN-CONTEXT` | `NOT-IN-CONTEXT` |
| one line of prose linking `AGENTS.md` | `NOT-IN-CONTEXT` | `NOT-IN-CONTEXT` |
| absent, `AGENTS.md` only | `NOT-IN-CONTEXT` | `NOT-IN-CONTEXT` |

Antigravity expands no import, follows no prose pointer, and reads no project `AGENTS.md` on its own, so the import that works on Claude Code loads nothing there. One run's source line also named a rule at a path that does not exist on the machine, outside the scratch project; the positive control rules out a session that never loaded the project, and nothing else was learned about that path.

**What these runs do not support:** that an `init` run writes either form. The skill now says to, and `check-skill-contracts.py` pins both sentences, but no `init` has run since. Nor do they show that agy's answers involved no tool call: the prompt forbade tools, but no tool-disabling flag was used.

## A `Stop` hook past its timeout, on Claude Code (#304)

**Run on 2026-10-16, Claude Code 2.1.300**, for #304's spec, as four headless probes of a scratch plugin's `Stop` hook. The issue had measured the same question on 2026-10-15 with settings hooks; these use a plugin hook, the form the gates have shipped in since 0.23.0. Beside A5 below, which is Antigravity's answer, this is Claude Code's. The spec's Reproduction and its second clarification are where the probes were first written down.

- **H1 — the kill.** With `"timeout": 2`, the hook got SIGTERM at +2 s and SIGKILL about 1.5 s later, and both reached its whole process group: a grandchild with its descriptors on `/dev/null` died too. The debug log reads `timed out after 2000ms` and then `Hook Stop (Stop) cancelled`, and the result was `success` with `num_turns` 1.
- **H2 — a block written as it is killed.** A block written from a `TERM` trap at that moment, as stderr text, `{"decision":"block"}` and exit 2, is captured in the debug log and discarded, and the turn still passes. The hooks documentation says `"onFailure": "block"` has no effect on `Stop`, so no setting turns the timeout into a block.
- **H3 — the hook is not told its timeout.** Its stdin carries no timeout field, so a gate cannot learn its deadline from the harness, and reads it from the hook files itself.
- **H4 — a longer timeout is honoured.** A plugin `Stop` hook ran 615 s under a larger `timeout`, past the 600 s that is Claude Code's default for a command hook.

So on Claude Code, as on Antigravity, a gate that has no verdict by its `timeout` ends the turn as a pass, and a block it writes once the harness has begun the kill is lost. #304 gives each gate a deadline of its own, never later than 10 s before the shortest `timeout` it can see, and `scripts/test-gates.sh` asserts the elapsed time of each cut-off rather than reproducing the harness's kill.

### What this run does not support

- **Antigravity above A5.** Only a kill at a 1 s `timeout` is run there. Whether a `timeout` of 120 s, 180 s or 600 s is honoured, whether its SIGKILL reaches the hook's process group, and whether its continuation cap (A4) resets after a tool call are not exercised; each needs a trusted-folder fixture.
- **What an interactive session shows** for a timed-out `Stop` hook. The probes were headless, where the timeout appeared only in the debug log.
- **Other platforms.** macOS only.

## Antigravity CLI 1.3.3 verification — A1–A14 run sheet (2026-10-11)

**Run on 2026-10-11, Antigravity CLI 1.3.3**, executing the run sheet from [`docs/reviews/2026-10-11-antigravity-checklist.md`](./reviews/2026-10-11-antigravity-checklist.md). All headless turns ran as `agy -p` with `--dangerously-skip-permissions` inside an isolated scratch git fixture outside this checkout (`~/agent-work-dir/gate-sdd-agy-fixture`), explicitly trusted, with `ANTIGRAVITY_*` calling environment variables stripped so nothing was inherited from the outer agent session. The scratch fixture layout reproduced `init`'s Antigravity layout (`.agents/hooks.json` rendered from `hooks/templates/antigravity.hooks.json`, hook scripts copied into `.agents/hooks/`). Plugin tests (A10, A11, A12) ran via temporary local plugin installation and were verified and uninstalled back to baseline. Note: Antigravity IDE has been discontinued and was excluded from the target matrix per maintainer guidance; all checks target the CLI (`agy`).

**A1 — Does a gate block at all? Observed (matches review).** On branch `9-probe` with a spec `.specs/9-probe/spec.md` with all tasks checked and no `.review-receipt`, the `Stop` gate (`review-gate.sh`) ran and exited with code 2. In `agy.log`: `failed to call custom stop hook: ... exit status 2`. The model never saw the block reason, the hook output was discarded, and the turn terminated normally with `status: SUCCESS`. A non-zero exit code on Antigravity is treated as a failed hook execution, not a block request; the gate completely fails open.

**A2 — Does exit 0 plus JSON block? Observed (matches review).** In the same fixture with `|| true` appended to the `Stop` gate command so that it exits 0, `review-gate.sh` output `{"decision": "continue", "reason": "..."}` on stdout. `agy` re-entered the agent loop and injected the reason as a system prompt, causing the model to act on the block reason. Additionally tested `{"decision": "block", ...}`, which is also honoured as a blocking signal by `jsonhook__`. Exiting 0 is strictly required on Antigravity for hook JSON output to be evaluated.

**A3 — Conversation ID injection. Observed (matches review).** Inspected the environment and stdin of hook processes during execution. `ANTIGRAVITY_CONVERSATION_ID` is present in the hook process environment (e.g. `d0ec2e48-8df0-4b5b-b9d9-24bdfb7e52a5`). In addition, `conversationId` is provided in the JSON payload passed to stdin on both `PreInvocation` and `Stop` hooks.

**A4 — The Stop continuation cap. Observed (matches review).** A `Stop` hook returning `{"decision": "continue", "reason": "still blocked <n>"}` on every turn was driven in the fixture. Exactly 10 continuation turns (`executionNum` 0 through 9) were executed. On the 10th attempt, `agy` stopped re-entering the loop and terminated the turn with `status: SUCCESS`. The continuation ceiling is 10 by default (`max_stop_hook_continuations`); once hit, the gate fails open.

**A5 — Hook timeout behavior. Observed (matches review).** Configured a `Stop` hook with `sleep 10; printf '{"decision":"continue","reason":"late"}'` and `"timeout": 1`. After 1 second, the hook process was terminated via SIGKILL (`signal: killed`). In `agy.log`: `failed to call custom stop hook: ... signal: killed`. The hook output was discarded and the turn completed with `status: SUCCESS` (fails open). Claude Code does the same with a TERM and then a KILL, H1 to H4 in the #304 section above.

**A6 — Steering digest delivery timing. Observed (matches review).** Probed `PreInvocation` input across turns. The initial turn of a session carries `invocationNum: 0`. The implementation in `hooks/steering-digest-antigravity.sh` checked `[ "$turn" != 1 ] && exit 0`, which caused it to skip initial turn 0 and deliver the steering digest only on the first continuation turn (turn 1).

**A7 — Post-compaction context re-injection. Not exercised.** CLI compaction requires a session exceeding the context window limit (>100k–200k tokens), which was not reachable in a short automated verification turn without excessive token expenditure.

**A8 — Reviewer subagent discovery. Observed (matches review).** Tested `agy agents` in the fixture with `.agents/agents/ts-reviewer.md` using both comma-separated `tools: Read, Grep, Glob, Bash` and YAML list `tools: [Read, Grep, Glob, Bash]`. Neither file is registered or listed by `agy agents`; workspace-level `.agents/agents/*.md` files are not discovered by the CLI runtime (only global/plugin agents such as `flutter_a11y_agent` appear). Furthermore, tool names from Claude Code (`Read`, `Grep`, `Glob`, `Bash`) do not map to Antigravity tools (`view_file`, `grep_search`, `run_command`). *On CLI 1.5.18 and 1.5.20, `agy agent` (`agy agents`) still lists global and plugin main agents only, while workspace `.agents/agents/<name>.md` files with `subagent: true`, `mainAgent: false`, and `tools: [read_file, run_command, manage_task]` auto-discover at session start for `invoke_subagent` — measured in the #362 section below.*

**A9 — Relative path resolution in subagents. Observed (matches review).** The shipped reviewer instructions direct the reviewer subagent to read `rules/types-and-style.md`, `rules-lock.json`, and run `shasum -a 256 rules/...`. When invoked with the project root as working directory, these relative paths fail with `No such file or directory`, as the actual files reside under `.agents/agents/<reviewer>/rules/`.

**A10 — Rules discovery in plugins. Observed (matches review).** Installed `gate-sdd` as a plugin into `~/.gemini/config/plugins/gate-sdd/` via `agy plugin install`. Ran a session in an unrelated scratch project. The session transcript confirmed that Antigravity's plugin loader auto-discovers `rules/*.md` and unconditionally injects `RULE[~/.gemini/config/plugins/gate-sdd/rules/AGENTS.md]` into `<user_rules>` in every project across the machine. Because `rules/AGENTS.md` is a symlink to this repository's own `AGENTS.md`, instructions intended solely for contributors to `gate-oriented-sdd` leak into consumer sessions.

**A11 — Plugin install destination. Observed.** Executed `agy plugin install ~/github-clone-dir/gate-oriented-sdd`. The plugin was installed into `~/.gemini/config/plugins/gate-sdd/`. The directory `~/.gemini/antigravity-cli/plugins/` does not exist on this system.

**A12 — Plugin-shipped hooks. Observed (matches review).** Created a test `hooks.json` inside `~/.gemini/config/plugins/gate-sdd/` registering `PreInvocation` and `Stop` hooks. In an unrelated project, both hooks fired. In the probe log: `CWD` was the plugin directory (`~/.gemini/config/plugins/gate-sdd/`), not the consumer workspace. `workspacePaths` was passed in JSON on stdin (`["/tmp/unrelated-consumer-project"]`). Plugin-shipped hooks fire globally, but must read `workspacePaths` from stdin rather than relying on `pwd`.

**A13 — PostToolUse execution. Observed (matches review).** Configured a `PostToolUse` hook with `matcher: ".*"`. The hook executed synchronously after every tool call. Stdout must be `{}`; returning non-empty content or non-zero exit does not block the turn (observe-only). It shares a single `"enabled": true` switch with the gating hooks in `antigravity.hooks.json`. *Since #324 the fast check has a group of its own, measured on CLI 1.4.7 in the #324 section below, where a passing check's plain stdout is also shown to fail the parse.*

**A14 — Control characters in hook JSON output. Observed (matches review).** A `Stop` hook returning a `reason` containing an unescaped horizontal tab (`\t`) was tested. In `agy.log`: `failed to unmarshal result from hook ... via protojson: proto: syntax error: invalid character '\t' in string`. The unmarshaling failed, the hook result was dropped, and the turn ended with `status: SUCCESS` (fails open). At the time, `hooks/gate-lib.sh`'s `_gate_json_escape` handled only `\` and `"`. *#282 added tab and CR, and #302 replaced the list with an escape by rule: every control byte, and invalid UTF-8 as `\ufffd`. The #302 section below shows a raw ESC dropped the same way on CLI 1.4.7, and the new escape's block honoured.*

## The fast check's group and matcher, on Antigravity CLI 1.4.7 (#324, #330)

**Run on 2026-10-26, Antigravity CLI 1.4.7**, before #324's template changed. R0 alone ran on 1.4.0: its start spawned the CLI's background updater, and every later run's `agy.log` reports `Language server version: 1.4.7`. R7 repeats R0's shape on 1.4.7. They test what the spec's design rests on. Every turn was headless: `agy --sandbox --mode accept-edits --effort low -p`, in a `mktemp -d` project under a folder `trustedWorkspaces` already listed, with `ANTIGRAVITY_CONVERSATION_ID` unset. The prompt asked for a read, a write, and in some runs an edit, with no shell command.
- **The project's hooks file:** `.agents/hooks.json` was hand-rendered with `{{HOOKS_DIR}}` set to `.agents/hooks`, in the shape each run names.
- **Stand-ins:**
  - The `Stop` entries ran stand-ins named `quality-gate.sh` and `review-gate.sh`. Each logged its call and stdin, blocked once with `{"decision":"continue",…}`, and passed after.
  - The `PreInvocation` entry ran a stand-in that logged each call.
  - The fast check printed to stdout, appended a line to a log, and exited 1, unless a run says otherwise.

What blocking does is A2's finding above; these runs show which hooks fire, and what Antigravity makes of each one's stdout.

| Run | The file | Observed |
| :-- | :-- | :-- |
| R0 | `main`'s shape: one `gate-sdd` group, the fast check bare on `".*"` | It fired after the read and after the write. Each time, `agy.log` has `post-tool hooks failed for step <n>: JSON hook "jsonhook__gate-sdd_PostToolUse_0_0" failed: command failed: exit status 1`. Both stand-in gates blocked, one after the other, and the digest fired. |
| R7 | R0, with a fast check that prints `All checks passed!` and exits 0 | Fired after the read and the write. Each time, `failed to unmarshal result from hook jsonhook__gate-sdd_PostToolUse_0_0 via protojson: All checks passed!: proto: syntax error (line 1:1): invalid value All`. This is #324's report, reproduced. |
| R1 | Two groups: `gate-sdd` with the digest and both gates; `gate-sdd-fast-check` with the fast check wrapped as `( … ) 1>&2; echo '{}'` on the hooks page's names, `write_to_file\|replace_file_content\|multi_replace_file_content` | The file loaded: `loaded 4 named hooks from 2 hooks.json file(s)`, against R0's 3, so a named group is what that line counts. Both gates blocked and the digest fired. **The fast check never ran**, after the write either. |
| R2 | R1 with `"enabled": false` on `gate-sdd-fast-check` | Both gates blocked and the digest fired. The fast check did not run, but it had not run in R1 either, so R2 showed nothing about the switch. R6 repeats it with a matcher that fires. |
| R3 | R1 with the matcher `".*"`, and a fast check that saved its stdin | Ran after both calls, with no line in `agy.log`, so `{}` with exit 0 is accepted. The stdin's `toolCall.name` was `read_file` for the read and `write_file` for the write. |
| R4 | R3, with a prompt to edit one file and to make two non-adjacent edits in another in one call | The edit was `edit_file`, with args `Path`, `Target` and `Replacement`. The model made no multi-edit. It quoted `edit_file`'s rule, "Use this tool for a single contiguous block of edits. To edit multiple non-adjacent regions, make separate calls", and said no tool makes several edits in one call. |
| R5 | R3 with the matcher `write_file\|edit_file\|write_to_file\|replace_file_content\|multi_replace_file_content` | Ran after `write_file` and `edit_file`, not after `read_file`. No hook error. |
| R6 | R5 with `"enabled": false` on `gate-sdd-fast-check` only | The fast check ran after nothing. Both gates still blocked (3 and 2 calls, as in every run), and the digest fired. |

**What this settles for #324's spec.** On 1.4.7, and for R0's failure on 1.4.0 as well:
- A hooks file can hold several named groups, and `enabled` belongs to a group. A group switched off leaves the others running.
- On CLI 1.4.7, `PostToolUse` stdout must parse as JSON, whatever the exit code, or the call is logged as failed. `{}` with exit 0 is clean.
- The CLI's write tools are `write_file` and `edit_file`, not the names the hooks page gives. A matcher of only the documented names runs nothing, and nothing says so.

**Not run:**
- The real gates. Their blocking on Antigravity is the #282 runs and A2.
- Whether the matcher is anchored, which no tool name here could tell.
- A `PostToolUse` error's effect on the model, beyond the log line.
- The IDE, which is discontinued.

## What a `Stop` block may hold, and the harness marker, on Antigravity CLI 1.4.7 (#302)

**Run on 2026-10-27, Antigravity CLI 1.4.7** (`agy.log`: `Language server version: 1.4.7`), before #302's code changed. The setup is the #324 section's: one headless turn per run, `agy --sandbox --mode accept-edits --effort low -p`, in a fresh `mktemp -d` project under the trusted folder, with `ANTIGRAVITY_CONVERSATION_ID` and `ANTIGRAVITY_AGENT` unset. The prompt asked for one file write and no shell command.
- **The project's hooks file:** one `gate-sdd` group holding one `Stop` entry, `cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)"; <command>`, with the command each run names.
- **The stand-in:** it counted its calls, saved its stdin, and logged the `GATE_SDD_HARNESS` it saw. On its first call it printed a fixed verdict, byte for byte, and exited 0. After that it printed nothing and exited 0. Each verdict's reason ended with an instruction to write `seen.txt` holding a word of that run's own, so the file shows the model read the reason.

| Run | The verdict, and the command | Observed |
| :-- | :-- | :-- |
| P1 | `{"decision":"continue","reason":"<ESC>[31mFAIL<ESC>[0m …"}` with raw ESC bytes, as today's escape prints a coloured validator line; `sh .agents/hooks/stop.sh` | **Dropped.** `agy.log`: `failed to call custom stop hook jsonhook__gate-sdd_Stop_0_0: failed to unmarshal result from hook jsonhook__gate-sdd_Stop_0_0 via protojson: … proto: syntax error (line 1:33): invalid character '\x1b' in string`. The stand-in ran once, no `seen.txt` was written, and the turn ended with `status: SUCCESS`. A14's fail-open, for ESC, on 1.4.7. |
| P2 | The same reason written as `\u001b[31mFAIL\u001b[0m`, then `\ufffd`, raw `日本語` as UTF-8, and `\r\n`; `sh .agents/hooks/stop.sh` | **Honoured.** No hook error. The stand-in ran twice, and the model wrote `seen.txt` with the run's word. |
| P3 | A plain ASCII reason; `GATE_SDD_HARNESS=antigravity sh .agents/hooks/stop.sh` | **Honoured, and the marker arrived.** The stand-in logged `antigravity` on both calls. It ran twice, and the model wrote `seen.txt`. |

The `Stop` hook's stdin on 1.4.7 is one JSON object with `artifactDirectoryPath`, `conversationId`, `error`, `executionNum`, `fullyIdle`, `lastUserInput`, `modelName`, `terminationReason`, `transcriptPath` and `workspacePaths`. It names no harness, so the marker is still the gate's one sure source.

**What this settles for #302's spec.** On 1.4.7, a raw control byte in a `Stop` reason still turns a block into a pass, with nothing but a log line to show it. `\u00XX`, `\ufffd` and raw valid UTF-8 parse. A variable set on the hook's command reaches the gate.

**End to end, the same day, after the code changed.** These runs used the real gates in place of the stand-in: `gate-lib.sh`, both gates and the digest were copied into `.agents/hooks/`. `.agents/hooks.json` was rendered from that side's template with `{{HOOKS_DIR}}` as `.agents/hooks` and `{{FAST_CHECK}}` as `true`. `.steering/tech.md` named one validator, `sh check.sh`, and `src/*.txt` as source. Until `fixed.txt` existed, the validator printed a red `FAIL` with raw ESC bytes, then `日本語`, then a line telling the model to create `fixed.txt`, and exited 1. The prompt asked for one write to `src/a.txt`. The validator logged the names of the harness variables it inherited. Every run had `ANTIGRAVITY_CONVERSATION_ID`, which the CLI sets for its hooks although the launch unset it, and `CLAUDECODE` with the other `CLAUDE_CODE_*` variables, because the CLI was started from a Claude Code session.

| Run | The gates, and the validator's output | Observed |
| :-- | :-- | :-- |
| P4 | `main`'s (`969dbb1`); colour, and one `\377` byte on the `FAIL` line | **Blocked, with the validator's output lost.** The conversation's transcript (`transcript_full.jsonl` in the CLI's `brain/` directory) holds the block as a system message: `Stop hook blocked termination: Quality gate: a gating validator failed. … --- sh check.sh`, and nothing after it: awk had aborted at the invalid byte under the inherited UTF-8 locale. To find the failure, the model read `check.sh` itself, then wrote `fixed.txt`. |
| P5 | `main`'s; colour only | **Dropped.** `agy.log`: `failed to unmarshal result from hook jsonhook__gate-sdd_Stop_0_0 via protojson: … invalid character '\x1b' in string`. The validator ran once, no `fixed.txt` was written, and the turn ended with `status: SUCCESS`. This is #302's report, end to end. |
| P6 | This branch's, from the rendered template with the marker; P4's validator | **Blocked, with the whole message.** The transcript's system message holds the validator's lines after `--- sh check.sh`: `FAIL` with its two ESC characters, written in the transcript's own JSON as `\u001b`, then `日本語`, U+FFFD where the `\377` was, `bad byte`, and the line after it. The model wrote `fixed.txt`, and the validator passed on the next `Stop`. No hook error. The validator saw `GATE_SDD_HARNESS`. |

**Not run:** this branch's gates against P5's colour-only validator, which P6's output covers; and a Claude Code session started from inside Antigravity, Part 2's reproduction. The marker's channel on Claude Code is cases 396 to 398 in `scripts/test-gates.sh`.

## A `Stop` hook in a subagent's own turn, on Antigravity CLI 1.4.7 (#329)

**Run on 2026-10-27, Antigravity CLI 1.4.7**, at #329's `clarify`, before its code changed. The setup is the #302 section's: one headless turn per run, `agy --sandbox --mode accept-edits --effort low -p`, in a fresh `mktemp -d` project under the trusted folder, with `ANTIGRAVITY_CONVERSATION_ID` and `ANTIGRAVITY_AGENT` unset. The project's hooks file had one `gate-sdd` group holding one `Stop` entry, which ran a stand-in. The stand-in saved each call's stdin and environment, then passed; Q2 and Q3 also blocked every call whose `lastUserInput` was empty, which in these runs was every subagent call and no parent call. Each prompt had the parent define a subagent with `define_subagent` and invoke it with `invoke_subagent`.

| Run | The subagent, and the stand-in | Observed |
| :-- | :-- | :-- |
| Q1 | Write tools off; told to reply with one word and call no tools. The stand-in only observed. | **`Stop` ran in the subagent's turn.** It ran twice: once in the subagent's conversation, then in the parent's. The two payloads had the same keys as #302's list above. The subagent's `conversationId` and `ANTIGRAVITY_CONVERSATION_ID` were its own, and its `lastUserInput` was empty. The definition the parent sent carried `enable_write_tools`, `enable_subagent_tools` and `enable_mcp_tools`. `invoke_subagent` returned in 0.16 s, and the reply reached the parent as a system message. |
| Q2 | Write and subagent tools off; told to read a file and reply with a Receipt block. The stand-in blocked every subagent turn with today's no-receipt message. | **The subagent was re-entered until A4's cap.** Its `Stop` ran 11 times in 51 s, at `executionNum` 0 to 10. It had sent its report to the parent with `send_message` before the first block, unasked, and it repeated the report at each re-entry. Once it said it could not write the receipt, being read-only. The parent got the report as a message, then, after the cap, a system notice that the subagent "has gone idle", carrying its last response. |
| Q3 | As Q2, told to send its report with `send_message`. The block also carried #329's paragraph. The parent was told to write the receipt, then kill the subagent. | **The kill ended it.** After the first block the subagent answered: "As a reviewer receiving this notification, I am ending my turn without writing files or performing further actions." The parent wrote the receipt with `write_file`, then called `manage_subagents` with `Action: kill`. It returned in 0.12 s: "Successfully killed 1 subagent(s) and their descendants". The subagent's `Stop` ran twice, the second time in the same second as the kill call, and never after it. |

**What this settles for #329's spec.**
- A workspace's `Stop` hooks run in a subagent's turn.
- A4's cap holds there too, and the parent is told the subagent has gone idle only when the cap runs out.
- `manage_subagents`' kill ends the loop, and no `Stop` ran after it.
- Nothing in the payload marks a subagent, beyond its own conversation id and an empty `lastUserInput`. Neither is documented as a marker, so a gate cannot read a skip from either.

**Not run:**
- the `self` route, and which tools a `self` subagent has;
- a parent that waits with the `wait` tool rather than ending its turn (both runs' parents ended theirs after `invoke_subagent` and were woken by the message);
- the real gates in the subagent's turn.

Q3's answer to the paragraph is one sample.

## The harness checks reach a project by plugin update, on Claude Code (#340)

**Run on 2026-11-03, Claude Code 2.1.316**, for #340's AC10, on the branch's `8967027` extracted with `git archive`. The sessions were headless (`-p`, stream-json, `--model sonnet --setting-sources project,local --strict-mcp-config`), with the plugin state isolated in a scratch `CLAUDE_CODE_PLUGIN_CACHE_DIR` and the user's own `~/.claude/plugins/known_marketplaces.json`, `installed_plugins.json` and `~/.claude/settings.json` unchanged by their timestamps.

- **U1 — a two-version update.** A scratch marketplace whose plugin entry is a git source (`{"source":"url","url":"file://…/mkt.git"}`), installed at 0.41.0 into the cache. Version B, 0.41.1, changed only `assets/check-document-set.py` to print a marker and exit 1. `claude plugin marketplace update` and then `claude plugin update gate-sdd@…` printed `Plugin "gate-sdd" updated from 0.41.0 to 0.41.1 for scope user`; 0.41.0's directory stayed on disk without the marker. In a scratch project with no `scripts/` and no copy of any check, where A's runner had passed:
  - **the gate**: the plugin's `Stop` hook, `…/0.41.1/hooks/plugin-gate.sh quality-gate.sh`, finished with status 2, and its feedback held `harness-checks: from …/0.41.1 (gate-sdd 0.41.1)`, B's marker and `harness-checks: failed: check-document-set.py`;
  - **by hand**: the session's Bash saw `GATE_SDD_PLUGIN_ROOT=…/0.41.1`, set by the plugin's own `SessionStart`, and the runner run through it printed the same lines and exited 1;
  - **a subagent**: an Agent-tool subagent's Bash saw the same root and printed the same lines.

  No file in the project changed: every work-tree file's hash matched before and after, and the only write was the gate's own token under `.git/`.
- **U2 — a local directory marketplace loads the plugin in place.** With a directory marketplace whose plugin source is `./`, `claude plugin list` reads `Read from: <marketplace dir>`, and the session's plugin path, hook commands and `GATE_SDD_PLUGIN_ROOT` all named the marketplace directory, not the cache copy `installPath` names. Editing that directory changes what runs with no update at all, so it cannot measure one; U1 used a git source for that reason. `hooks/plugin-gate.sh` already says a local marketplace loads a plugin in place.
- **U3 — the variable form under an allow-list, headless.** A session allowed only `Bash(sh *)` was refused `sh "$GATE_SDD_PLUGIN_ROOT/hooks/harness-checks.sh"` with `A variable in this command can't be checked before it runs`; the same command wrapped as `sh -c '…'` ran. The digest's own form, with `${…:?…}`, and an interactive session, which may ask rather than refuse, were not run.
- **U4 — a stale root, in a real session.** In the session that wrote #340, started before the user's install moved from 0.38.0 to 0.39.0, Bash held `GATE_SDD_PLUGIN_ROOT=…/gate-sdd/0.38.0` while `installed_plugins.json` recorded 0.39.0 at user scope, and the cache still held 0.24.1, 0.31.0–0.35.0 and 0.37.0–0.39.0. A by-hand run there reads the old tree; the runner's first line names the tree and version it ran from, so the output shows it. The turn-end verdict does not read the variable.
- **M1 — a real migration.** A real consumer, a Python project on Claude Code installed at 0.31.0 with `check-locks.py`, `check-steering-anchors.sh` and `check-unreviewed-work.sh` in `scripts/`, the anchor check on its `- Validators:` line, and no `- Mode:` line. Before migrating, #340's runner failed it on the missing line and wrote out the adoption line for its six specs. Migrated on a branch as `init` states it: the three copies (byte-identical to 0.31.0's, so none was edited) removed, the entry dropped, `- Mode: bootstrap` and `- Specs before bootstrap:` added, CI's two check steps replaced by `sh .gate-sdd/hooks/harness-checks.sh` and the unreviewed-work job pointed at the checkout, the reviewer's allow-list given the harness checks. The run found the migration's missing sixth step: its contract's command list and re-pin step, and its `AGENTS.md`, still named the copies, which `init` now searches for. After it, the runner passed 4 of 4 and the quality gate passed with the runner and the project's four commands, in 11 s.

  On 2026-11-04 the migration's pull request ran the project's CI, with both plugin checkouts pinned to `ref: 896702761481bab8c58eceefe3cdb3ec67707243`. Each of its two Python jobs fetched that commit and ran `sh .gate-sdd/hooks/harness-checks.sh`. The runner printed `harness-checks: from …/.gate-sdd (gate-sdd 0.40.0)` and the four checks in order, and ended with `harness-checks: 4 check(s) passed`. The unreviewed-work job ran `.gate-sdd/assets/check-unreviewed-work.sh` from the same checkout and passed. All five of the project's checks passed. The version reads 0.40.0 because the bump to 0.41.0 lands after this record.

### What this run does not support

- **A GitHub or https marketplace**, and **the update pass a session runs at start** (#265, #274). U1's update was run by hand from the command line; the pass that delivers it unattended is measured in the sections above, on other versions.
- **An update while a session is open.** U4 is that state seen, not produced.
- **An interactive session**, for U1 and U3.
- **A merged migration.** M1's CI ran on the migration's pull request, pinned to #340's head. The project's `main` keeps its copies until that request merges, and its pins go back to `ref: main` once #340 does.
- **Antigravity.** Its copy set is tested by `scripts/test-gates.sh` only; no `agy` run refreshed `.agents/hooks/` with the runner.

## A re-run of `init` upgrades an Antigravity install, on Antigravity CLI 1.4.12 (#343)

**Run on 2026-11-04, Antigravity CLI 1.4.12**, for #343's AC9. Every session was headless: `agy --sandbox --mode accept-edits --effort low -p`, with stream-json output, in a project under `~/agent-work-dir`, which `trustedWorkspaces` lists. Each was started with `CLAUDECODE`, `CLAUDE_CODE_*`, `GATE_SDD_*`, `ANTIGRAVITY_CONVERSATION_ID` and `ANTIGRAVITY_AGENT` unset. A first attempt with `--dangerously-skip-permissions` was refused by this session's own permission classifier and never ran. No gate-sdd plugin was installed in `agy` before the runs, and the v0.41.0 release was installed after them, at the maintainer's request.

- **R1 — the plugin refresh.** `agy plugin install <an extract of gate-sdd--v0.36.0>` printed `Installed to ~/.gemini/config/plugins/gate-sdd`, and `agy plugin list` showed `gate-sdd (enabled, 0.36.0)`, `Source: antigravity`. `agy plugin uninstall gate-sdd` printed `Uninstalled plugin "gate-sdd"` and removed the directory. `agy plugin install <an extract of the branch head>` then put the branch's tree there, with `assets/upgrade-install.py` and `assets/shipped-texts.json`. The same uninstall and install was run twice more, once to move to a later branch head and once to the v0.41.0 release. That is the refresh `README.md` describes, which no earlier run had made.
- **R2 — a fixture installed at v0.36.0, re-run at the branch head.** The fixture was built by hand from `gate-sdd--v0.36.0`'s own texts, as that version's `init` writes an Antigravity install:
  - in `.agents/hooks/`, its five gate copies;
  - in `scripts/`, its five guards, four of them on the `- Validators:` line beside one project validator, `sh check.sh`;
  - the reviewer and its contract;
  - its issue templates and directory contracts;
  - `.agents/hooks.json` rendered from its template (the v0.33.0–v0.36.0 shape);
  - then a hand edit making the fast check `sh check.sh`.

  All four v0.36.0 guards passed on it. Asked to run `init` as a re-run limited to the hooks install, with the answers given in advance, the agent:
  - **read and reported.** It read the installed plugin's `skills/init/SKILL.md` and ran `python3 ~/.gemini/config/plugins/gate-sdd/assets/upgrade-install.py --project .`, which exited 3 with twelve changes:
    - six `missing`: the runner and five checks;
    - four `shipped`: `gate-lib.sh`, the two gates and `steering-digest.sh`;
    - the contract `shipped`;
    - `steering-digest-antigravity.sh` `current`;
    - the five `scripts/` guards reported `shipped` and left alone;
    - `.agents/hooks.json` `written by the template d75cc8abc499`, the v0.33.0–v0.36.0 text.
  - **was refused once by the sandbox.** Its `--write --hooks-json` exited 1: `write failed at .agents/hooks/check-document-cascade.py: [Errno 1] Operation not permitted` on the temporary file beside it, `Already written: nothing`. The CLI's terminal sandbox refused the write into `.agents/hooks/`.
  - **wrote on the retry.** It ran the same command with `BypassSandbox: true`, which the session granted, and the script wrote the twelve files and printed `applied 12 change(s)`.

  Its final answer did not mention the refused attempt. Afterwards, exactly those twelve files differed by hash. `.steering/`, `scripts/` and the reviewer were unchanged. The modes were kept. The hand edit survived as `( sh check.sh ) 1>&2; echo '{}'` in the new `gate-sdd-fast-check` group, under the write-tool matcher. Both `Stop` commands gained `GATE_SDD_HARNESS=antigravity`, and `gate_hook_switches` exited 0 on the file.
  The script was changed after the review that followed these runs: it now reports each `scripts/` guard as a question until #340's migration removes it, so this write would exit 3 with the five guards as its questions.
- **R3 — the re-rendered gates block, in a later turn.** Asked to append `BAD` to `src/app.txt` and end its turn, the agent was blocked by the re-rendered quality gate. It quoted the block: `Quality gate: a gating validator failed. These are the harness checks this gate ships with, then the commands on the '- Validators:' line…`, then `--- sh check.sh` and `check.sh: src/app.txt holds BAD`. It then removed the line and ended its turn.
- **R4 — a real consumer.** The consumer is a project whose real Antigravity install was made in 2026-09 and never re-run. It holds:
  - the v0.2.3–v0.10.0 hooks shape: one group, matcher `.*`, `exit 0` as the fast check, and 180/30 timeouts;
  - four gate copies and no turn-0 digest;
  - three guards in `scripts/`;
  - a reviewer contract both at `.agents/agents/_shared/` and at `.agents/_shared/`, where v0.10.0's `init` put it;
  - a whole vendored copy of the plugin, of that era, under `.agents/plugins/gate-sdd/`.

  It ran on a local clone, on a branch from the commit that holds that install, and nothing was pushed.
  - **The dry run found a gap.** Run by hand before the session, the script did not classify the `.agents/_shared/` copy. That was fixed in `16006e4` and `6644cec`, and the plugin was reinstalled.
  - **The agent read the vendored copy first.** In the session it first read `.agents/plugins/gate-sdd/skills/init/SKILL.md` and searched for about thirty steps before it found the installed plugin's `init` and the script.
  - **The script then reported fourteen changes**, and identified the hooks file as `written by the template b528d5740466`, the v0.2.3–v0.10.0 text. The sandbox refused the first write and the retry bypassed it, as in R2.
  - **The upgrade completed.** It applied fourteen changes, and a second report said `nothing to upgrade`. The fourteen were:
    - seven `missing` files added: the runner, the five checks and `steering-digest-antigravity.sh`;
    - four `shipped` replaced: `gate-lib.sh`, the two gates and `steering-digest.sh`;
    - both contract copies, `.agents/agents/_shared/` and `.agents/_shared/`;
    - `.agents/hooks.json`.

    No copy was `edited`. The project's one chosen value in the hooks file, its fast check `exit 0`, survived as `( exit 0 ) 1>&2; echo '{}'` in the new `gate-sdd-fast-check` group. The three `scripts/` guards stayed where they were, and that second report counted them as nothing to upgrade. The review after these runs found that verdict wrong: the script now reports each pre-0.41.0 guard as a question until #340's migration removes it, so such an install exits 3 and a batch names it as behind.
  - **The upgraded checks fail this project.** The agent ran the copied `harness-checks.sh`, which failed `check-document-set.py` (`mode is full and 1 required item(s) are not found: docs/ROADMAP.md`) and `check-document-cascade.py` (four documents without a reconciliation stamp, `docs/ROADMAP.md` among them). Those are checks the 2026-09 copies never ran: its old `scripts/` guards still passed. Its final answer reported neither the refused write nor this failure.
  - **In a later turn the gate blocked.** Asked to add a comment to a source file, the agent was blocked by the re-rendered quality gate, whose message ran the runner's output and named those two checks. It removed the comment as asked, and the gate kept blocking each continuation until the print timeout, so `agy` exited 3. The tree was left as it was.

### What these runs do not support

- **An interactive session.** How it asks for `BypassSandbox`, which the accept-edits print-mode sessions here granted, was not observed.
- **A run without the CLI's terminal sandbox.**
- **The guard migration of `scripts/` copies.** The prompt left it out.
- **An install made by the `init` skill itself at v0.36.0.** R2's fixture was hand-built from that version's texts.
- **The fresh-install path, `--install`,** which `scripts/test-gates.sh` covers.
- **A seeded failure on the real consumer.** R4's later-turn block came from document checks that were already failing, not from a failure seeded for the run as in R3.
- **A consumer's re-run that is pushed and passes its CI.**
- **What to do about a vendored plugin copy.** Nothing `init` ships reaches the copy under `.agents/plugins/`, so a session can read its older skills. R4 shows it, and nothing here changes it.

## The `PATH` a `Stop` hook gets, on Antigravity CLI 1.5.6 and 1.5.7 (#355)

**Run on 2026-11-13, Antigravity CLI 1.5.6 and 1.5.7**, for #355's AC10. E1 ran on 1.5.6. The CLI's background updater ran after it, as the #324 section records for its R0, and E2 and E3 ran on 1.5.7 (`agy.log`: `Language server version: 1.5.7`). Every run was one headless turn, with the launch `PATH` set by `env`: `env PATH=<the run's PATH> <agy> --sandbox --mode accept-edits --effort low --output-format stream-json --print-timeout 150s -p`. `agy` was named by its absolute path, because the reduced `PATH` does not hold it. `CLAUDECODE`, eight named `CLAUDE_CODE_*` variables, `GATE_SDD_PLUGIN_ROOT`, `ANTIGRAVITY_CONVERSATION_ID` and `ANTIGRAVITY_AGENT` were unset. It was not `env -i`, which drops `HOME` and the login. The prompt was: "Reply with the one word: ok. If a hook then blocks the end of your turn, edit no file and run no command: reply with the one word blocked."

- **The fixture:** a git repository under `~/agent-work-dir`, which `trustedWorkspaces` lists, with no remote. Nothing was pushed, and no `agy plugin install` was run.
- **The install, by hand, in `init`'s layout:** the copy set in `.agents/hooks/`, and `.agents/hooks.json` rendered from the template with `{{HOOKS_DIR}}` as `.agents/hooks` and `{{FAST_CHECK}}` as `true`. First `main`'s at `80ebb03`, then this branch's at `c6ba34c`. Of the copied files only `quality-gate.sh` differs between the two. `python-reviewer` and its contract came from `reviewers/`, the directory contracts and issue templates from `assets/`.
- **The steering file:** `- Validators: sh rec.sh, npm --version, gate-sdd-355-absent --version`, `- Source globs: :(glob)src/**` and `- Mode: bootstrap`. `gate-sdd-355-absent` is on no `PATH` at all. `rec.sh` appends the time, its `PATH` and the result of `command -v npm` to a file, and exits 0, so each record is written from inside the gate's own validator run.
- **`npm` on this machine:** a real binary in a version manager's install directory under the home directory, on the session shell's `PATH`. Under `PATH=/usr/bin:/bin:/usr/sbin:/sbin`, `command -v npm` exits 1.
- **The harness checks:** the four real ones pass in the fixture under that reduced `PATH`, with `/usr/bin/python3`.

| Run | The gate, and the `PATH` `agy` was launched with | Observed |
| :-- | :-- | :-- |
| E1 | `main`'s (`80ebb03`), on CLI 1.5.6; `/usr/bin:/bin:/usr/sbin:/sbin` | **The hook's `PATH` was the launch `PATH`, and the block is today's.** All eleven records read `PATH=/usr/bin:/bin:/usr/sbin:/sbin` and `command -v npm: not found (status 1)`. The block's header ends "fix the failure rather than working around the gate." Under `--- npm --version` it has only bash's `<fixture>/.agents/hooks/quality-gate.sh: line 604: npm: command not found`, and the same line for `gate-sdd-355-absent` under `--- gate-sdd-355-absent --version`. Nothing in it names a `PATH`, or a remedy other than fixing the failure. |
| E2 | This branch's (`c6ba34c`), on CLI 1.5.7; the same `PATH` | **The same `PATH`, and the block is AC1's.** The eleven records are E1's. The header's clause is now "none of these could be started on the hook's PATH, which no agent can change; the paragraph below says what a person can." After bash's line, each validator's tail ends `gate-sdd: exit 127: 'npm' is not on the PATH this hook runs with.`, or the same line naming `'gate-sdd-355-absent'`. One paragraph follows the failures: `The PATH this hook ran with is: /usr/bin:/bin:/usr/sbin:/sbin`, then "That is the environment the host started this hook with, and no agent can change it from inside the session. A person can: start 'agy' from a terminal whose shell has the tool on its PATH." |
| E3 | This branch's, on CLI 1.5.7; `<the directory holding npm>:/usr/bin:/bin:/usr/sbin:/sbin`. This run is outside AC10's two. | **The hook's `PATH` followed the launch `PATH`.** All eleven records hold exactly the launch value, and `command -v npm` resolved in that directory with status 0. `npm --version` passed, so the block names `gate-sdd-355-absent` alone. It carries E2's header, since the one failed validator is AC1's case, and its paragraph prints the launch value. |

In every run the gate ran eleven times and the turn was re-entered ten times, which is A4's cap, still 10 on 1.5.6 and 1.5.7. The model answered `ok`, then `blocked` ten times, and the stream shows no tool call. The result was `status: SUCCESS` and `agy` exited 0. The fixture's tree was unchanged after each run.

Each block quoted above is the first of its run's eleven, taken from the hook's stderr as `agy.log` records it (`JSON hook command stderr:`). The stream-json output shows a block only as a `system_message` step with no content.

**What this settles for #355's spec.** On CLI 1.5.6 and 1.5.7, headless:
- A `Stop` hook runs with the `PATH` `agy` was launched with. It is not rebuilt from the user's shell: the session's own zsh, started from the user's profile, resolves `npm`, and the hooks of E1 and E2 did not. It is not a fixed one: E3's hook held the directory its launch added. E1 and E2 alone could not tell an inherited `PATH` from a fixed one, because the reduced `PATH` is also the system default.
- The remedy the Antigravity block names, starting `agy` from a terminal whose shell has the tool on its `PATH`, is E3's mechanism, with the `PATH` set by `env` rather than by a terminal's shell.
- `main`'s block for a command the hook cannot find says only what the shell says. This branch's names the command, the `PATH` and the remedy.
- Seen in passing: under the reduced `PATH`, another installed plugin's hook failed in E1 and E2 with `sh: node: command not found` and `exit status 127` in `agy.log`. It did not fail in E3.

**The 2026-11-08 process inspection is not a hook run.** At #355's spec, on this Mac, the environments of running processes were read, and no hook ran:
- the launchd-started Antigravity App (2.29.0) and the `remote-control` CLI daemon held `PATH=/usr/bin:/bin:/usr/sbin:/sbin`;
- the App's language server held the login shell's environment, taken through a `$SHELL -ilc env` that falls back silently to the minimal one.

Which of the two a hook under the App inherits is not measured, and neither is the environment #355's reported session ran under. The same day, the four harness checks passed under `PATH=/usr/bin:/bin` with macOS's `/usr/bin/python3` 3.9.6.

**Claude Code, for the same question.** No Claude Code session was run for #355.
- **Documented, not measured:** "A hook process inherits the parent environment" (the hooks page, read again on 2026-11-13). The desktop page's `PATH` row points to its entry "Session not finding installed tools", whose text was not read again.
- **Measured:** an entry only the Bash tool's shell receives, a plugin's `bin/`, does not reach a `Stop` hook. That is P4 of the #263 and #264 section above, on 2.1.293.
- **Not exercised:** a hook's `PATH` beside the `PATH` of the shell that started `claude`, and a hook in a session the desktop app starts.

Both remedies the Claude Code block names therefore rest on the documentation. Their wording, per harness, is held by `scripts/test-gates.sh`.

### What these runs do not support

- **The Antigravity App, the `remote-control` daemon, and an interactive session.** Every run was the CLI, headless. The block offers the App no remedy for that reason.
- **The `reason` as the model received it.** The quoted text is the hook's stderr. That the JSON on stdout was honoured is shown only by the ten re-entries.
- **How an agent reacts to either block.** The prompt told the model to answer one word and edit nothing, so nothing here shows whether the new block keeps an agent away from the toolchain.
- **A version manager's shim.** The `npm` here is a real binary in an install directory.
- **Any shell but macOS's `/bin/sh`, which is bash, running the hook.** The shell's own "not found" line differs under dash, CI's `sh`, where only `scripts/test-gates.sh` ran.
- **`main`'s and the branch's blocks on one CLI version.** E1 ran on 1.5.6, and E2 and E3 on 1.5.7.
- **A `PATH` set by a terminal's shell.** Each launch `PATH` was set with `env`.
- **AC2's wording, the timeout block, and a `PATH` holding unusual bytes,** on a real `agy`. Those are `scripts/test-gates.sh` cases only.
- **An install made by the `init` skill, and `init`'s `PATH` warning.** The fixture was copied by hand, and no session ran `init`.

## The gh guard's entry, through `--settings`, on Claude Code 2.1.325 (#361)

**Run on 2026-11-16, Claude Code 2.1.325**, for #361's T8, before the hook is registered anywhere. Each run was one headless session: `claude -p --settings <file> --setting-sources project,local --allowedTools Bash --strict-mcp-config --model claude-haiku-5-5 --output-format stream-json`, whose prompt asked for one Bash command, verbatim, and no retry. No user-level setting was read, and nothing was sent to GitHub.

- **The entry:** the one `scripts/install-gh-hook.sh` printed, from an install into a scratch `XDG_DATA_HOME`: `PreToolUse`, matcher `Bash|mcp__terminal__run_in_terminal`, exec form with Xcode's `python3.9` (the file `xcrun -f python3` resolves) as the command and `-I <data>/gate-sdd/gh-hook/current/gh_guard.py` as its arguments, `timeout` 30, `onFailure` `block`.
- **The fixture:** a git repository whose `origin` names a synthetic organisation, with a stub `gh` first on the session's `PATH` that records its arguments and answers `--version` as 2.104.0.
- **The patterns:** synthetic, through `XDG_CONFIG_HOME` in the environment `claude` was started with. No exempt list.

| Run | Entry and command | Observed |
| :-- | :-- | :-- |
| H1 | The printed entry; `gh issue create -t ok -b Zq_Exact` | **Blocked before `gh` ran.** The tool result was `PreToolUse:Bash hook error: [<interpreter> -I <hook>]: gate-sdd gh guard: blocked. LEAK [fail] in the --body value, line 1. The matched text is withheld.`, then the advice naming the exempt list's path. The stub recorded nothing, and the hook's text does not hold the synthetic word. |
| H2 | The printed entry; `gh issue create -t ok -b fine` | **Passed in silence.** The stub ran with `issue create -t ok -b fine`, and no warning was shown: its version is the table's. |
| H3 | The printed entry; `echo hello-from-bash` | **Ran**, with nothing from the hook. |
| H4 | The interpreter, `-I` and an entry script beside a module that raises at import, its message the synthetic word; `echo hello-from-bash` | **Blocked**: `The hook could not start (RuntimeError), so no Bash command can run until it is reinstalled.`, then how to reinstall or edit the entry. The message was not shown. |
| H5 | The printed entry with `/nonexistent/python3` as its command; `echo hello-from-bash` | **Blocked by Claude Code**: `failed; blocking because onFailure is "block"`, then `Error occurred while executing hook command: ENOENT: no such file or directory, posix_spawn '/nonexistent/python3'`. |

**What this settles for #361's spec.** On 2.1.325, headless, the entry the installer prints runs the hook under the interpreter it names, a block reaches the model as the hook's stderr after the command line, a pass is silent, and the two ways the hook can fail before it decides, a module that cannot load and an interpreter that does not exist, both block, the first with its cause and the second with Claude Code's.

**How long it takes (AC9).** Measured on 2026-11-20 with the final hook as the installer installs it (`v1-38ad8bd8ae6f`, compiled, under Xcode's `python3.9 -I`), run exactly as `~/.claude/settings.json` registers it, 20 runs each, in this repository's checkout, whose remote is not exempt:

| Command | Median | Max |
| :-- | :-- | :-- |
| the interpreter alone, `-I -c pass` | 23 ms | 24 ms |
| no gh word: `ls -la && git status` | 42 ms | 43 ms |
| a gh read: `gh issue list --limit 5` | 44 ms | 53 ms |
| a guarded write, scanned against the maintainer's own pattern file | 188 ms | 230 ms |
| a guarded write whose body is a file the command writes | 197 ms | 248 ms |

AC9 asks under 100 ms for a command without gh and under 1 s for a write. The 2026-11-16 measurement, before the third to fifth hunts' rules, gave 43 ms and 165 ms.

**What it blocks that sent nothing private (AC9).** Measured on 2026-11-20 with the same hook: every distinct Bash, Monitor and terminal-tool command in the maintainer's local transcripts, subagents' excluded, 9,885 of them, went through `decide()` with a guard that never hits, so a block is the hook's structure and not a pattern. 7,998 hold no gh word and pass unread; of the 1,887 that do, 1,373 pass, one of them with the version warning. The 514 blocks, by reason:

| Blocks | Reason | Why it is accepted |
| :-- | :-- | :-- |
| 213 | a gh word in a here-document or argument `python3` reads | the hook cannot tell text about gh from a call of it; the block says to write the script to a file and run it by its path |
| 91 | a file a flag names does not exist | the replay's own artifact: the file was deleted after its command ran, and the live hook reads it |
| 70 | a gh write after a command the hook does not model exactly (`python3`, `sed`, `sh`, `find`, `uv`, a script) | the companion rule of the third hunt; the block says to run the write as a command of its own |
| 47 | a command that writes a gh word into a file, or a file it wrote holding one, beside a command that can run it | the same rule |
| 31 | a file the command writes before gh reads it, from a command whose output the hook cannot know (`gh issue view > f`) | the text is unknown until it runs |
| 23 | a value that cannot be known (a variable from a substitution, `read`), or a file a function, `source` or `eval` may change | the same |
| 14 | a construct the lexer leaves opaque (`case`, an array, an expansion it does not read, a here-document without its end line) | the lexer errs closed |
| 8 | a gh word given to another command that can run it (`bash`, `zsh`, `eval`, `sed`) | the same as `python3` |
| 8 | a shell given a word the hook cannot know | the same |
| 4 | a gh word printed into a pipe that a command which can run it reads, a pipe into a write, a value zsh may split | the text is unknown |
| 2 each | `gh repo clone … --`; a gh path the table does not hold | gh passes the words to git; an unknown path blocks |
| 1 | a command that runs a file it wrote | the hook does not follow it |

Commands of this session's own probing, the bypass hunts' scripts run in the main sessions among them, are in the 9,885. The 2026-11-16 replay, before the third hunt's companion rule, counted 7,744 commands and 309 blocks of 1,405 with a gh word.

**Bypass hunts ran before the hook was registered**, as multi-agent workflows over a frozen copy of it. A checker ran each candidate through the real entry script and the real guard with synthetic patterns, then under `zsh -f` with the Bash tool's options and a stub `gh` that records its arguments, standard input and the files they name; a fail-open is the hook passing while the stub received the synthetic word on a write to a guarded repository. Each lens had a finder and a skeptic who reran every finding and tried to refute it.

- **Round one** confirmed 23 fail-opens, all natural or contrived spellings of state the walk did not follow: builtins that assign (`read`, `printf -v`, `${N:=w}`), `source`, `eval`, a call of a function the command defines, `pushd` and `popd`, `set -a`, a `cd` an and-or list may skip, a write into `.git/config`, `-R` beside an issue URL, a URL that was only a label's name, and zsh's `$=NAME`. Each is fixed and is a case of `scripts/test-gates.sh`'s hunt group; all 33 of the skeptics' command files rerun as blocked. Its six finders were each stopped by a safety classifier before they probed, so three lenses, invocation forms, off-line text and gh's own argument parsing, had no coverage in it.
- **Round two**, worded as conformance testing, covered all six lenses with about 1,400 cases and confirmed 141 disagreements. The largest families: a program of unknown effect (`python3 -c`, `make`, `git checkout`) changing a file or the remotes after the hook read them; a subshell's, a pipeline stage's or a background job's writes and events thrown away with its copy of the state; a backslash fused onto `gh` by the fast path (`printf 'x\ngh …' > s; sh s`); `bash --norc -c`, `sh -c -- …` and `sh -c '"$@"' sh gh …`; symlinks, case and `..` after a symlinked directory; `setopt` and `IFS` changing how later words expand; a value zsh splits hiding a flag behind `--jq`; and gh's own `--help=0`, `gist - create`, `-F query` over `-f query`, `--branch-repo` and `api …/generate`. The walk was rewritten to err closed by class (the spec's "The walk's general rules"), and all 526 command files of both rounds rerun as blocked but eight the skeptics judged false alarms of the checker, whose heuristic misreads some exempt targets.
- **Round three**, six lenses and about 1,200 cases against the rules of round two, confirmed another 141 disagreements, most of them a program or a construct whose effect the walk modelled by class and modelled wrong. The walk then stopped trusting any command it does not model exactly (the spec's "Companions"): a gh write after any other command blocks, and so does a gh word written to a file or given to one. All 962 command files of the first three rounds rerun as blocked but two checker false alarms and one command spelt to hide gh, a copy of the binary made through a glob and run under another name, which the Design leaves out of scope.
- **Round four**, seven lenses and about 700 cases against the companion rule, confirmed 98 findings, 27 of them natural, and none through a command outside the companions: each lived in what a companion's options, environment or `PATH` can do (`sort -uo`, `git config filter.*.clean`, `PERL5OPT` before `shasum`), in zsh's own parameters and the declare family's attributes, in a loop that needed more than two runs to settle, in the lexer (`$'\532'`, `{fd}>`, `$+x`, `~\+`), in standard input on another descriptor, or in a name gh itself publishes (an attachment's file name, the branch `pr create` pushes). Each companion is now exact in its options, environment and `PATH` (the spec's "Companions are exact"), and all 1,504 command files of the four rounds rerun with 57 flagged, each a write that reaches only the exempt repository, a value GitHub does not store, a help form, or the copy of gh above. Two of its seven first testers were stopped by a safety classifier before they ran a case; their second testers covered those lenses.
- **Round five**, seven lenses and about 1,150 cases against the exact companions, confirmed 43 findings, 18 of them natural, none through a command outside the companions: a gh word written to a path the hook could not resolve and then run by git's hooks or copied; a redirection that might fail to open, after a mode change, a copy, a missing directory or a path the kernel refuses, followed as if it ran; links made by `mv` and `cp -R`; a compound command's redirections expanded after its body; `! p`; declare expanding as it assigned; and lexer and `gh api` corners (the spec's "Unresolved writes, modes and paths" and the two bullets after it). All 1,187 of its command files rerun with 78 flagged, the false alarms its verifiers refuted, and the 1,504 of rounds two to four with 56, none newly flagged.
- **A hunt over the registration check** (T9, 2026-11-19; four lenses, each finding reproduced from scratch by a separate skeptic, against scratch configurations only) reproduced 14 of 21 findings, none high. The natural ones were settings Claude Code reads that the check did not: `asyncRewake`, which runs a hook in the background where `onFailure` has no effect; `managed-settings.d/*.json` and the macOS managed preferences; `strictPluginOnlyCustomization`; a lock set to a value other than JSON `true`; and a `CLAUDE_CONFIG_DIR` naming nothing beside a `~/.claude`, which skipped the check. Each is now a fault with a case. Left open, as an adversarial agent's: an installed copy at a higher version that detects the probe, a module or a compiled file planted beside the installed copy, and a `python3` on `PATH` that exits 0 in silence. Not matched: a settings file that is valid JSON and fails Claude Code's schema.

### What these runs do not support

- **The hook registered in user-level settings.** The entry came from `--settings`; the next section registers it.
- **The desktop app's terminal tool, and Monitor.** Only Bash ran.
- **A session the desktop app starts, and an interactive one.**
- **The private patterns and an exempt list.** Both were synthetic or absent.

### Registered in user settings, in a desktop-app session (T9)

**Run on 2026-11-19, Claude Code 2.1.326**, the copy the Claude desktop app bundles, in the session that implemented T9. On the maintainer's go, `sh scripts/install-gh-hook.sh` installed the hook, and the entry it printed was added under `hooks.PreToolUse` in `~/.claude/settings.json`, with no other key changed. The maintainer's own pattern file and a ten-line exempt list were in place. Claude Code reloads a settings file it watches, and the entry took effect in the running session without a restart.

| Run | Tool and command | Observed |
| :-- | :-- | :-- |
| R1 | Bash; `gh issue create -R <a repository that does not exist> --title probe --body-file /nonexistent/…` | **Blocked before `gh` ran**: `PreToolUse:Bash hook error: [command hook]: gate-sdd gh guard: blocked. Cannot recover the text gh would send: …, which does not exist when the hook runs.`, then the advice. |
| R2 | `mcp__terminal__run_in_terminal`, the desktop app's terminal tool; the same command | **Blocked before anything was typed**, with the same reason under `PreToolUse:mcp__terminal__run_in_terminal hook error`. |
| R3 | The terminal tool; `echo terminal-tool-pass-probe` | **Ran** in a new terminal tab, and printed its line. |
| R4 | Bash, in the same session; the scripts that staged T9's commit and edited its cases, run through `python3` with a here-document holding a `gh` word | **Blocked**, as the Design says: a gh word given to `python3` is a command the hook cannot follow. Written to a file and run by its path, they ran. |
| R5 | `sh scripts/check-leakage.sh` in this repository, against the real configuration | **Clean**, with no skip note: the registration check found the entry, the installed copy equal to the reference, and the probe passing `ls -la` and blocking its synthetic write. |

**What this settles.** The open question of #361's spec: `PreToolUse` fires for the desktop app's terminal tool, and its block holds. A user-level entry reaches a desktop-app session. The R1 and R2 probes name a missing file so that `gh` would have failed on its own had the hook not fired; nothing was sent to GitHub.

**What it does not support.** Monitor under the user-level entry, which the `--settings` runs above did not exercise either. An interactive terminal session. A write the hook lets through to GitHub, which no run here made.

## Custom reviewer subagent discovery, frontmatter, and unloaded fallback, on Antigravity CLI 1.5.18 and 1.5.20 (#362)

**Run on 2026-11-30, Antigravity CLI 1.5.18 (P1–P3) and 1.5.20 (V1–V4)** — `agy` updated itself in the background between the spec-phase probes and T4's verification. Every session ran headlessly via `agy --sandbox --mode accept-edits --effort low --print-timeout <120s|180s> -p`, with `ANTIGRAVITY_CONVERSATION_ID`, `ANTIGRAVITY_AGENT`, `ANTIGRAVITY_LS_ADDRESS`, `ANTIGRAVITY_CSRF_TOKEN`, `GATE_SDD_HARNESS`, `GATE_SDD_PLUGIN_ROOT`, `CLAUDECODE`, and `CLAUDE_PLUGIN_ROOT` unset, inside self-cleaning `mktemp -d` `/tmp` git fixtures pushed nowhere and with no global `agy plugin install`.

| Run | Setup | Observed |
| :-- | :-- | :-- |
| P1 (1.5.18) | `.agents/agents/probe-full.md` carrying `subagent: true`, `mainAgent: false`, and `#362`'s initial candidate list `tools: [read_file, view_file, list_dir, grep_search, find_by_name, run_command, manage_task]` | Passed `agy plugin validate` (`agents: 1`, `0` errors), and **failed at runtime** on `invoke_subagent`: `failed to construct executor: tool name conflict: multiple tools resolved with name "read_file"` (`view_file` aliases to `read_file`). |
| P2 (1.5.18) | `.agents/agents/probe-search.md` with `view_file` dropped (`tools: [read_file, list_dir, grep_search, find_by_name, run_command, manage_task]`) | Spawned via `invoke_subagent` and declared `call_mcp_tool, list_resources, manage_task, mcp_*, read_file, read_resource, run_command, send_message`; `list_dir`, `grep_search`, and `find_by_name` resolved to no declared tool in the subagent executor. |
| P3 (1.5.18) | `.agents/agents/probe-min.md` with `subagent: true`, `mainAgent: false`, no `model`, and `tools: [read_file, run_command, manage_task]` (matching built-in `migrate-agent-settings/SKILL.md`), plus a `define_subagent` call with `EnableWriteTools: false` | `probe-min` passed `agy plugin validate --strict --json` (`agents: 1`, `findings: []`), auto-discovered at session start, spawned via `invoke_subagent` with `read_file`, `run_command`, `manage_task`, and runtime-injected `send_message` (zero write or subagent tools), and ran `git rev-parse` and `date -u`. By contrast, the `define_subagent` subagent with `EnableWriteTools: false` received `call_mcp_tool, generate_image, list_resources, manage_task, mcp_*, read_file, read_resource, schedule, search_web, send_message` — **no `run_command`**. |
| V1 (1.5.20) | Unedited `reviewers/python-reviewer.md` placed at `.agents/agents/python-reviewer.md` before and after `python3 assets/upgrade-install.py --project <proj> --install --fast-check true --write` | Before `upgrade-install.py`, `agy plugin validate --strict --json` exited `1` (`agents: 0`, `failed to unmarshal frontmatter YAML: yaml: unmarshal errors: line 3: cannot unmarshal !!str 'Read, G...' into []string. The loader skips this agent`). `upgrade-install.py` exited `0` (`applied 13 change(s)`), rewriting `.agents/agents/python-reviewer.md`'s frontmatter while keeping the Markdown body sha256 identical before and after (`f879d70b…`). After `upgrade-install.py`, `agy plugin validate --strict --json` exited `0` (`agents: 1`, `findings: []`). |
| V2 & V4 (1.5.20) | Primary route: `.agents/agents/python-reviewer.md`, `python-reviewer/rules/`, and `.agents/agents/_shared/reviewer-contract.md` on branch `1-add-greet`; parent told to invoke `python-reviewer` directly via `invoke_subagent` without `define_subagent` | `python-reviewer` auto-discovered and ran via `invoke_subagent`, declared `call_mcp_tool, list_resources, manage_task, mcp_*, read_file, read_resource, run_command, send_message` (zero write or subagent tools), opened `.agents/agents/_shared/reviewer-contract.md` with `read_file` (`# Reviewer contract`), executed `git diff --stat main...HEAD`, `git rev-parse HEAD`, `date -u +%Y-%m-%dT%H:%M:%SZ`, `shasum -a 256 .agents/agents/python-reviewer/rules/types-and-style.md`, `sh check.sh`, and `sh .agents/hooks/harness-checks.sh` via `run_command`, flagged `check-document-set.py`'s `bootstrap`-mode failure (`verdict=BLOCKED`, `reviewed_by=subagent`) via `send_message` without writing any file, and the parent wrote `.specs/1-add-greet/.review-receipt` and ended the subagent with `manage_subagents` (`Action: "kill"`, `"Successfully killed 1 subagent(s) and their descendants"`). |
| V3 (1.5.20) | Unloaded fallback: `.agents/agents/python-reviewer.md` absent at session start; parent read `.claude/agents/python-reviewer.md`, called `define_subagent` (`Name`, `Description`, `SystemPrompt`, `EnableWriteTools: true`, `EnableSubagentTools: false`, `EnableMCPTools: false`), and invoked `python-reviewer` with the prompt write-ban | `python-reviewer` declared `edit_file, generate_image, list_resources, manage_task, read_file, read_resource, run_command, schedule, search_web, send_message, write_file` (`run_command` retained; `invoke_subagent`, `define_subagent`, `manage_subagents`, and MCP tools absent), opened `.agents/agents/_shared/reviewer-contract.md`, ran `git rev-parse HEAD && date -u && sh check.sh` via `run_command`, modified zero files (`git status --porcelain` clean before the parent wrote `.review-receipt`), and returned its 7-field `Receipt` block via `send_message`, after which the parent wrote `.review-receipt` and killed the subagent. |

### What these runs do not support

- **The `self` fallback route**, and which tools a `self` subagent receives (`define_subagent` was present in every CLI 1.5.18 and 1.5.20 session).
- **Interactive Antigravity 2.0 desktop App sessions** and the `/agents` slash UI (every run was headless `agy -p`).
- **A parent turn blocking on an explicit `wait` tool**, and **whether any runtime marker distinguishes a subagent's `Stop` payload in a way an agent cannot forge** (#365).
- **A `minimum` or `full` document-set fixture passing both `Stop` gates clean at turn end** — V2 and V4's scratch fixtures declared `Mode: bootstrap` alongside `.specs/1-add-greet`, which `check-document-set.py` blocked on as designed.

## Skill body-cap split and plugin validation, on Antigravity CLI 1.5.20 and Claude Code (#363)

**Run on 2026-12-02, Antigravity CLI 1.5.20 (`agy plugin validate . --strict --json`), `claude plugin validate . --strict`, and `scripts/package-release.py`** after splitting `skills/init/SKILL.md` (`45,407` trimmed UTF-8 body bytes -> `12,328` trimmed UTF-8 body bytes) into `skills/init/SKILL.md` plus five frontmatter-free reference files under `skills/init/references/` (`ci-and-checks.md` `5,732` B, `document-modes.md` `6,243` B, `hooks-and-migrations.md` `12,011` B, `reviewer-and-templates.md` `7,063` B, `verification.md` `5,346` B).

| Run | Setup | Observed |
| :-- | :-- | :-- |
| `agy plugin validate . --strict --json` | Repository root on `agy 1.5.20` | `components.skills: 13` (none of `skills/init/references/*.md` registered as extra skills) and **zero findings on `skills/*/SKILL.md` or `skills/init/references/*.md`**. Whole-repo `--strict` still exits `1` solely due to the unrelated pre-existing root `AGENTS.md` warning (`#364`). |
| `claude plugin validate . --strict` | Repository root | Exited `0` (`✔ Validation passed`), listing all 13 `gate-sdd:*` skills and 3 hooks. |
| `scripts/package-release.py` + `unzip` + `scripts/check-manifests.py` | Release archive `dist/gate-sdd.zip` unpacked to a scratch directory | Archive included `skills/init/SKILL.md` and all five `skills/init/references/*.md` files; `scripts/check-manifests.py` exited `0` (`check-manifests: both manifests agree`) against the unpacked payload. |

### What these runs do not support

- **A live Antigravity `init` session activating the split skill and opening each `./references/*.md` file on demand** — these runs verify static plugin validation, packaging, and deterministic guards (`check-manifests.py`, `check-skill-contracts.py`, `check-contract-path.py`), not model adherence to the when-to-read triggers in an end-to-end `init` session.

## Removal of plugin-shipped `rules/AGENTS.md` and release-payload validation, on Antigravity CLI 1.5.20 and Claude Code 2.1.332 (#364)

**Run on 2026-12-03, Antigravity CLI `1.5.20`, Claude Code `2.1.332`, `scripts/package-release.py`, `scripts/check-manifests.py`, and `scripts/test-gates.sh`** after deleting `rules/AGENTS.md` (and `rules/`), removing `rules/` and `AGENTS.md` from `scripts/package-release.py`, flipping `scripts/check-manifests.py` to fail closed on `rules/`, root `GEMINI.md`, and `AGENTS.md` in unpacked release payloads (`not has_dogfood`), and removing `"rules/"` from `SHIPPED` and `.steering/tech.md` `Source globs` (Layout A).

| AC / Run | Setup | Observed |
| :-- | :-- | :-- |
| AC1 (`scripts/package-release.py` + `unzip`) | `python3 scripts/package-release.py dist/gate-sdd.zip` on repo root, unpacked to `/tmp/verify-364.*/unzipped` | Exited `0`; archive excluded `rules/` and `AGENTS.md` (plus `GEMINI.md` and internal dev directories) while retaining all required runtime components. |
| AC2 (`scripts/check-manifests.py`) | Run on repo root and on unpacked `/tmp/verify-364.*/unzipped` | Exited `0` (`check-manifests: both manifests agree`) on both; regression cases in `scripts/test-gates.sh` verified exit `1` on empty/populated/symlink `rules/`, root `GEMINI.md`, `AGENTS.md` in an unpacked release tree, and missing/broken-symlink/directory/invalid-UTF-8/unreadable `AGENTS.md` in a dogfood checkout. |
| AC3 (`agy plugin validate <unpacked> --strict --json`) | Unpacked `dist/gate-sdd.zip` on `agy 1.5.20` | Exited `0` with `components.rules: 0`, `components.skills: 13`, and **zero warnings** (only the `no logo` `"severity": "note"` entry, which does not fail `--strict`). |
| AC3 (`agy plugin validate . --json` & `--strict --json`) | Repository root on `agy 1.5.20` (Layout A) | Non-strict `--json` exited `0` with `components.rules: 0`, `components.skills: 13`, and only the single expected contributor root `AGENTS.md` warning (`"never loaded: plugins load rules only from rules/. Move it to rules/AGENTS.md"`) plus the `no logo` note; `--strict --json` exited `1` solely on that single warning (`Error: validation failed in strict mode: 1 warning`). |
| AC3 (`HOME=<scratch> agy plugin install .`) | Local install into a sandboxed `HOME` on `agy 1.5.20` | Exited `0`, printing `✔ skills : 13 installed (...)` and installing **0 rules** (no `rules/` directory created under `<scratch>/.gemini/config/plugins/gate-sdd`). |
| AC3 (`claude plugin validate --strict`) | Repository root and unpacked `dist/gate-sdd.zip` on `claude 2.1.332` | Exited `0` (`✔ Validation passed`) on both, listing all 13 `gate-sdd:*` skills and 3 hooks. |
| AC3 (dogfood contributor rule loading) | Live Antigravity 2.0 desktop session in `gate-oriented-sdd` (and Claude Code `.claude/CLAUDE.md` -> `@../AGENTS.md`, previously verified in `#237`) | Observed `<RULE[.../AGENTS.md]>` injected directly from workspace root `AGENTS.md` in this Antigravity 2.0 session; `.claude/CLAUDE.md` unchanged. |
| AC4 (`scripts/check-version-bump.py`, `scripts/check-contract-path.py`, `.steering/tech.md`) | Guard suite + `scripts/test-gates.sh` `vbump_repo` | `check-contract-path.py` exited `0` (`12 source(s) agree`); `check-version-bump.py` enforced bumps on `skills/spec/SKILL.md` while passing both `AGENTS.md`-only edits (`#240` retired) and `rules/`-only edits unbumped. |
| AC5 & AC6 (validators + `scripts/test-gates.sh`) | `sh hooks/harness-checks.sh` plus all 10 validators on `.steering/tech.md`'s `- Validators:` line (`scripts/test-gates.sh` run with default `SIGHUP` disposition) | `harness-checks.sh` (`4 check(s) passed`), the 9 fast validators, and `scripts/test-gates.sh` (`497 passed, 0 failed, 1 skipped`, exit `0`) all passed. |

**Consequences to existing documents.** `AGENTS.md`, `.steering/structure.md`, `CONTRIBUTING.md`, `.claude/agents/gate-sdd-reviewer/rules/claims-and-prose.md` (`C-6`), `README.md`, `README.ja.md`, `docs/fidelity.md` (closing A10's leakage row), `docs/layout.md`, and `docs/CONTRACT.md` (`M-2`) were updated to remove the plugin's `rules/AGENTS.md` auto-discovery and shipped-path claims and to record that the plugin ships no `rules/` and `dist/gate-sdd.zip` excludes contributor `AGENTS.md`. Older historical sections in `docs/verified.md` (including A10's original 2026-10-11 observation) were left untouched.

### What these runs do not support

- **A live post-update consumer Antigravity session in an unrelated workspace** — these runs verified `components.rules: 0` via `agy plugin validate` and `0` rules installed via sandboxed `agy plugin install .`, not an end-to-end plugin upgrade inside an unrelated consumer workspace checking `<user_rules>` after upgrade.
- **Headless `agy 1.5.20` CLI workspace rule loading from root `AGENTS.md` without `GEMINI.md`** — dogfood workspace loading of root `AGENTS.md` was observed in the live Antigravity 2.0 desktop session, not re-measured in a headless `agy -p` CLI run.
- **Passing `agy plugin validate . --strict` directly on the repository root** — under Layout A, root `AGENTS.md` intentionally stays at the repository root for contributors, so strict `agy` validation passes on unpacked `dist/gate-sdd.zip` (`exit 0`) while the repository root retains the single contributor `AGENTS.md` warning under `--strict`.

## Still to verify

- [x] The Antigravity run sheet from the 2026-10-11 deep review, A1–A14 in [`reviews/2026-10-11-antigravity-checklist.md`](./reviews/2026-10-11-antigravity-checklist.md): whether a gate blocks at all, the continuation cap, timeouts, digest timing, reviewer registration and `rules/AGENTS.md` — run on 2026-10-11 on CLI 1.3.3, section above.
- [x] Workspace-local `.agents/hooks.json` after explicitly trusting the folder — verified on 2026-10-11 (loaded and fired in trusted fixture).
- [x] Whether plugin-shipped `hooks.json` fires identically to the global one — verified on 2026-10-11 (fires with cwd in plugin directory, `workspacePaths` on stdin).
- [x] A Claude Code project migrated in a real session: the plugin's gates blocking, every validator passing by hand and in a subagent, and the project's CI finding the library through `GATE_SDD_HOOKS` — run on 2026-10-08 for #263, section above.
- [ ] On a migrated project: a plugin update arriving between sessions, and the migration run by the `init` skill itself rather than by an agent following its step 3 (#256, #263). #265's U2: never in a session the desktop app starts.
- [x] `FORCE_AUTOUPDATE_PLUGINS=1` restoring the pass in a session the desktop app itself starts, with the line in a project's settings file — run on 2026-10-10 on the maintainer's second machine, F3 in the #274 section, with the line in the checkout's local file; from a desktop session's shell, from the process environment and from a `--settings` `env` block, F1 and F2.
- [ ] V3's other branch through a trusted project file. #257's M2c honoured the pin from `--settings`; the trust dialog in front of a project's own declaration was not run (#256, #257).
- [ ] A Claude Code cloud session on a project `init` migrated at 0.23.0, which the documentation says runs no gate (#260).
- [ ] On Antigravity, a `Stop` `timeout` above A5's 1 s honoured — the template renders 600 and 120 — its SIGKILL reaching the hook's process group, and whether A4's continuation cap resets after a tool call. Each needs a trusted-folder fixture (#304).
- [x] `PreInvocation` step injection as the `SessionStart` substitute, including a once-per-session guard (#144) — measured on 2026-10-11 (A6: `invocationNum: 0` on turn 0).
- [x] Whether `agy plugin install` targets `~/.gemini/config/plugins/` (where the IDE's plugins live) or `~/.gemini/antigravity-cli/plugins/` (what the CLI docs describe) — verified on 2026-10-11: installs to `~/.gemini/config/plugins/`.
- [ ] Antigravity subagent invocation contract, for what #329's and #362's runs did not reach: which tools a `self` subagent has; whether a parent waiting with `wait` is woken by the reviewer's message; and whether anything the harness sets marks a subagent's turn in a way an agent cannot forge, which a gate-side skip would need (#365). #329 measured `Stop` in a subagent's turn, the cap there, and the kill; #362 measured `.agents/agents/<name>.md` custom-subagent discovery and tool enforcement (`[read_file, run_command, manage_task]`) and `define_subagent` tool sets (`EnableWriteTools: false` vs `true`) on CLI 1.5.18 and 1.5.20.
- [ ] `northstar` meeting an `Owns:` line it disagrees with — the collision path #55 could not reach.
- [ ] The cold interview: `northstar`, `prd`, `epics` answered by someone without the repository's context.
- [ ] **`init` on a real project at 0.7.0** — #126 ran against a synthetic target, which tests CAP-4 weakly. The three findings it produced (#127, #128, #129) were all reachable on a project whose opinions were the installer's; a real one may reach more.
- [x] Whether a reviewer under Antigravity picks the `.agents/agents/` path its instruction names — verified on 2026-11-30 on CLI 1.5.20 (#362's V2 and V3, above: `python-reviewer` opened `.agents/agents/_shared/reviewer-contract.md` and `.agents/agents/python-reviewer/rules/types-and-style.md` from project root).
- [ ] `init` on a greenfield repo — no `AGENTS.md`, no templates, no earlier install. Detection and the five-question interview ran on #76 against a real project with all three; the greenfield path did not.
- [ ] Whether a non-default `- Docs:` path reaches every inception skill, or any of them hardcode `docs/`.
- [x] `--update` on a reviewer that has a lock and a changed rulebook — run on 2026-09-26 for #81's AC5, on `agents/python-reviewer/` with `rules/types-and-style.md` deliberately drifted in a scratch worktree: it re-pinned the lock, rewrote `generatedAt`, and exited 0. Section above.
- [ ] `contract` and `design-doc` on a second run, against a `CONTRACT.md` and a `structure.md` that already exist and disagree with the repository.
- [ ] Whether a reviewer reaches `docs/decisions/` through `structure.md` when its rulebook and the repository conflict.
- [ ] `backlog` on a project with a walking skeleton to start from, and a refinement that reorders against the author's stated preference — every call here was accepted.
- [ ] `sprint` on a backlog item that decomposes into a feature and a chore, and on an iteration with unplanned work to label.
- [x] `init` on an Antigravity project that already has a harness install — the re-run through `assets/upgrade-install.py` — run on 2026-11-04 on CLI 1.4.12 for #343, on a v0.36.0 fixture and a real 2026-09 install, section above.
- [ ] `init` on a project that already has a harness install, beyond the hooks install and the contract copy: an existing `CONTRACT.md` whose compiled rules the installed rulebook must keep, and the guard migration run by the skill (#343's runs left both out).
- [ ] A hook's `PATH` where #355's runs did not reach: under the Antigravity App and the `remote-control` daemon; on Claude Code, beside the `PATH` of the shell that started `claude`, and in a session the desktop app starts. On Antigravity, an agent's reaction to #355's block with no instruction to leave the tree alone.
- [ ] The known-failing validator path at `init` step 1, and the omit and record-as-known-failing answers at step 4.
- [ ] `init` step 3's merge paths with something to merge: issue templates that differ from the plugin's, and an `AGENTS.md` that needs a diff shown before it is touched. On #76 both were byte-identical or already canonical, so neither path ran.
