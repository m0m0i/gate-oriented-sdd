# Contributing

## The bar for a rule

Every rule in a rulebook must be:

- **Specific.** It names a property that must hold, not a virtue to aspire to. "Be careful with concurrency" is not a rule; "shared mutable state across tasks names its lock, queue, or immutability" is.
- **Checkable.** Two reviewers reading the same diff should flag the same lines. If a rule's application is a matter of taste, it will be argued with and then ignored.
- **Not already enforced.** If the linter or type checker catches it, delete the rule. Duplicated enforcement produces double findings and teaches people to skim the report.
- **Justified by a failure.** State what goes wrong when it is violated. A rule whose rationale is "it reads better" loses every argument it is ever in.
- **Cited.** A rule id, so a finding can be argued with in a commit message six months later.

Six to ten rules per file. A rulebook nobody finishes is a rulebook nobody applies.

## The bar for a change to the enforcement layer

The gates are the reason this repo exists. A change to `hooks/` must:

1. Keep both blocking channels. One script emits JSON for Antigravity **and** exits 2 for Claude Code. A change that serves one harness only is a change that makes the other silently advisory.
2. Keep the gate narrow. It stays silent on merged branches, mid-implementation turns, and post-review documentation commits. A gate that fires on ordinary turns gets switched off, and a switched-off gate protects nothing.
3. Come with a case in its subject's file under `scripts/test-gates/`, which `scripts/test-gates.sh` runs. 67 paths are covered; a 68th behaviour needs a 68th test.

## Releasing

**Bump `version` in both manifests, or the release does not exist.** A consumer running `claude plugin update` against an unchanged version is told "already at the latest version" and silently keeps the old content — the update appears to succeed and nothing changes.

This used to be a habit. It is now a check: `scripts/check-version-bump.py` fails a pull request that touches `skills/`, `reviewers/`, `hooks/`, `assets/`, or a manifest without moving the version, and `scripts/check-manifests.py` still fails when the two manifests disagree about what that version is. Six commits shipped before the guard existed and none of them reached anyone, including a fix to the reviewer template (`reviewers/_template/reviewer.md` now) that every non-TS/Python/Dart project needed.

**A change to a file `init` copies rebuilds the shipped-texts table.** Run `python3 scripts/build-shipped-texts.py` and commit `assets/shipped-texts.json` with the change. A re-run of `init` reads that table to tell a text this plugin shipped from a project's edit, so a copied file whose new text is missing from it would read as an edit on every install. `scripts/test-gates.sh` fails until it is rebuilt, and asks for a rebuild after merging the default branch when the branch's table fell behind it (#343, ADR-11).

**A `#non-breaking` change still needs a bump.** Semver describes compatibility; the updater cares about reachability. An unreachable fix is not a fix, and the marker is about the first thing while the problem is the second.

Editing `docs/`, `evals/`, `scripts/`, CI, or the READMEs does not require a release, and the guard stays quiet for those. That exemption is what keeps it from firing on most PRs — a guard that cries wolf gets deleted, which is the same argument `rules-lock.json` makes about hashing live documentation.

```bash
claude plugin tag        # creates {name}--v{version}, validating manifest against marketplace entry
```

## Markdown is not hand-wrapped

A paragraph is one line, and the reader's app decides the width. This applies to every Markdown file in the repository — skills, rulebooks, steering, specs, work logs, documents. Do not break prose at a column, and do not "fix" a long line you find.

It is written down because nothing enforces it and it was already inferred wrongly once: a reviewer twice cited "repo convention" for a wrap width it had taken from the file it was reading, which had been written minutes earlier in the same session. A convention nothing states gets enforced from whatever happens to be nearby.

Tables and YAML front matter keep their line breaks — those are structure, not wrapping. So do the machine-read `- Validators:` / `- Reviewer:` / `- Source globs:` / `- Docs:` / `- Owns:` / `- Mode:` / `- Target:` / `- Validator budget:` lines in `.steering/`, which the gates read with `sed … | head -1` and which must each stay on one physical line for a different reason, and `- Specs before bootstrap:`, which the quality gate reads only to key its pass record on and the document-set check reads with the same expression.

A fence keeps its line breaks when it holds literal code, output, or a line-sensitive format — and **the fence's language tag decides which, because the property that matters is the content and not the delimiter.** A ` ```markdown ` fence quotes Markdown, so the Markdown inside it follows this convention like every other Markdown in the repository. An untagged fence does not: `implement`'s `reviewed_sha=` receipt block and the reviewer contract's `[SEVERITY] <file>:<line>` format are formats where a line break is meaningful, and unwrapping either would destroy one. `scripts/check-markdown-fences.py` enforces exactly that split.

Stating the carve-out by delimiter instead is what #64 cost: the skills that generate this repository's own documents went on emitting the wrapping the convention had just removed, and the next reader, applying the rule correctly, would have put it back.

## The leakage guard's patterns

**`scripts/check-leakage.sh` holds no private word. It reads its list from a file outside the repository,** because every word written in this repository is published, the guard's own source included, so a list kept in the script publishes what it exists to protect (#357). The file is the one `GATE_SDD_LEAKAGE_PATTERNS` names, and otherwise `${XDG_CONFIG_HOME:-$HOME/.config}/gate-sdd/leakage-patterns`.

It holds one extended regular expression per line, each under one of three section headers. Blank lines and lines that start with `#` are dropped, so an expression that begins with `#` is written `[#]…`. A line that ends in a space or a tab is refused, an expression and a section header alike: the blank would be part of the expression, and a header that ends in one is not read as a header.

- **`[fail]`** — a match fails the guard.
- **`[fail ignore-case]`** — a match in any letter case fails the guard.
- **`[warn ignore-case]`** — a match in any letter case prints a warning and does not change the exit status. It is for a word that can also be a generic example, and each warning is yours to confirm as one.

```
# The shape of the file. Every word in it is made up.

[fail]
/home/your-login/
Codename-Example

[fail ignore-case]
example-client-name

[warn ignore-case]
example-internal-tool
```

Each expression is tried against every line of every tracked file and of every untracked file git does not ignore, and against each of their paths. A fourth tier, the public one, is in the script because it names nothing: it is the id shapes of the private cross-reference scheme, and it fails as `[fail]` does on every run. The report gives a tier, a file and its line numbers, or a matching path's position in the listing. It withholds the text that matched and the expression, because CI's log is public: open the location to see what matched.

**A run without a usable list fails.** A file that is absent or cannot be read, that holds no fail pattern, that holds a pattern before its first section header, that holds a line ending in a space or a tab, or that holds an expression `grep -E` cannot compile exits 1 with the fault and the path it looked in. So does a run that could not write a pattern into its temporary directory. A list that is missing must not read as a pass.

**Without private context, write a file with one expression of your own.** You cannot know the maintainer's words, and nothing in the environment lets the guard pass without a list: any session could set it, and a missing list would then read as a pass. `[fail]` with one expression under it is a whole file. Make the expression something of yours that should not be published — your home directory's path is one, which pasted command output carries into a file. Do not copy the example above: this page is scanned too, and each of its expressions matches its own line here.

**A pull request from a fork runs the public tier alone, which is not a pass for private context.** GitHub gives a fork's run no repository secret, so for one CI runs `./scripts/check-leakage.sh --public-only`. That reads no pattern file and prints `check-leakage: PRIVATE PATTERNS NOT RUN (--public-only): not a pass for private context` before it scans, so a green check there clears the public tier and nothing else: in CI the private patterns first run over such a change on the push to `main` that merges it. Every other run — a push to `main`, a pull request from a branch of this repository — is given the whole file as the repository secret `LEAKAGE_PATTERNS`, and fails when that secret is unset, empty or does not decode. Only CI's step passes the flag: on the `- Validators:` line or in a hook it would be the setting the paragraph above refuses.

**The secret is the file base64-encoded on one line.** A one-line secret is masked whole in the step's echoed `env:` block, and CI's step decodes it into a temporary file that it removes when it ends. A maintainer sets it with two commands, after every edit to the file:

```bash
encoded=$(base64 < "${XDG_CONFIG_HOME:-$HOME/.config}/gate-sdd/leakage-patterns" | tr -d '\n')
printf '%s' "$encoded" | gh secret set LEAKAGE_PATTERNS
```

The first encodes the file and joins the lines GNU `base64` wraps its output into. The second gives the value to `gh` on standard input, so it is in no command's arguments. A secret that holds the file as it is written, or its encoding on more than one line, fails the step.

## What the leakage guard scans, and when

**The working tree is one of five things the guard scans.** A commit message, a file one commit adds and the next removes, and a branch or tag name are all published without ever being in the tree at the tip, so the same script, with the same list and the same report, also runs from three git hooks and from CI (#360).

| When | What is scanned | How |
| :-- | :-- | :-- |
| Turn end, and by hand | every file of the working tree, and each path | `./scripts/check-leakage.sh` |
| `git commit` | the message | the `commit-msg` hook, `--text` |
| `git commit` | each staged path and its staged content | the `pre-commit` hook, `--staged` |
| `git push` | the names being published, and the name an annotated tag carries; the message of every annotated tag pushed, and a blob a tag points at; every commit the destination does not hold: its message, the paths it adds and the lines it adds | the `pre-push` hook, `--refs`, `--text` and `--commits` |
| CI | the working tree; a pull request's commits, branch name, title and body; the commits of a push to `main` | the `Leakage guard` step |

**Install the hooks once in each clone:**

```bash
sh scripts/install-git-hooks.sh
```

It writes a shim under each hook's name into the clone's common hooks directory, which every worktree shares, and a snapshot of the guard and the hook scripts beside them. A worktree runs the hook scripts of its own branch, and the snapshot when its branch has none. Run it again after `scripts/git-hooks/shim.sh` changes. It refuses to replace a hook it did not write, so move your own hook away first, and it refuses while `core.hooksPath` is set, because git would then run none of them.

**The working-tree scan fails until they are installed.** A hook that is absent says nothing, so `./scripts/check-leakage.sh` checks that every hook script under `scripts/git-hooks/` has its shim in place, and exits 1 with the command above when one is missing, cannot run, was edited or is older than this checkout's. CI has no clone to commit from and passes `--no-hook-check`. Only CI's step passes it: on the `- Validators:` line or in a hook it would hide the absence it exists to report.

**The push asks the destination what it holds.** The `pre-push` hook runs `git ls-remote` on the URL git is pushing to and scans every commit that is not reachable from what comes back. It does not trust the remote-tracking refs, which are what this clone remembers: after the destination's history is rewritten they still list the old commits, and a branch built on those would put them back. A push from such a branch is refused whole; rebuild the branch on the new history first.

**What the hooks do not see, and what does.**

- `git commit --no-verify`, `git push --no-verify`, `git -c core.hooksPath=…` and a clone without the hooks skip them in silence. CI scans the commits and the pull request's text, after they are public. Nothing catches a branch or tag name pushed that way.
- `cherry-pick`, `revert`, `rebase` and `commit-tree` run no commit hook, and a merge runs none over its content. The `pre-push` hook scans those commits.
- Author, committer and tagger names and addresses are not scanned.
- An issue's or a pull request's text written with `gh` passes no git hook. The gh guard below scans it, in a Claude Code session.

## The gh guard

**What `gh` writes is scanned before the command runs, in every project's Claude Code session** (#361, ADR-13). A `PreToolUse` hook reads each Bash command as zsh would run it, finds every `gh` write in it, and gives the guard everything the write would send: every flag value and argument, the content of each file a flag names and of each file it publishes, its standard input, and the names and labels of published files. A hit blocks the command and names where the text came from and the line; the text itself is never printed. A write whose text the hook cannot recover (`--fill`, `--editor`, `--web`, a value from a substitution it cannot read, a pipe into `gh`, a file the command rewrites first) blocks too, and so does a `gh` word it cannot account for. A command without one passes in about 40 ms.

**Install it, then register it in your user settings:**

```bash
sh scripts/install-gh-hook.sh
```

It installs a snapshot of the hook under `${XDG_DATA_HOME:-$HOME/.local/share}/gate-sdd/gh-hook/`, compiled and probed, and prints the `PreToolUse` entry to add to `~/.claude/settings.json`. It never writes that file. Run it again after `scripts/claude-hooks/` or `scripts/check-leakage.sh` changes on `main`, since the snapshot holds both. **The working-tree scan fails on a machine with Claude Code until the entry is registered as printed**, when the installed copy is older than `main`'s, when hooks are switched off or locked by any managed source, when the entry runs in the background, or when Claude Code's shell snapshot defines an alias or a function that runs `gh`; it runs the registered command on a probe to make sure. `--no-hook-check` exempts the run, as it does for the git hooks. A machine with no Claude Code configuration skips the check and says so on the clean line.

**Exempt the repositories that may hold the private words**, in `${XDG_CONFIG_HOME:-$HOME/.config}/gate-sdd/leakage-exempt-repositories`, beside the pattern file: one `<owner>/<repo>` or `<owner>/*` per line, then a reason. A line without a reason is a fault, and a fault blocks every `gh` write. A write is exempt only when every repository it could reach is: the one `-R`, `GH_REPO`, an issue URL or an `api` endpoint names, or else every remote of the directory it runs in. Anything the hook cannot resolve is scanned. Write the list before you register the hook, or every write in a private project is scanned against the private patterns.

**What passes it:** a project's `disableAllHooks`, `--bare`, `--safe-mode`, a session that reads no user settings, a mod's approval, another hook that rewrites the command, a shell alias or function from your startup files, a script file run by name, an HTTP client other than `gh`, the GitHub web UI, and a command spelt to hide `gh` from a reader. Only managed settings could close the first four.

## Before you open a PR

```bash
./scripts/check-leakage.sh          # no private context; it fails until this machine has a
                                    # pattern file, this clone has the hooks and, with Claude
                                    # Code, the gh guard is registered, as the sections above say
./scripts/check-manifests.py        # both manifests agree; hook shapes correct; each gate's
                                    # Stop timeout is its ceiling in hooks/gate-lib.sh
./scripts/check-markdown-fences.py  # no ```markdown fence hand-wraps the Markdown it quotes
./scripts/check-receipt-schema.py   # the receipt schema agrees across its copies
./scripts/check-skill-contracts.py  # skills still carry their load-bearing instructions
./scripts/check-templates.py        # no spec template splits a red step from its green step,
                                    # and no live spec sequences a task after the review
sh hooks/harness-checks.sh          # the four harness checks, from source, as the quality gate
                                    # runs them before the Validators line (#340)
./assets/check-steering-anchors.sh  # steering's machine-read lines still parse, and the
                                    # project's hook files can honour the validator budget
./assets/check-locks.py             # rulebooks match their locks and define the contract's
                                    # Judgment ids (--update to re-pin)
./scripts/test-gates.sh             # the gates still behave
./scripts/check-version-bump.py     # shipped changes carry a version bump (PR-only in CI)
claude plugin validate . --strict
```

If you edited a rulebook on purpose, re-pin it: `./assets/check-locks.py --update`.

It sits in `assets/` rather than `scripts/` because projects run it too: the quality gate runs it from the plugin through `hooks/harness-checks.sh`, an Antigravity project runs the copy `init` puts in `.agents/hooks/`, and a project re-pins its own rulebook with it (#340). That also puts it on a shipped path, so a fix to it is covered by the version guard.

## What this repo is not

It is not a general agent-configuration framework. If a change adds configuration describing how to describe a language, it is going the wrong way — three concrete reviewers people copy beat one abstraction people configure. That boundary is deliberate and worth defending in review.
