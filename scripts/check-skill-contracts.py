#!/usr/bin/env python3
"""Fail when a skill has lost an instruction something else depends on.

Skills are prose executed by a model, so their load-bearing sentences are not merely
documentation — other parts of the harness assume they are there. Nothing notices when one
is edited away, because prose has no compiler.

This is a PRESENCE check and it is worth being clear about what that means: it asserts the
instruction is written down, not that a model follows it. Only an eval can check the second,
and `evals/` is unverified. A presence check is the weaker claim, and stating that
plainly is better than implying the stronger one.

Keep the list short. A check that grows to police every sentence becomes an obstacle to
editing prose, and prose that cannot be edited rots — which is a worse failure than the one
this prevents.

Forty-three today. A forty-fourth needs an argument, in the spec that proposes it, for why review cannot
defend that sentence instead — "short" with no number attached is not a limit, and the list
grows one defensible entry at a time. #146 added the twenty-second and twenty-third entries and moved this number
with it, #26 the twenty-fourth, #79 the twenty-fifth, #256 the twenty-sixth without moving it, #263 the
twenty-seventh and twenty-eighth, #262 the twenty-ninth, #166 the thirtieth, #84 the thirty-first to thirty-fourth
and #239 the thirty-fifth and thirty-sixth, both without moving it, #304 the thirty-seventh, #320 the thirty-eighth and #329 the thirty-ninth to forty-first, #340 retired five and replaced them with five, without moving it, #343 the forty-second, #355 the forty-third, and #362 retired one (#147) and replaced it with one, without moving it; a cap that is not moved with the entry reads as already exceeded, and the next author
cannot tell whether the list is at its limit or the sentence is stale — which is how this said twenty-five over twenty-six, and thirty over thirty-six.
"""

import pathlib
import posixpath
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

#: (skill file, required substring, why it must stay)
CONTRACTS = (
    (
        "skills/init/references/reviewer-and-templates.md",
        "inside the agents directory you are installing into",
        "The contract-path guard checks that init NAMES the canonical path; it cannot check "
        "that init says WHERE to put it. The sentence this pins is the only statement of the "
        "destination, and its absence is what produced four placements for one file — #82. "
        "Review cannot defend it: reverting to 'next to it' reads as concision, and what it "
        "removes is the one instruction that stops each install from guessing.",
    ),
    (
        "skills/init/SKILL.md",
        "A project that already carries a `- Mode:` line is an upgrade, never a fresh install",
        "Without it a re-run recreates documents the author deliberately declined, which is "
        "the exact failure the mode was recorded to prevent — the feature undoing itself. "
        "Review cannot defend it: the bullet reads as ordinary advice, and its deletion looks "
        "like trimming, while what it actually restores is `init` overwriting a deliberate "
        "choice. #110 AC9, promised by that spec's T2.",
    ),
    (
        "skills/spec/SKILL.md",
        "In a `minimum`-mode project the backlog is the queue and creating the issue from it is the normal path",
        "Without the scope, the side-door accusation fires on EVERY spec in a project that "
        "never runs sprint as a batch — and a rule that is wrong every time is a rule the "
        "user learns to skip, taking the real one ('no issue, no spec') with it. #110. "
        "Review cannot defend it: deleting the clause reads as tightening a rule, which is "
        "the direction a reviewer waves through, and the damage lands in installs that "
        "never appear in this repository's diffs.",
    ),
    (
        "skills/contract/SKILL.md",
        "The trigger is evidence, not scale",
        "contract's step 1 asks for the last fifty commits and its red flags name copying a "
        "style guide wholesale, so run early it produces a WORSE rulebook rather than an "
        "absent one. Stated as scale instead, a minimum-mode reader concludes the skill is "
        "unavailable to them rather than not yet useful — and mode governs documents and "
        "flow membership, never availability. #110, and #109's availability clause. Review "
        "cannot defend it — and the argument is about DELETION, since a presence check can "
        "only catch that: the sentence is the one place any document says a minimum-mode "
        "project may run this skill AT ALL. Remove it and the skill still reads complete, "
        "while a model executing it in a minimum project has no instruction saying it is "
        "permitted — so it defers or refuses, and the mode silently starts governing "
        "availability, which is the one thing every document here says it never does.",
    ),
    (
        "skills/init/references/document-modes.md",
        "`- Mode: bootstrap`, `- Mode: minimum` or `- Mode: full` on one physical line",
        "Without the line, nothing downstream can tell a deliberate omission from an "
        "abandoned install, and check-document-set.py has nothing to verify against. The "
        "mode is declared, never derived — derivation cannot distinguish the two, which is "
        "the whole of #110. Review cannot defend it: an init that stops writing the line "
        "still installs a working harness, and every check stays green — the loss shows up "
        "only in a project nobody is reviewing, on the day someone asks which set it chose. "
        "#127 added `bootstrap` to the literal: an init that offers only the other two makes "
        "a fresh install declare a document set it did not write, which is the red gate that "
        "issue exists to close.",
    ),
    (
        "skills/init/references/reviewer-and-templates.md",
        "and do it first: for each of the three types the project already has a template for, `git mv` each existing template to the canonical filename for its type",
        "The sentence it replaced read as CONSIDERATE — keep what the team wrote, add only "
        "what is missing — and this one reads as destructive, because it renames their file. "
        "A future editor restoring the kinder wording would be undoing the fix while believing "
        "they were softening an overreach, and every check here would stay green: the damage "
        "lands only in installs that already had templates of their own. #130. Review cannot "
        "defend it for the same reason as the `- Mode:` entry — an init that stops doing this "
        "still installs a working harness everywhere the author can see, and the gate it arms "
        "then fails on a file the instruction told the installer not to create. The needle covers the "
        "ORDER as well as the rename: swapping them back WOULD leave the rename intact and, before this "
        "needle was widened, every check here green, while a second template survives for a type that "
        "already had one — invisible to every guard in the repository, and only in installs that had "
        "templates of their own. Mutation-tested: the swap now reddens this check.",
    ),
    (
        "skills/spec/SKILL.md",
        "A project still in `bootstrap` has neither, so read it as `minimum` here",
        "Step 1 branches on `full` versus not-`full` and has an explicit rule for the line "
        "being ABSENT; a value it does not recognise falls through both, silently — the "
        "model picks a reading and the user never learns a choice was made. #127 AC7. "
        "Review cannot defend it: deleting the clause reads as removing a redundant case, "
        "since `bootstrap` is obviously minimum-like, and what it removes is the only "
        "sentence that makes that obviousness written down.",
    ),
    (
        "skills/init/references/document-modes.md",
        "ask which document set the project is signing up for and record the answer as `- Target: minimum` or `- Target: full`",
        "This sentence is the only producer of `- Target:`. The checker can read the line "
        "perfectly and still never see one, because nothing else causes it to be written — so "
        "its deletion turns three guards into code that is exercised by no install. Review "
        "cannot defend it: asking one fewer question reads as respecting the operator's "
        "attention, and step 2's five-question budget argues for the cut, while what it "
        "removes is the answer the bootstrap window's every message is built from. #141 AC7.",
    ),
    (
        "skills/init/SKILL.md",
        "- Target: <minimum|full — the set the operator chose, read only while Mode is bootstrap",
        "AC7 is a conjunction — question, destination, wiring — and the entry above pins only "
        "the question. Without this one the fenced block can lose the line while every guard "
        "stays green, and `init` is left to infer where the answer goes: a `- Target:` written "
        "into product.md or into prose resolves to nothing, and the checker falls back to the "
        "generic message having never seen it. Silent discard is the failure the line exists "
        "to close, reached by deleting the statement of where it lives. #141 AC7.",
    ),
    (
        "skills/init/SKILL.md",
        "- Validator budget: <whole seconds the quality gate gives the validators before it blocks, 1 to 590; omit it unless they need more than the default 170",
        "This line is the only place an install learns the quality gate's budget exists. Since "
        "#304 a suite that outruns it blocks every turn end until the line is written, and the "
        "block names the line; without the template entry the first a project hears of it is "
        "that block, at the moment it stops them, and Claude Code stops honouring a Stop block "
        "after eight in a row with no tool call. The 'omit it' half matters as much: absent is "
        "the path most projects take, and a line written by default pins a number nobody "
        "measured. Review cannot defend it: the entry reads as one more "
        "optional line in a template of optional lines, and its deletion leaves every install "
        "working until its suite grows past 170 s. #304 AC13; the entry below makes init measure it.",
    ),
    (
        "skills/init/references/verification.md",
        "Read `date +%s` before and after the whole `- Validators:` line, in that same shell, and report the whole seconds to the user whatever they are. The rule: at 85 s or less write no `- Validator budget:` line, over 85 s write twice the measured time and never more than 590, and where the line already exists propose only a raise, as a diff, never lowering a value someone chose. Say why whenever you write or raise it. When twice the time is over 590, write 590 and say plainly that the suite may still be cut off; the remedies are the ones the gate's own block names, a faster suite or the slow validator moved off the `- Validators:` line to CI. The value also stays at or below the shortest `\"timeout\"` a project hook file gives the quality gate, less the 10 s the gate keeps back. That is normally the 590 maximum: Claude Code's rendered settings carry no quality-gate entry, so the gate falls back to its 600 s ceiling, and on Antigravity step 3 renders 600. When a hook file the project keeps holds it lower, write that bound and name the file, because the anchor check fails a line above it; when that bound is below twice the time, give the same warning, with the gate's remedy for it: raise that `\"timeout\"` to 600, or re-run `init`, which renders it.",
        "The template entry above says when a project needs the line; this is the only place "
        "anything finds out whether it does. init already runs the whole '- Validators:' line by "
        "hand, so timing that run is the one measurement an install gets for free, and without "
        "the rule the number is reported, or not, and nothing is written. Review cannot defend "
        "it: it is prose a model executes, and deleting it leaves every install "
        "working, with no line and no complaint, until a slow suite is blocked at every turn "
        "end — the failure #304 made loud and this pre-empts. The pin spans the whole run, "
        "because each sentence fails alone: without the measurement the rule compares 85 s "
        "against a number nobody took; without the warnings a capped line reads as enough; "
        "and a re-run of init that lowered a value someone chose would reintroduce the "
        "block. #320 AC1–AC4, AC3a.",
    ),
    (
        "skills/init/references/verification.md",
        "compare `command -v <word>` in the session's shell with `env PATH=/usr/bin:/bin:/usr/sbin:/sbin sh -c 'command -v \"$1\"' sh <word>`, testing each for a non-zero status, and warn about every word that resolves only in the session's shell",
        "init runs the validators and the gate by hand in the session's shell, and that pass is "
        "recorded, so a hook's `PATH` is first tried at a turn end after an edit. A tool it "
        "lacks then blocks every turn end until a person restarts the host (#355). This "
        "comparison is the one place an install hears of it while that person is still "
        "there. Review cannot defend it: the sentence reads as an optional caveat about the "
        "by-hand run, so trimming it reads as concision, and every install still passes "
        "`init`; the cost shows later, as that block. The needle holds the list of system "
        "directories because a longer one, with Homebrew's added, would stop catching "
        "Homebrew's tools. #355 AC7.",
    ),
    (
        "skills/init/references/hooks-and-migrations.md",
        "On **Claude Code, copy no gate script.**",
        "Since 0.23.0 the Claude Code gates run from the plugin's own hooks file, and a copy "
        "in the project is the drift #245 measured at 90 to 377 lines: a fix that reaches "
        "nobody until someone re-runs `init` in every repository. The plugin's gate stands "
        "down when the project's settings run a copy, so an `init` that copies again puts a "
        "project back on yesterday's gate with nothing to say so. Review cannot defend it: "
        "restoring the copy reads as making a project self-contained, which is the "
        "argument that held for Antigravity and still does there. #256 AC4.",
    ),
    (
        "skills/init/references/hooks-and-migrations.md",
        "On a re-run, run `upgrade-install.py` before copying anything",
        "The re-run is where a project's edit to a copied gate or hooks file is lost: a copy "
        "made over it replaces the edit silently, which #343's AC3 forbids, and only the script "
        "can tell an edited copy from a text this plugin shipped. Review cannot defend it: "
        "dropping the step reads as simplifying the upgrade to 'copy the set again', which is "
        "what the bullet said before #343. #343 AC1, AC3.",
    ),
    (
        "skills/init/references/hooks-and-migrations.md",
        "Make sure every project-side gate copy carries a runner before any entry leaves the line",
        "The order of #340's migration is the fix. A project whose harness checks leave the `- "
        "Validators:` line while an Antigravity gate copy from before the runner still runs at "
        "turn end has turn ends that run none of the harness checks, and nothing blocks: the "
        "line is empty of them and the old gate never runs the runner. Review cannot defend "
        "it: reordering the steps reads as tidying a list, and the damage lands only in "
        "installs this repository never sees. #340 AC8.1.",
    ),
    (
        "skills/init/references/hooks-and-migrations.md",
        "names its copy by a relative or absolute path, or through `$CLAUDE_PROJECT_DIR`",
        "The migration's first step tells a user what an unmigrated project runs: the plugin's "
        "gates stand down on an entry that runs a copy. That holds only for the entries "
        "plugin-gate.sh can resolve, and an entry reaching the copy any other way runs both "
        "gate sets, two blocks for one failure. Stated without the condition, the sentence "
        "was #262: a downstream project wrote the form Claude Code's hooks documentation asks "
        "for and got both. Review cannot defend it, and the record shows that twice: the "
        "unconditional sentence passed review at #256, which wrote it, and at #263, which "
        "rewrote the bullet around it. Without its condition the sentence still reads as "
        "complete, and the condition reads as qualification a reviewer could trim.",
    ),
    (
        "skills/init/references/verification.md",
        "Every gating validator runs clean on the current tree, run by hand in the session's own shell",
        "The session's shell is where implement's loop and every reviewer run the "
        "validators, and it is the one place the plugin's turn-end environment does not "
        "reach: CLAUDE_PLUGIN_ROOT is documented absent there, and GATE_SDD_PLUGIN_ROOT "
        "arrives only through the SessionStart hook. An init that verifies only through "
        "the gate declares success on a tree whose validators pass at turn end and fail "
        "for implement and the reviewer — two verdicts for one tree, which is #264. Review "
        "cannot defend it: dropping the by-hand half reads as removing a redundant second "
        "run of the same commands.",
    ),
    (
        "skills/init/references/ci-and-checks.md",
        "On Claude Code, copy none of them into the project and put none on the `- Validators:` line",
        "A copy in scripts/, named on the line, is where a guard fix stops: the plugin updates "
        "and the copy does not, which is #340 and what CAP-5 and LV-5 rule out. An init that "
        "copies again puts every new project back on the version it installed, and a copy left "
        "on the line runs beside the gate's checks with nothing to say it is stale. Review "
        "cannot defend it: copying the guard and adding it to the line reads as the thorough "
        "install, and this repository runs its checks from source, so it has no copy to go "
        "stale in its own diffs. #340 AC8.",
    ),
    (
        "skills/init/references/ci-and-checks.md",
        "On Claude Code that is `sh .gate-sdd/hooks/harness-checks.sh`",
        "The turn-end gate runs only when source changed, and a document is never source, so "
        "CI is the one place the document-set and cascade checks bite on a documents-only "
        "change. Before #340 the route was each check's own CI line; now it is the runner from "
        "the plugin checkout, and this sentence is the only place an install learns the "
        "command. Review cannot defend it: a CI suggestion reads as optional, and its absence "
        "is a check that says nothing. #340 AC1, AC3.",
    ),
    (
        "skills/init/references/ci-and-checks.md",
        "run `check-unreviewed-work.sh` in the project's CI, on pull requests",
        "The only layer of #26's fix that cannot be stepped around is the CI one, and this "
        "sentence is the only route by which an install gets it. Since #340 it runs from the "
        "plugin checkout on Claude Code, so a fix reaches it with the checkout, and nothing is "
        "copied. Delete it and every new project is back to a review gate that one `git "
        "checkout` silences. It must NOT join the `- Validators:` line: the review gate "
        "already asks this question on turn end. Review cannot defend it: the deletion reads "
        "as trimming an optional CI suggestion.",
    ),
    (
        "skills/implement/SKILL.md",
        "run the validators named in `.steering/tech.md`, then the harness checks the digest names",
        "Since #340 the `- Validators:` line no longer names the harness checks: the quality "
        "gate runs them before it. implement's loop and its review step run what this skill "
        "names, so without the clause a branch goes green by hand and blocks at turn end on a "
        "harness check nobody ran, or a review reports validators passing that the gate then "
        "fails. Review cannot defend it: the gate already runs them, so the clause reads as "
        "redundant. #340 AC3.",
    ),
    (
        "skills/init/references/verification.md",
        "Check whether it can actually be invoked",
        "AC3 is a conjunction — verify AND instruct. Pinning only the instruction let the "
        "verification half be deleted with this check still green, which is a presence check "
        "asserting the wrong half rather than merely a weak one.",
    ),
    (
        "skills/init/references/verification.md",
        "tell the user to restart before their first `implement`",
        "Without it, init leaves every project where implement's inline fallback is "
        "guaranteed, so the first review of the first spec is a self-review and the "
        "receipt cannot say otherwise. See #9, and #25 which depends on this.",
    ),
    (
        "skills/init/SKILL.md",
        "the rules this project compiled for itself, which step 3 keeps rather than replaces",
        "Step 1's inventory is what tells step 3 the rulebook is the project's. Without the row "
        "it named `.claude/` and `.agents/` as directories and never the reviewer inside them or "
        "the contract it answers to, which is #84's root cause. Review cannot defend it: a table "
        "row reads as one more signal among seven, and its loss looks like nothing.",
    ),
    (
        "skills/init/references/reviewer-and-templates.md",
        "A reviewer already in the agents directory is the project's, not a reference to replace",
        "The upgrade branch of step 3's reviewer bullet. Without it the bullet knows only the "
        "fresh install, and a re-run copies a reference rulebook over the one `contract` "
        "compiled — #84. check-locks.py now fails on the result, but only after the rulebook "
        "is gone; this sentence is what keeps it from going.",
    ),
    (
        "skills/init/references/reviewer-and-templates.md",
        "look in history before installing anything",
        "The stripped branch. The rulebook a contract cites is usually still in git, and "
        "without this sentence the only route left is `contract` recompiling from the contract's "
        "one-line rows — a worse rulebook than the one history holds. #84, clarification 2.",
    ),
    (
        "skills/init/references/reviewer-and-templates.md",
        "Re-pin with `--update` only a drift the user confirms was deliberate",
        "init edits nothing in a rulebook it keeps, so an unconditional re-pin changes nothing "
        "when there is no drift and silently accepts the drift when there is: the lock "
        "agreeing with whatever is on disk. #84's first review, MEDIUM. Review cannot defend "
        "it: 're-pin after any change' reads as the same advice, one word shorter.",
    ),
    (
        "skills/implement/SKILL.md",
        "waiting means keeping the turn open",
        "The review gate fires on turn end. A turn stays open across tool calls, so a spawned "
        "review CAN be waited for — the failure is emitting a final message while it runs, "
        "because each one ends the turn and re-arms the gate. See #27, and docs/verified.md "
        "for the observation.",
    ),
    (
        "skills/spec/SKILL.md",
        "folded into a single task that ends green",
        "The shapes table states what the first task is, which is the same subject as "
        "`implement`'s loop and the templates' Tasks blocks. Left saying the first task is "
        "a failing test, it is a third document disagreeing with the two that were "
        "reconciled in #10 — and the one a spec author reads FIRST.",
    ),
    (
        "skills/implement/SKILL.md",
        "task is one COMPLETE Red-Green-Refactor cycle",
        "Without it, `implement`'s loop and the spec templates disagree about what a task "
        "is, and the templates lose the argument silently — a reader who splits red from "
        "green again gets a turn that ends red and no sentence explaining why. "
        "check-templates.py guards the templates; this guards the sentence that says what "
        "the templates were folded FOR. See #10.",
    ),
    (
        "skills/implement/SKILL.md",
        "Do not propose archiving, and do not open a follow-up pull request",
        "The closing step is where the chain says what comes next, and while it said "
        "archive, every merged spec bought a second pull request whose entire diff was a "
        "git mv. Deleting this clause restores that silently — the flow reads fine either "
        "way, which is exactly the failure prose has no compiler to catch. See #52.",
    ),
    (
        "skills/archive/SKILL.md",
        "to be noise — not after every merge",
        "Pins the `description:` line, and is worded so only that line can satisfy it — the "
        "body says the same thing twice in near-miss forms and README.md uses the bare "
        "phrase, so a shorter needle would let a reverted description pass on a match "
        "found elsewhere in the file. That line is what a harness surfaces "
        "before the body is ever loaded, so it alone decides whether the skill is invoked per "
        "merge or per noisy directory — reverting it puts a git mv back on the critical path "
        "of every issue for any consumer whose model never opens the file. The body's fuller "
        "statement of the same rule is deliberately left to review; one needle can assert one "
        "string, and this is the string a consumer acts on. See #52.",
    ),
    (
        "skills/implement/SKILL.md",
        "Never record `subagent` for a review you ran inline",
        "reviewed_by is only worth having if it is written honestly. See #9.",
    ),
    (
        "skills/implement/SKILL.md",
        "The version bump lands here, after the receipt — never as a task",
        "review-gate.sh arms when a spec has no unticked tasks. Delete this and the bump "
        "goes back to being the last task, which holds one box unticked for the whole "
        "review and keeps the gate silent through the one stretch it exists to cover. "
        "Review cannot defend the sentence: a deleted step is plainly visible in a diff, "
        "but its SIGNIFICANCE is not — the flow reads correctly either way — and what its "
        "removal restores is a gate that says nothing, not a defect anyone can see. "
        "See #113.",
    ),
    (
        "skills/implement/SKILL.md",
        "Invoke `<name>` directly via `invoke_subagent` when it is in this session's available subagents; only when `<name>` is not loaded in this session, read `.agents/agents/<name>.md` (or `.claude/agents/<name>.md`) and register it via `define_subagent` (`Name`, `Description`, `SystemPrompt`, `EnableWriteTools: true`, `EnableSubagentTools: false`, `EnableMCPTools: false`), or delegate to a `self` subagent",
        "Antigravity auto-discovers `.agents/agents/<name>.md` at session start (enforcing "
        "read-only + `run_command` at the tool layer), while `define_subagent` bundles file "
        "writes and `run_command` under `EnableWriteTools` (`EnableWriteTools: false` strips "
        "`run_command`, leaving a reviewer unable to run `git diff` or validators) and takes "
        "PascalCase flags (#362, replacing #147). Review cannot defend it: flipping "
        "`EnableWriteTools: true` back to `false` reads as hardening a read-only reviewer, "
        "dropping the primary `invoke_subagent` route reads as unifying onto one registration "
        "path, and either breaks Antigravity reviews silently.",
    ),
    (
        "skills/init/SKILL.md",
        "Which harness(es) should this project configure? [1] Claude Code, [2] Antigravity, [3] Both",
        "When harness detection is ambiguous or neither is detected, init must interview the "
        "operator rather than silently defaulting to Claude Code. Review cannot defend it: "
        "silently defaulting reads as zero-friction onboarding, while what it actually causes "
        "is Antigravity users getting an incomplete or Claude-polluted installation. #146.",
    ),
    (
        "skills/init/SKILL.md",
        "CLAUDE.md for Claude Code, GEMINI.md for Antigravity, or both",
        "The harness pointer must match the active target so canonical AGENTS.md is reachable. "
        "Review cannot defend it: generating only CLAUDE.md reads as normal legacy behavior, "
        "leaving Antigravity agents without GEMINI.md root rule context. #146.",
    ),
    (
        "skills/init/SKILL.md",
        "`CLAUDE.md` imports it with a line reading `@AGENTS.md`",
        "Under Claude Code's default Project instructions value a CLAUDE.md suppresses native "
        "AGENTS.md reading, and a prose pointer loads it only if the model decides to open it, "
        "so the canonical context file is absent at session start (#239, docs/verified.md). "
        "Review cannot defend it: 'point to it' reads as the same instruction, shorter.",
    ),
    (
        "skills/init/SKILL.md",
        "**On Antigravity, `GEMINI.md` is a symlink to `AGENTS.md`**",
        "Antigravity CLI 1.3.3 expands no @-import and follows no prose pointer in GEMINI.md, "
        "and reads no project AGENTS.md on its own; only a symlink or inline content loads it "
        "(#239, docs/verified.md). Review cannot defend it: a GEMINI.md mirroring CLAUDE.md's "
        "@AGENTS.md reads as consistency, and it loads nothing.",
    ),
    (
        "skills/sprint/SKILL.md",
        "creates no parallel record",
        "#79. The rule used to read \"writes no document\", which is true of the tracker and "
        "false of the backlog this skill read at step 1 — so creating issues left the list "
        "describing them as unissued, and no sentence anywhere said who fixed it. The pinned "
        "sentence carries BOTH halves: the narrowed rule, and the write-back it permits. "
        "Review cannot defend it, and the direction of the damage is what makes that true: "
        "reverting to \"writes no document\" reads as tightening a rule, which is the "
        "direction a reviewer waves through, and what it actually restores is a document "
        "false by construction from the moment this skill returns.",
    ),
    (
        "reviewers/_shared/reviewer-contract.md",
        "end your turn: write no file, the receipt included; fix nothing; start no agent; and do not poll for the receipt",
        "Antigravity runs a workspace's Stop hooks in a subagent's own turn (#329, measured on "
        "CLI 1.4.7), so the reviewer meets the gates' blocks, each written to the author: run the "
        "reviewer, write the receipt, fix the validator, wait. Without this sentence a reviewer "
        "takes them as its own and loops, and on the self route, which keeps its write tools, it "
        "can edit the diff it is reviewing. Review cannot defend it: deleting it reads as trimming "
        "a harness-specific aside from a harness-neutral contract.",
    ),
    (
        "skills/implement/SKILL.md",
        "then end the reviewer with `manage_subagents`",
        "On Antigravity the gates re-enter a finished reviewer until its receipt clears them or "
        "the cap of 10 continuations runs out, and the parent hears it has gone idle only then "
        "(#329, measured on CLI 1.4.7). The kill ends that, and it comes after the receipt, so a "
        "CLEAN receipt still clears the reviewer if the kill fails. Review cannot defend it: "
        "dropping the kill reads as dropping cleanup, and swapping the two reads as neutral.",
    ),
    (
        "skills/implement/SKILL.md",
        "its prompt must forbid writing any file, the receipt included",
        "Both unloaded fallback routes (`define_subagent` with `EnableWriteTools: true`, needed "
        "to retain `run_command`, and `self`) keep write tools, and the gates' blocks tell "
        "their reader to fix findings and write the receipt (#329, #362). Without the ban "
        "the fallback reviewer can carry them out on the diff it is reviewing. Review cannot "
        "defend it: without the sentence, the fallback routes read as equivalent to the "
        "tool-restricted `.agents/agents/<name>.md` custom subagent.",
    ),
)

def flat(s: str) -> str:
    """Collapse whitespace runs so a phrase matches across a line wrap.

    Needles are hand-written on one line; the prose they match is wrapped and rewrapped
    constantly, so a literal substring test reports a phrase missing while it is plainly
    there. A check that fails on reflowing is a check that gets deleted rather than fixed.

    Deliberately names no example. Two earlier versions named one and each failed
    differently: naming the file became ambiguous when that file gained a second contract,
    and naming the needle was a paraphrase that could not be grepped for. The reason this
    function exists is general and needs no exhibit.
    """
    return re.sub(r"\s+", " ", s)


if len(CONTRACTS) < 2:
    print(
        "check-skill-contracts: fewer than two contracts listed, so this guard is checking "
        "almost nothing. An empty work-set must not report success — see #16.",
        file=sys.stderr,
    )
    sys.exit(1)

missing = []
for rel, needle, why in CONTRACTS:
    path = ROOT / rel
    if not path.is_file():
        missing.append((rel, needle, f"{rel} does not exist"))
        continue
    try:
        content = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        missing.append((rel, needle, f"cannot read {rel}: {exc}"))
        continue
    if flat(needle) not in flat(content):
        missing.append((rel, needle, why))


# #363 AC4: every non-SKILL.md Markdown file under skills/<name>/ (e.g. skills/init/references/*.md
# and skills/spec/templates.md) must be explicitly linked by a Markdown link from its owning
# skills/<name>/SKILL.md. Otherwise a split or new reference file can pass contract checks while
# remaining unreachable to an agent that activates the skill.
MD_LINK_RE = re.compile(r"\]\(([^)\n]+)\)")


def extract_relative_md_links(text: str) -> set[str]:
    """Return normalized POSIX relative paths from Markdown links, rejecting URLs, absolute paths, and `..`."""
    links: set[str] = set()
    for m in MD_LINK_RE.finditer(text):
        raw = m.group(1).strip()
        if not raw:
            continue
        if raw.startswith("<"):
            close = raw.find(">")
            if close == -1:
                continue
            target = raw[1:close].strip()
        else:
            target = raw.split(None, 1)[0]
        target = target.split("#", 1)[0].split("?", 1)[0].strip()
        if not target or target.startswith("/") or "\\" in target:
            continue
        first_seg = target.split("/", 1)[0]
        if ":" in first_seg:
            continue
        parts = target.split("/")
        if any(seg == ".." for seg in parts):
            continue
        norm = posixpath.normpath(target)
        if norm in ("", ".") or norm.startswith("/") or norm == ".." or norm.startswith("../"):
            continue
        links.add(norm)
    return links


def walk_md_files(directory: pathlib.Path, out_files: list[pathlib.Path], errs: list[str]) -> None:
    try:
        entries = sorted(directory.iterdir())
    except OSError as exc:
        errs.append(f"cannot read {directory.relative_to(ROOT)}: {exc}")
        return
    for entry in entries:
        try:
            is_dir = entry.is_dir()
        except OSError as exc:
            errs.append(f"cannot stat {entry.relative_to(ROOT)}: {exc}")
            continue
        if is_dir:
            walk_md_files(entry, out_files, errs)
        elif entry.suffix == ".md":
            out_files.append(entry)


ref_errors: list[str] = []
ref_checked = 0
skills_dir = ROOT / "skills"
if not skills_dir.is_dir():
    ref_errors.append("skills/ directory does not exist")
else:
    try:
        skill_dirs = sorted(d for d in skills_dir.iterdir() if d.is_dir())
    except OSError as exc:
        ref_errors.append(f"cannot read skills/: {exc}")
        skill_dirs = []
    if not skill_dirs and not ref_errors:
        ref_errors.append("skills/ has no skill directories")
    for sdir in skill_dirs:
        md_files: list[pathlib.Path] = []
        walk_md_files(sdir, md_files, ref_errors)
        skill_md = sdir / "SKILL.md"
        refs = [p for p in md_files if p != skill_md]
        if not refs:
            continue
        if not skill_md.is_file():
            ref_errors.append(f"{sdir.relative_to(ROOT)} has reference file(s) but no SKILL.md")
            continue
        try:
            skill_text = skill_md.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as exc:
            ref_errors.append(f"cannot read {skill_md.relative_to(ROOT)}: {exc}")
            continue
        linked = extract_relative_md_links(skill_text)
        for ref_path in refs:
            ref_checked += 1
            rel_to_skill = ref_path.relative_to(sdir).as_posix()
            if rel_to_skill not in linked:
                ref_errors.append(
                    f"{ref_path.relative_to(ROOT)} is not linked from {skill_md.relative_to(ROOT)} "
                    f"(expected a relative Markdown link to {rel_to_skill!r})"
                )

if missing or ref_errors:
    print("check-skill-contracts FAILED", file=sys.stderr)
    for rel, needle, why in missing:
        print(f"  {rel} no longer contains: {needle!r}", file=sys.stderr)
        print(f"      {why}", file=sys.stderr)
    for err in ref_errors:
        print(f"  {err}", file=sys.stderr)
    sys.exit(1)

print(
    f"check-skill-contracts: {len(CONTRACTS)} skill contract(s) present; "
    f"{ref_checked} skill reference file(s) linked"
)
