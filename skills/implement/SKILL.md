---
name: implement
description: Execute an approved .specs/<slug>/spec.md through the TDD Red-Green-Refactor loop, then pass the mandatory reviewer gate before any PR. Use after a spec has been reviewed and approved.
---

# implement — Build a spec, task by task

## Preconditions

- A spec exists at `.specs/<slug>/spec.md`. If `<slug>` is omitted, list the live specs and ask which one.
- Its `Status` is `approved`. If it is `draft`, say so and ask before starting — implementing an unreviewed spec is how a misread requirement becomes a merged branch. If it is `done` or `archived`, this is a resume or a mistake; establish which.
- The branch is `<slug>`. Offer to create it from the default branch.
- `.steering/tech.md` names this project's validators and its reviewer. **Read it now; never assume commands.** The quality gate also runs the harness checks before them, from its own tree, and the session's digest names the command that runs them by hand, on its `Harness checks:` line. Wherever this skill says to run the validators, run the validators named in `.steering/tech.md`, then the harness checks the digest names (#340).

## The loop

For each task in the spec's Tasks list, in order:

1. **Red** — write the failing test the task names. Run it. Confirm it fails **for the stated reason**, not for a setup error. A test that fails because of a typo has proved nothing.
2. **Green** — the smallest implementation that passes. Run the tests.
3. **Refactor** — clean up under green tests. Re-run the validators, then the harness checks the digest names.
4. Tick the task, then make one commit scoped to that task, in this project's commit convention (see `.steering/tech.md`).

## Review gate — mandatory

When every task is committed and the validators pass:

1. Run the full validator set from `.steering/tech.md`, then the harness checks the digest names. Set the spec `Status: done`.
2. **Invoke the reviewer subagent** named in `.steering/tech.md`, asking it to review the branch diff against the default branch, and against `.specs/<slug>/spec.md`. **Invoke it and wait for its result in the same turn. Do not spawn it and carry on.** The review gate runs on turn end, so it assumes the review finished inside the turn. **If your harness returns from the invocation immediately and notifies you later, waiting means keeping the turn open** — keep issuing read-only calls until the result arrives, and emit no final message before it does. Completion normally arrives as a notification without being asked for; if your harness lists running agents, that listing can be polled instead. A turn that has not ended cannot trip a gate that fires on turn end. Announcing that you are waiting *is* ending the turn, and it re-arms the gate every time — that mistake cost twenty-five turns in the repository this harness was built in. Nothing useful can happen during a review anyway, because touching the files it is reading is exactly what must not happen.

   **How to invoke the reviewer depends on your harness:**
   - **Claude Code**: Subagents defined in `.claude/agents/<name>.md` are auto-discovered by the subagent runner and can be invoked directly by name.
   - **Antigravity**: Custom subagents in `.agents/agents/<name>.md` load at session start (`subagent: true`, `mainAgent: false`, `tools: [read_file, run_command, manage_task]`, enforcing read-only shell access at the tool layer). Invoke `<name>` directly via `invoke_subagent` when it is in this session's available subagents; only when `<name>` is not loaded in this session, read `.agents/agents/<name>.md` (or `.claude/agents/<name>.md`) and register it via `define_subagent` (`Name`, `Description`, `SystemPrompt`, `EnableWriteTools: true`, `EnableSubagentTools: false`, `EnableMCPTools: false`), or delegate to a `self` subagent via `invoke_subagent` only where `define_subagent` is unavailable:
     1. *Primary — custom subagent on disk*: Invoke `<name>` via `invoke_subagent`. Its `.agents/agents/<name>.md` frontmatter grants `read_file`, `run_command`, and `manage_task` (plus runtime-injected `send_message`) and withholds every file-write and subagent tool.
     2. *Unloaded fallback — `define_subagent` or `self`*: Used only before restarting after `init` or when `.agents/agents/<name>.md` was added or edited during this session. `define_subagent` bundles file writes and `run_command` under `EnableWriteTools` (`EnableWriteTools: false` strips `run_command`), and a `self` subagent keeps every write tool, so on either fallback route its prompt must forbid writing any file, the receipt included, and starting any agent.
     Every subagent route runs outside this session's context, providing reviewer independence, and records `reviewed_by=subagent`.

   If no subagent route can run at all — `<name>` is not loaded on a harness without dynamic registration, neither `define_subagent` nor `self` is available, or the harness has no subagents — run its procedure yourself from its agent file and record `reviewed_by=inline`.

   **On Antigravity, the reviewer meets this project's gates too.** Antigravity runs the workspace's `Stop` hooks in a subagent's own turn, so when the reviewer finishes, the gates block it on a receipt only you can write. They re-enter it until the receipt clears them or the cap of 10 continuations runs out, and only then are you told it has gone idle. Its report reaches you as its message, or as that notice, which carries its last response. When it arrives, write the receipt from its Receipt block at once, CLEAN or BLOCKED, then end the reviewer with `manage_subagents` (`kill`). After fixing a BLOCKED review, invoke a fresh reviewer (re-registering first if using `define_subagent`).
3. Address every **BLOCKER** and **HIGH** through the TDD loop: a failing test, then the fix. Re-run the reviewer until none remain. Triage MEDIUM/LOW/INFO explicitly — fixed, or recorded with a reason.
4. **Write the receipt.** The reviewer is read-only, so you record its result at `.specs/<slug>/.review-receipt`, copying its Receipt block verbatim:

   ```
   reviewed_sha=<git rev-parse HEAD at review time>
   reviewer=<reviewer name>
   verdict=CLEAN|BLOCKED
   blockers=<n>
   high=<n>
   reviewed_at=<YYYY-MM-DDTHH:MM:SSZ>
   reviewed_by=subagent|inline
   ```

   `reviewed_by` records **how** the review was obtained, not who ran it. `subagent` means the reviewer ran as its own agent, outside this session's context, which is the independence the whole layer exists to provide. `inline` means step 2's fallback was taken and the author of the diff ran the reviewer's procedure themselves — still useful, since it finds real defects, but not independent, and a reader of the receipt cannot tell the difference unless you write it down. **Never record `subagent` for a review you ran inline.** It is the same lie as a receipt for a review that did not happen, one step quieter.

   The review gate reads this file and refuses to end a turn when a spec whose tasks are all ticked has no receipt, a non-CLEAN one, or one whose `reviewed_sha` predates a later source change.

   **Never write a receipt for a review that did not run.** The gate catches omission and staleness; a fabricated receipt defeats the only mechanical check in the flow, and it defeats it silently.
5. **Bump the version, if this project carries one.** `.steering/tech.md` says whether a release moves a version and which paths count as shipped. **The version bump lands here, after the receipt — never as a task.** The review gate arms when a spec has no unticked tasks, so a task held back until after the review keeps one box unticked for the whole review, and the gate stays silent through exactly the stretch it exists to cover. That is #113, found on a spec whose last task was the bump. The bump belongs with the other work that lands after the receipt, not in the Tasks list. A manifest normally sits outside the project's `Source globs`, so this does not re-stale the receipt; if it sits inside them, re-review.
6. Run `worklog`. The entry is committed on this branch, so it ships inside this issue's single pull request rather than in one of its own. Then summarize the diff and propose that PR, closing its issue.

   **That PR is the last step. Do not propose archiving, and do not open a follow-up pull request for it.** Moving a shipped spec into `.specs/_archive/` is a sweep run on request, whenever `.specs/` has grown noisy enough to be worth a minute — a `git mv` is not a change that earns a branch, a review and a merge of its own. Nothing downstream is waiting on it either: the review gate reads the specs the current branch carries, which are the one named for it and the ones it adds against the default branch, so it cannot see a shipped spec still sitting in `.specs/`.

## Rules

- **Never write implementation code before its failing test exists.**
- One task, one commit. No batching, no half-tasks.
- **A task is one COMPLETE Red-Green-Refactor cycle, so a task ends green and is one commit.** Red and green are not separate tasks. The quality gate runs the project's validators on turn end, so a task that is only the red half cannot be committed without ending the turn red — the harness would be blocking its own prescribed workflow. If you are holding a spec whose tasks still split the pair, fold them as you go and say so; the templates were fixed in #10 but a spec written before that keeps the split it was authored with.
- **If a task proves the spec wrong, stop.** Amend `.specs/<slug>/spec.md`, say what changed and why, and get agreement before resuming. Do not code around a spec you no longer believe.
- Match the surrounding code. `.steering/structure.md` says where code belongs.
- Do not open a PR before the reviewer pass is clean of BLOCKER/HIGH.
- Commits landing **after** the review — the work-log entry, the `Status: done` flip, the version bump — do not invalidate the receipt; the gate only re-triggers when reviewable source changes. Fixing a finding *is* source: re-review, and rewrite the receipt.
