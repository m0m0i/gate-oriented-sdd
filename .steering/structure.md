# Structure — gate-oriented-sdd

The repository root is simultaneously a Claude Code plugin, a Claude Code marketplace, and an Antigravity plugin. Nothing is nested and nothing is duplicated, because the three formats do not collide.

| Path | Holds | Shipped to consumers |
| :-- | :-- | :-- |
| `skills/<name>/SKILL.md` (+ linked references) | one skill each, read by both harnesses (≤24,000 trimmed UTF-8 body bytes; optional frontmatter-free reference files under `skills/<name>/` or `skills/<name>/references/`, #363) | yes |
| `reviewers/<name>.md` + `reviewers/<name>/rules/` | reference reviewers (Claude Code frontmatter in source) and their hash-pinned rulebooks, copied into a project by `init` and registered by neither harness from the plugin | yes |
| `reviewers/_shared/`, `reviewers/_template/` | the reviewer contract, and the starting point for an unrecognised stack | yes |
| `hooks/*.sh` | the gates, and `harness-checks.sh`, the quality gate's runner for the harness checks; `hooks/templates/` renders into projects | yes |
| `assets/` | the harness checks, which the quality gate runs from here and `init` copies into an Antigravity project's `.agents/hooks/` (#340); `check-unreviewed-work.sh`, which a project's CI runs; `upgrade-install.py`, which makes and upgrades an Antigravity install (including rewriting SDD reviewer YAML frontmatter in `.agents/agents/` with body and rulebook intact, #362), and `shipped-texts.json`, its table of every text each copied file has had (#343, ADR-11), which a change to a copied file rebuilds with `scripts/build-shipped-texts.py`; and files copied into projects — issue templates, directory contracts | yes |
| `scripts/` | this repo's own guards, run by CI; the git hooks under `scripts/git-hooks/` that run the leakage guard at commit and push, and `install-git-hooks.sh`, which installs them in a clone (#360); the gh guard under `scripts/claude-hooks/`, a Claude Code `PreToolUse` hook that scans what a session's `gh` writes would send, its table's generator, and `install-gh-hook.sh`, which installs it for the user (#361, ADR-13); and `build-shipped-texts.py`, which builds `assets/shipped-texts.json` from this repository's history | no |
| `docs/` | the inception documents — north star, PRD, epics, backlog, contract, design — and fidelity, layout, verified behaviour | no |
| `docs/decisions/ADR-<n>-<slug>.md` | one contested decision each, append-only | no |
| `evals/` | under development — authored, unverified | no |

The seams between these — what crosses each, who produces and consumes it, and which guard makes a disagreement loud — are `docs/DESIGN.md`. The decisions behind the layout, with the alternatives they rejected, are `docs/decisions/`.

**Tests live under `scripts/test-gates/`**, one file per subject and not beside the code, and `scripts/test-gates.sh` runs them all in the order it lists (ADR-14). There is no test framework: the gates are shell, so their tests are shell, and each case builds a throwaway git repository in a temp directory. A new gate behaviour needs a new case in its subject's file — that is the project's whole notion of test coverage. The count is the suite's — run it rather than trusting a number here, which is what #115 settled for the same claim in both READMEs.

There is no `agents/` directory and no `rules/` directory, on purpose: Claude Code registers every Markdown file under a plugin's `agents/` and Antigravity's loader processes it too, and this plugin ships no agents (#235, ADR-7); Antigravity's plugin loader also injects every Markdown file under `rules/` into every session across the machine, and this plugin ships no global rules (#364; root `AGENTS.md` is repo-internal contributor context excluded from `dist/gate-sdd.zip`). `reviewers/*/rules/*.md` and the contract deliberately carry **no frontmatter**. They are reference material the reviewer loads on demand, and with frontmatter they register as agents in the project they are copied into. `scripts/check-manifests.py` holds all three.

## Where the harness's own instance lives

`.steering/`, `.specs/`, `.work_logs/`, and `.claude/` are this repo dogfooding itself. They are not shipped. `.claude/agents/gate-sdd-reviewer/` is the project's own reviewer and is unrelated to the three reference reviewers in `reviewers/`, which are the product. The two ways this instance deviates from an ordinary install — hooks run from source, reviewer unpinned — are ADR-6.
