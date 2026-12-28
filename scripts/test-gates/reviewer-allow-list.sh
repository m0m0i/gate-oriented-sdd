# --- reviewer allow-list: scripts/check-reviewer-allow-list.py -----------------
#
# #131. check-reviewer-allow-list.py guards against silent drift between
# .steering/tech.md's - Validators: line and the dogfood reviewer's allow-list,
# and verifies that all sanctioned categories from reviewer-contract.md are present.

allowlist_repo() {
  r="$TMP/$1"
  mkdir -p "$r/scripts" "$r/.steering" "$r/.claude/agents" "$r/reviewers"
  cp "$ROOT/scripts/check-reviewer-allow-list.py" "$r/scripts/" 2>/dev/null || true
  [ -f "$r/scripts/check-reviewer-allow-list.py" ] && chmod +x "$r/scripts/check-reviewer-allow-list.py"
  printf -- '- Validators: ./scripts/check-leakage.sh, ./scripts/check-manifests.py, ./scripts/test-gates.sh\n' > "$r/.steering/tech.md"
  cat > "$r/.claude/agents/gate-sdd-reviewer.md" << 'EOF'
## Bash policy

Evidence gathering only:

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- checking an installed version: N/A (this project has no package manager, no build, and no dependency file)
- these validators, and no others:
  - `./scripts/check-leakage.sh`
  - `./scripts/check-manifests.py`
  - `./scripts/test-gates.sh`
  - `sh hooks/harness-checks.sh` — the harness checks
  - `./scripts/check-version-bump.py <base-sha>` — read-only, safe to run for evidence

Nothing else. You do not edit, commit, or push.
EOF
  cat > "$r/reviewers/ts-reviewer.md" << 'EOF'
## Bash policy

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- the validators named in `.steering/tech.md` — typically a type check, a lint, and a test run
- the harness checks, by the command the session's digest names
- the package manager's list command, to check an installed version before claiming an API is wrong
EOF
  cat > "$r/reviewers/python-reviewer.md" << 'EOF'
## Bash policy

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- the validators named in `.steering/tech.md` — typically a formatter check, a linter, a type checker, a security scanner, and the test suite
- the harness checks, by the command the session's digest names
- the environment's package listing, to check an installed version before claiming an API is wrong
EOF
  cat > "$r/reviewers/dart-flutter-reviewer.md" << 'EOF'
## Bash policy

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- the validators named in `.steering/tech.md` — typically a format check, the analyzer, and the test suite
- the harness checks, by the command the session's digest names
- the SDK version command, to check an API against the pinned SDK before claiming it is wrong
EOF
  cat > "$r/reviewers/_template_reviewer.md" << 'EOF'
## Bash policy

Evidence gathering only:

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- these validators, and no others:
- the harness checks, by the command the session's digest names
- the package manager's list command, to check an installed version before claiming an API is wrong
EOF
  mkdir -p "$r/reviewers/_template"
  mv "$r/reviewers/_template_reviewer.md" "$r/reviewers/_template/reviewer.md"
  echo "$r"
}

run_allowlist() { ( cd "$1" && python3 -O scripts/check-reviewer-allow-list.py >"$TMP/alout" 2>"$TMP/alerr"; printf '%s' "$?" ) }

# Coverage rule: control (containment: check-version-bump is extra on allow-list, passes)
fixture r allowlist_repo al-control
out=$(run_allowlist "$r")
[ "$out" = "0" ] && c_al0=ok || c_al0=no

# Missing validator: absent from allow-list fails closed and names validator and file
fixture r allowlist_repo al-missing
printf -- '- Validators: ./scripts/check-leakage.sh, ./scripts/check-manifests.py, ./scripts/check-contract-path.py\n' > "$r/.steering/tech.md"
out=$(run_allowlist "$r"); err=$(cat "$TMP/alerr")
[ "$out" = "1" ] && c_al1=ok || c_al1=no
case "$err" in *"check-contract-path.py"*) c_al2=ok ;; *) c_al2=no ;; esac
case "$err" in *"gate-sdd-reviewer.md"*) c_al3=ok ;; *) c_al3=no ;; esac

[ "$c_al0$c_al1$c_al2$c_al3" = "okokokok" ] && report "check-reviewer-allow-list coverage rule enforces containment and names absent validators" ok \
  || report "check-reviewer-allow-list coverage rule enforces containment and names absent validators" no \
     "control=$c_al0 missing-code=$c_al1 missing-err=$c_al2 file-named=$c_al3"

# Category rule: dropped category fails and names category and file
fixture r allowlist_repo al-drop-cat
cat > "$r/reviewers/ts-reviewer.md" << 'EOF'
## Bash policy

- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- the validators named in `.steering/tech.md` — typically a type check, a lint, and a test run
- the package manager's list command, to check an installed version before claiming an API is wrong
EOF
out=$(run_allowlist "$r"); err=$(cat "$TMP/alerr")
[ "$out" = "1" ] && c_cat0=ok || c_cat0=no
case "$err" in *"diff/log/commit"*) c_cat1=ok ;; *) c_cat1=no ;; esac
case "$err" in *"ts-reviewer.md"*) c_cat2=ok ;; *) c_cat2=no ;; esac

# Category rule: stack-specific category 3 spellings pass in control repo
# al-control already exercises all three spellings (package manager's list command, environment's package listing, SDK version command)
fixture r_ctrl allowlist_repo al-cat-spellings
out=$(run_allowlist "$r_ctrl")
[ "$out" = "0" ] && c_cat3=ok || c_cat3=no

# Category rule: bare N/A fails, reasoned N/A passes
fixture r_bare allowlist_repo al-cat-bare
cat > "$r_bare/.claude/agents/gate-sdd-reviewer.md" << 'EOF'
## Bash policy

Evidence gathering only:

- `git diff --stat <base>...HEAD`, `git diff <base>...HEAD`, `git log --oneline <base>...HEAD`, `git rev-parse HEAD`
- `date -u +%Y-%m-%dT%H:%M:%SZ`, for the receipt's `reviewed_at` and nothing else
- checking an installed version: N/A
- these validators, and no others:
  - `./scripts/check-leakage.sh`
  - `./scripts/check-manifests.py`
  - `./scripts/test-gates.sh`
  - `sh hooks/harness-checks.sh` — the harness checks

Nothing else. You do not edit, commit, or push.
EOF
out=$(run_allowlist "$r_bare"); err=$(cat "$TMP/alerr")
[ "$out" = "1" ] && c_cat4=ok || c_cat4=no
case "$err" in *"installed version"*) c_cat5=ok ;; *) c_cat5=no ;; esac
case "$err" in *"gate-sdd-reviewer.md"*) c_cat6=ok ;; *) c_cat6=no ;; esac

# Category rule: reasoned N/A passes
fixture r_reasoned allowlist_repo al-cat-reasoned
out=$(run_allowlist "$r_reasoned")
[ "$out" = "0" ] && c_cat7=ok || c_cat7=no

[ "$c_cat0$c_cat1$c_cat2$c_cat3$c_cat4$c_cat5$c_cat6$c_cat7" = "okokokokokokokok" ] && report "check-reviewer-allow-list category rule enforces all 4 categories, spellings, and reasoned N/A" ok \
  || report "check-reviewer-allow-list category rule enforces all 4 categories, spellings, and reasoned N/A" no \
     "drop-code=$c_cat0 drop-cat=$c_cat1 drop-file=$c_cat2 spellings=$c_cat3 bare-code=$c_cat4 bare-cat=$c_cat5 bare-file=$c_cat6 reasoned=$c_cat7"



# 128. #79 — the ordered list against the tracker, in both directions.
#
# The two directions deliberately read DIFFERENT regions, and that asymmetry is the design
# rather than an implementation detail. It was chosen against the real document rather than
# assumed: Item cells cited zero closed issues, while whole rows cited eleven — every one of
# them correct history in a `Why here` cell ("#146 left this row by shipping"). So the absence
# direction is generous, counting a citation anywhere in the table or Unshaped, and the
# finished-work direction reads Item cells only. A checker reading whole rows for both would
# have reported all eleven on its first run and been switched off the same day.
#
# Every half asserts the MESSAGE as well as the exit code. A checker that does not exist also
# exits non-zero, so exit alone would report a pass against a missing file — the contract
# case 85 states for the same reason.
bt_repo() { # bt_repo <name> [docs-value]
  r="$TMP/$1"; mkdir -p "$r/.steering" "$r/scripts"
  cp "$ROOT/scripts/check-backlog-tracker.py" "$r/scripts/"
  d=${2:-docs/}
  # A URL is not a path, so it is not seeded — same reason as docset_repo above: building a
  # real tree under `https:/` would let the remote case go green for the wrong reason.
  case "$d" in
    *://*) : ;;
    *) mkdir -p "$r/$d" 2>/dev/null || true
       {
         printf '# Product backlog\n\n'
         printf -- '- Last refined: 2026-09-20\n\n'
         printf '| # | Item | Blocks | Rough size | Why here |\n'
         printf '| :-- | :-- | :-- | :-- | :-- |\n'
         printf '| 1 | A live item - **#10** | - | ~1 issue | Above row 2 because #11 left this row by shipping. |\n'
         printf '| 2 | Another live item - **#12** | - | ~1 issue | Why it sits below row 1. |\n\n'
         printf '## Unshaped\n\n'
         printf -- '- An undecided thing - **#13**\n'
       } > "$r/$d/BACKLOG.md" ;;
  esac
  {
    printf '# Tech\n\n'
    printf -- '- Validators: true\n'
    printf -- '- Reviewer: some-reviewer\n'
    printf -- '- Docs: %s\n' "$d"
  } > "$r/.steering/tech.md"
  echo "$r"
}
# `<number> <state>` per line — the injected tracker. A fixture carries OPEN and CLOSED
# issues both, or one of the two directions is untested while the case still reports a pass.
bt_issues() { # bt_issues <repo> <"n STATE">...
  _r=$1; shift
  : > "$_r/issues.txt"
  for _spec in "$@"; do printf '%s\n' "$_spec" >> "$_r/issues.txt"; done
}
run_bt() { ( cd "$1" && BACKLOG_TRACKER_ISSUES=issues.txt python3 -O scripts/check-backlog-tracker.py >"$TMP/btout" 2>"$TMP/bterr"; printf '%s' "$?" ) }

# Control: the list agrees with the tracker. #11 is closed and cited in a `Why here` cell,
# which is correct and must stay silent.
fixture r bt_repo bt-ok; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN"
out=$(run_bt "$r"); btout=$(cat "$TMP/btout")
[ "$out" = "0" ] && c0=ok || c0=no
# AC6: the success line says what it examined. "Nothing to check" and "checked, clean" sharing
# one sentence is #16's shape and what #39 is open about.
case "$btout" in *"3 open issue"*) c1=ok ;; *) c1=no ;; esac
case "$btout" in *"2 row"*) c2=ok ;; *) c2=no ;; esac

# AC1: an open issue nobody put in the list.
fixture r bt_repo bt-absent; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "14 OPEN"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *"#14"*) c4=ok ;; *) c4=no ;; esac
# AC3, the half easiest to lose: the SAME failing run must not also report #11. A checker that
# fails for the right issue while quietly reporting history is the eleven-false-positive case
# in miniature, and a case asserting only the exit code would pass against it.
case "$err" in *"#11"*) c5=no ;; *) c5=ok ;; esac

# AC2: an Item cell citing work that has finished.
fixture r bt_repo bt-closed; bt_issues "$r" "10 CLOSED" "11 CLOSED" "12 OPEN" "13 OPEN"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c6=ok || c6=no
case "$err" in *"#10"*) c7=ok ;; *) c7=no ;; esac
case "$err" in *"row 1"*) c8=ok ;; *) c8=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8" = "okokokokokokokokok" ] && report "check-backlog-tracker reports both directions and spares history" ok \
  || report "check-backlog-tracker reports both directions and spares history" no \
     "ok-exit=$c0 counts-issues=$c1 counts-rows=$c2 absent-exit=$c3 names-14=$c4 spares-11=$c5 closed-exit=$c6 names-10=$c7 names-row=$c8"


# 129. #79's anchor half: every way this checker can fail to do its job, and not one of them
# reporting agreement. `- Owns: gates never fail open` is the line every severity here is
# judged against, and an empty issue list is the input that would satisfy BOTH directions with
# nothing to compare — nothing to find absent, nothing to find finished — so it is the one that
# would print a clean success while checking nothing.
#
# Each half asserts the exit code, a diagnostic naming WHICH failure it was, and the absence of
# the success line. The third assertion is the one that matters: exit codes and messages can
# both be right while a later edit adds a success print above the failure branch.
PY3=$(command -v python3)
# python3 by absolute path so PATH can be emptied to take `gh` away without taking the
# interpreter with it. This is the only way to reach the unreachable-tracker branch offline.
run_bt_nogh() { ( cd "$1" && PATH=/nonexistent "$PY3" -O scripts/check-backlog-tracker.py >"$TMP/btout" 2>"$TMP/bterr"; printf '%s' "$?" ) }

bt_all=""
bt_check() { # bt_check <label> <exit> <needle>
  _e=$2; _n=$3
  _err=$(cat "$TMP/bterr"); _out=$(cat "$TMP/btout")
  [ "$_e" = "1" ] && _a=ok || _a=no
  case "$_err" in *"$_n"*) _b=ok ;; *) _b=no ;; esac
  # The fail-open assertion. "Could not check" and "checked, clean" must never share output.
  case "$_out" in *"no drift"*) _c=no ;; *) _c=ok ;; esac
  bt_all="$bt_all $1=$_a$_b$_c"
  [ "$_a$_b$_c" = "okokok" ] || bt_bad=1
}
bt_bad=

# The tracker cannot be reached at all.
fixture r bt_repo bt-nogh; out=$(run_bt_nogh "$r"); bt_check nogh "$out" "tracker cannot be reached"

# `- Docs:` names another repository, so the document is not local. Reading its absence as
# "no rows to check" would be the false GREEN in the direction this guard exists to close.
fixture r bt_repo bt-remote "https://example.invalid/docs"; bt_issues "$r" "10 OPEN"
out=$(run_bt "$r"); bt_check remote "$out" "names another repository"

# The document is simply not there.
fixture r bt_repo bt-nofile; bt_issues "$r" "10 OPEN"; rm "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); bt_check nofile "$out" "BACKLOG.md does not exist"

# An empty issue list. Both directions would pass with nothing to compare.
fixture r bt_repo bt-noissues; : > "$r/issues.txt"
out=$(run_bt "$r"); bt_check empty "$out" "not agreement"

# An issue list that cannot be parsed is not an empty issue list, and must not be read as one.
fixture r bt_repo bt-garbage; printf 'not-an-issue\n' > "$r/issues.txt"
out=$(run_bt "$r"); bt_check garbage "$out" "OPEN|CLOSED"

# A document with no table at all: the header carrying the `Item` column is what the
# finished-work direction binds to, so its absence is the precise diagnosis.
fixture r bt_repo bt-nohdr2; bt_issues "$r" "10 OPEN"
printf '# Product backlog\n\nNo table here yet.\n' > "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); bt_check noheader "$out" "no table header"

# A header WITH an Item column but no rows under it. Both loops run zero times and the success
# line would read `0 row(s), no drift` — a guard certifying a comparison it never made.
fixture r bt_repo bt-norows; bt_issues "$r" "10 OPEN"
{ printf '# Product backlog\n\n'
  printf '| # | Item | Blocks | Rough size | Why here |\n'
  printf '| :-- | :-- | :-- | :-- | :-- |\n'; } > "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); bt_check norows "$out" "no ordered rows"

# No steering file, so the document directory cannot be resolved.
fixture r bt_repo bt-nosteer; bt_issues "$r" "10 OPEN"; rm "$r/.steering/tech.md"
out=$(run_bt "$r"); bt_check nosteer "$out" ".steering/tech.md does not exist"

[ -z "$bt_bad" ] && report "check-backlog-tracker refuses every input it cannot check" ok \
  || report "check-backlog-tracker refuses every input it cannot check" no "exit/names/no-success:$bt_all"


# 130. #79 AC4 — an exclusion is the entry's subject, not anything its reason mentions.
#
# Found by running the checker against this repository's own document: the `## Open, not
# planned` entry for #36 explains itself by citing #26, and the guard counted BOTH as excluded.
# Harmless there only because #26 is closed and the absent direction reads open issues. Written
# as "blocked on #<open issue>" it is a silent exemption granted by a sentence of prose — the
# guard's own fail-open, and the same lesson as Item versus `Why here` one section over.
#
# So only the FIRST citation on a `- ` entry line exempts anything.
fixture r bt_repo bt-exempt; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "20 OPEN" "21 OPEN"
{
  printf '\n## Open, not planned\n\n'
  printf -- '- **#20** - held against a falsifier rather than planned. Rejected while specing #21.\n'
} >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr"); btout=$(cat "$TMP/btout")
# #21 is named only in #20's reason, so it is still work the list does not know about.
[ "$out" = "1" ] && c0=ok || c0=no
case "$err" in *"#21"*) c1=ok ;; *) c1=no ;; esac
# ...while #20 itself is genuinely excluded and must not be reported.
case "$err" in *"#20"*) c2=no ;; *) c2=ok ;; esac

# And the success line NAMES what it excluded, so a section that silently swallows more than it
# lists is visible rather than inferred: #11 is cited in #20's reason and must not appear.
fixture r bt_repo bt-exempt-count; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "20 OPEN"
{
  printf '\n## Open, not planned\n\n'
  printf -- '- **#20** - held against a falsifier. Rejected while specing #11, which shipped.\n'
} >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); btout=$(cat "$TMP/btout")
[ "$out" = "0" ] && c3=ok || c3=no
case "$btout" in *"#20"*) c4=ok ;; *) c4=no ;; esac
case "$btout" in *"#11"*) c4=no ;; *) : ;; esac

[ "$c0$c1$c2$c3$c4" = "okokokokok" ] && report "check-backlog-tracker excludes the entry, not what its reason cites" ok \
  || report "check-backlog-tracker excludes the entry, not what its reason cites" no \
     "exit=$c0 names-21=$c1 spares-20=$c2 clean-exit=$c3 counts-1=$c4"


# 131. #79 review round 1 — the guard binds to the table by NAME, not by position, and says
# which issues it waved through.
#
# The HIGH: the Item cell was "the second column", with nothing reading the header. The `Epic`
# column was deleted from this repository's own table this month and row 10 (#164) is scheduled
# to replace it with version lines, so a column arriving before `Item` is scheduled work rather
# than a hypothetical — and it would have made direction B read a cell that never carries `#n`,
# find nothing, and print `no drift`. A row indented by one space (legal Markdown, renders
# identically) vanished from BOTH directions just as quietly.
bt_table() { # bt_table <repo> <header-line> <row-lines...>
  _r=$1; shift; _h=$1; shift
  { printf '# Product backlog\n\n'; printf '%s\n' "$_h"
    printf '| :-- | :-- | :-- | :-- | :-- |\n'
    for _l in "$@"; do printf '%s\n' "$_l"; done
  } > "$_r/docs/BACKLOG.md"
}

# A column before Item. Direction B must still find the closed issue in the Item cell.
fixture r bt_repo bt-col; bt_issues "$r" "10 CLOSED" "12 OPEN"
bt_table "$r" '| # | Epic | Item | Rough size | Why here |' \
  '| 1 | EPIC-1 | A live item - **#10** | ~1 issue | #12 is cited here so it is known. |'
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c0=ok || c0=no
case "$err" in *"#10"*) c1=ok ;; *) c1=no ;; esac

# A header with no Item column at all: fail closed rather than guess an index.
fixture r bt_repo bt-nohdr; bt_issues "$r" "10 OPEN"
bt_table "$r" '| # | Thing | Blocks | Rough size | Why here |' \
  '| 1 | A live item - **#10** | - | ~1 issue | Why. |'
out=$(run_bt "$r"); err=$(cat "$TMP/bterr"); btout=$(cat "$TMP/btout")
[ "$out" = "1" ] && c2=ok || c2=no
case "$err" in *"Item"*) c3=ok ;; *) c3=no ;; esac
case "$btout" in *"no drift"*) c4=no ;; *) c4=ok ;; esac

# A row indented by one space renders identically and must not disappear.
fixture r bt_repo bt-indent; bt_issues "$r" "10 CLOSED" "12 OPEN"
bt_table "$r" '| # | Item | Blocks | Rough size | Why here |' \
  ' | 1 | A live item - **#10** | - | ~1 issue | #12 is cited here. |'
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *"#10"*) c6=ok ;; *) c6=no ;; esac

# An exclusion whose issue has since closed is a hand-written claim nothing compares —
# #14's and #23's class reappearing inside the fix for it.
fixture r bt_repo bt-stale-exempt; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "20 CLOSED"
{ printf '\n## Open, not planned\n\n'; printf -- '- **#20** - held against a falsifier.\n'; } >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"#20"*) c8=ok ;; *) c8=no ;; esac

# An Item cell citing a number this tracker does not have — a typo, a pull request, another
# repository. `--state all` means absence is knowledge, not ignorance.
fixture r bt_repo bt-unknown; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN"
sed -i.bak 's/\*\*#12\*\*/**#1999** (formerly **#12**)/' "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"#1999"*) c10=ok ;; *) c10=no ;; esac

# The success line names what it excluded. A count alone leaves the CI log unable to say
# WHICH issues were waved through — G-8.
fixture r bt_repo bt-names; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "20 OPEN"
{ printf '\n## Open, not planned\n\n'; printf -- '- **#20** - held against a falsifier.\n'; } >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); btout=$(cat "$TMP/btout")
[ "$out" = "0" ] && c11=ok || c11=no
case "$btout" in *"#20"*) c12=ok ;; *) c12=no ;; esac

# A sub-bullet under an entry is continuation prose, not an entry of its own — the same shape
# case 130 closed one level up, at the reason rather than the indent.
fixture r bt_repo bt-subbullet; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "20 OPEN" "21 OPEN"
{ printf '\n## Open, not planned\n\n'
  printf -- '- **#20** - held against a falsifier rather than planned work.\n'
  printf -- '  - Blocked on #21, which nobody has placed.\n'; } >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c13=ok || c13=no
case "$err" in *"#21"*) c14=ok ;; *) c14=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14" = "okokokokokokokokokokokokokokok" ] \
  && report "check-backlog-tracker binds the Item column by name and names its exclusions" ok \
  || report "check-backlog-tracker binds the Item column by name and names its exclusions" no \
     "col=$c0/$c1 nohdr=$c2/$c3/$c4 indent=$c5/$c6 stale-exempt=$c7/$c8 unknown=$c9/$c10 names=$c11/$c12 subbullet=$c13/$c14"

# 145. #174 — the remedy for a discharged row names the section a discharge goes in, and that
# section buys nobody an exemption.
#
# The finished direction's message is the ONLY automated instruction anyone ever receives about
# a row that has left, and until #174 it said "move the citation into `Why here`" and nothing
# else. `Why here` belongs to a row that SURVIVED; a row that ships whole has no cell, and the
# trace then lands in one of five places or none. So the remedy names both outcomes, and the
# heading it names is a constant this file can assert on rather than prose nobody compares.
#
# The second half is the fail-open the first half opens the door to. `## Discharged since last
# refinement` is deliberately NOT a region either direction reads: a discharge names finished work,
# and counting it in the absent direction would hand every issue it mentions a silent exemption —
# `## Open, not planned` without the reason, the falsifier, or the staleness check case 131 added.
# It holds by construction today, which is exactly why it needs a case: nothing else would notice
# the day someone "fixes" the section by wiring it into `cited`.

# AC6: an Item cell citing a closed issue. The remedy names BOTH outcomes.
fixture r bt_repo bt-remedy; bt_issues "$r" "10 CLOSED" "11 CLOSED" "12 OPEN" "13 OPEN"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c0=ok || c0=no
case "$err" in *"Discharged since last refinement"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"Why here"*) c2=ok ;; *) c2=no ;; esac
# Naming one outcome twice is not naming two. The surviving-row half was the whole message
# before #174, so a change that only appended the new heading would pass c1 and c2 while
# leaving the reader no way to tell which case they are in.
case "$err" in *"row survives"*) c3=ok ;; *) c3=no ;; esac

# AC7: an OPEN issue named in a discharge line — a row folded into another, whose issue is
# still live. The absent direction must still report it.
#
# RED-CAPABILITY: this half passes on first run, so it was established by MUTATION rather than
# by sequence. Named mutation: add
#     cited.update(int(n) for n in ISSUE.findall(section(text, DISCHARGED_HEADING)))
# beside the `## Unshaped` line in the absent direction. What flipped: c5 ok -> no and c4
# ok -> no — #22 stops being reported and the run reports `no drift`, i.e. the exemption is
# granted and the guard says the list agrees with the tracker. Reverted.
fixture r bt_repo bt-discharge; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "22 OPEN"
{ printf '\n## Discharged since last refinement\n\n'
  printf -- '- **#22** - row 4, 2026-09-21 - folded into row 1.\n'; } >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *"#22"*) c5=ok ;; *) c5=no ;; esac

# The same document with #22 CLOSED is the ordinary case — a discharge line citing finished
# work — and it must be silent. A guard that reports every discharge it can see is a guard
# switched off on the first refinement after it ships.
fixture r bt_repo bt-discharge-ok; bt_issues "$r" "10 OPEN" "11 CLOSED" "12 OPEN" "13 OPEN" "22 CLOSED"
{ printf '\n## Discharged since last refinement\n\n'
  printf -- '- **#22** - row 4, 2026-09-21 - shipped as #99.\n'; } >> "$r/docs/BACKLOG.md"
out=$(run_bt "$r"); err=$(cat "$TMP/bterr")
[ "$out" = "0" ] && c6=ok || c6=no
case "$err" in *"#22"*) c7=no ;; *) c7=ok ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7" = "okokokokokokokok" ] \
  && report "check-backlog-tracker points a discharged row at its section, and exempts nothing" ok \
  || report "check-backlog-tracker points a discharged row at its section, and exempts nothing" no \
     "remedy=$c0/$c1/$c2/$c3 open-in-discharge=$c4/$c5 closed-in-discharge=$c6/$c7"


# 146. #209 — the heading the remedy names is the heading the template defines, and the one
# this repository's own document carries.
#
# `DISCHARGED_HEADING` is, by its own comment, named in the checker and read nowhere. The remedy
# is the only automated instruction anyone receives about a row that has left, and a heading
# that drifts from the template turns that instruction into a wrong address. Case 145 asserts the
# remedy against a literal and keeps doing so; nothing compared the constant with the template it
# quotes, or with the document the checker runs against in this repository's CI, and a rename of
# the word — #209 — is exactly when the three drift. `-x` is the point: a heading is a line, and
# a substring match would pass a heading that had grown a suffix.
#
# `c0` is the empty-work-set guard (#16), and a one-line guard. An empty `$h` would make
# `grep -Fx` match every blank line in both files and report the constant present; a two-line
# `$h` — a second, stale assignment left in the script — would give `grep -F` two patterns and
# pass on whichever one a file still carries.
#
# RED-CAPABILITY: passes on first run, so established by MUTATION rather than by sequence. Named
# mutation: the last word of the heading line in `skills/backlog/SKILL.md` alone, swapped for the
# word #209 retired (at T1), and after T3 the reverse swap. What flipped, both times: c1 ok -> no;
# c0 and c2 unchanged. Reverted. The constant alone flipped c1 and c2 both, and case 145's c1
# with them, which is the wrong-address failure in one line. Written without the retired word
# on purpose: AC4 holds the live tree to zero uses, and a mutation record is not an exception.
h=$(sed -n 's/^DISCHARGED_HEADING = "\(.*\)"$/\1/p' "$ROOT/scripts/check-backlog-tracker.py")
[ -n "$h" ] && [ "$(printf '%s\n' "$h" | wc -l)" -eq 1 ] && c0=ok || c0=no
grep -Fxq -- "$h" "$ROOT/skills/backlog/SKILL.md" && c1=ok || c1=no
grep -Fxq -- "$h" "$ROOT/docs/BACKLOG.md" && c2=ok || c2=no
[ "$c0$c1$c2" = "okokok" ] \
  && report "check-backlog-tracker names the heading the template and this repository's document carry" ok \
  || report "check-backlog-tracker names the heading the template and this repository's document carry" no \
     "constant=$c0 template=$c1 document=$c2"

# 223. #164 — backlog derives version membership from lines instead of an Epic column.
#
# The Epic column in BACKLOG.md suffered from three structural defects: more than half the rows
# left it blank because non-epic work (spikes, refactors, migrations, harness chores) had no epic
# to cite; writing an epic on a row made version membership look like an intrinsic property of the
# item rather than a consequence of the total order; and a row could easily cite an epic that
# contradicted its position relative to other rows.
#
# The fix derives version membership from boundary lines in a dedicated `## Lines` section
# immediately preceding the table, drops the Epic column in favor of a 5-column table, specifies
# row N format for Blocks to prevent confusion with issue numbers, defines the sizing gradient
# across the ready line, and provides guidance for brownfield/no-skeleton contexts and minimum mode.
b_skill="$ROOT/skills/backlog/SKILL.md"
s_skill="$ROOT/skills/sprint/SKILL.md"

grep -Fq '| # | Item | Blocks | Rough size | Why here |' "$b_skill" && c0=ok || c0=no
grep -Fq '| # | Item | Epic | Blocks | Rough size | Why here |' "$b_skill" && c1=stale || c1=ok
grep -Fq '## Lines' "$b_skill" && c2=ok || c2=no
grep -Eq -- '- \*\*Ready line:\*\* row' "$b_skill" && c3=ok || c3=no
grep -Fq 'Version and release membership are derived from position against the lines in ## Lines, never written on a row.' "$b_skill" && c4=ok || c4=no
grep -Fq 'row 3, row 7' "$b_skill" && c5=ok || c5=no
grep -Fq '#3, #7' "$b_skill" && c6=stale || c6=ok
grep -Fq 'closing the live falsifier' "$b_skill" && c7=ok || c7=no
grep -Fq 'minimum' "$b_skill" && grep -Fq 'read PRD capabilities directly and draw only the ready line' "$b_skill" && c8=ok || c8=no
grep -Fq 'above the ready line' "$s_skill" && c9=ok || c9=no

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9" = "okokokokokokokokokok" ] \
  && report "backlog derives version membership from lines, drops Epic column, and defines ready line" ok \
  || report "backlog derives version membership from lines, drops Epic column, and defines ready line" no \
     "hdr=$c0/$c1 lines=$c2/$c3 preamble=$c4 blocks=$c5/$c6 no-skel=$c7 min-mode=$c8 sprint=$c9"

# 224. #165 — roadmap defines major versions as content commitments with demos, not issue lists.
#
# Epics previously suffered from three structural defects: they were cut by outcome and listed
# individual issues, competing with the backlog for granularity and issue tracking; they carried
# a permanent `Walking skeleton: yes | no` field that became awkward boilerplate after 1.0; and
# they lacked a mechanical terminus.
#
# The fix renames the skill to `roadmap` and the document to `ROADMAP.md`, redefines an epic as a
# major version formatted as `## <major.minor>-<name>` representing a content commitment with a demo,
# introduces a `Completes:` line referencing PRD capabilities, removes the `Walking skeleton` field
# (1.0 is the skeleton by definition), derives version and issue membership in BACKLOG.md, and
# updates check-document-set.py to recognize ROADMAP.md owned by roadmap.
r_skill="$ROOT/skills/roadmap/SKILL.md"
e_skill="$ROOT/skills/epics/SKILL.md"
ds_script="$ROOT/assets/check-document-set.py"

[ -f "$r_skill" ] && [ ! -f "$e_skill" ] && c0=ok || c0=no
grep -Fq 'name: roadmap' "$r_skill" 2>/dev/null && c1=ok || c1=no
grep -Fq '<docs>/ROADMAP.md' "$r_skill" 2>/dev/null && c2=ok || c2=no
grep -Fq '## <major.minor>-<name>' "$r_skill" 2>/dev/null && c3=ok || c3=no
grep -Fq -- '- Completes:' "$r_skill" 2>/dev/null && c4=ok || c4=no
grep -Fq -- '- Demo:' "$r_skill" 2>/dev/null && c5=ok || c5=no
grep -Fq -- '- Walking skeleton:' "$r_skill" 2>/dev/null && c6=stale || c6=ok
grep -Fq -- '- Issues:' "$r_skill" 2>/dev/null && c7=stale || c7=ok
grep -Fq '"ROADMAP.md"' "$ds_script" && c8=ok || c8=no
grep -Fq '"ROADMAP.md": "roadmap"' "$ds_script" && c9=ok || c9=no
grep -Fq '"EPICS.md"' "$ds_script" && c10=stale || c10=ok

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10" = "okokokokokokokokokokok" ] \
  && report "roadmap defines major versions as content commitments with demos, not issue lists" ok \
  || report "roadmap defines major versions as content commitments with demos, not issue lists" no \
     "file=$c0 name=$c1 dest=$c2 hdr=$c3 completes=$c4 demo=$c5 skel=$c6 issues=$c7 ds-doc=$c8 ds-owner=$c9 ds-stale=$c10"

# 225. #166 — check-document-cascade enforces the document cascade against PRD commit SHA.
#
# Downstream inception documents (DESIGN.md, BACKLOG.md, and under full mode ROADMAP.md and
# CONTRACT.md) must declare `- Reconciled against PRD: <sha>` on one physical line matching the
# latest commit SHA modifying PRD.md. NORTH_STAR.md is upstream and exempt. Bootstrap mode
# defers checking. Uncommitted working tree changes to PRD.md fail closed.
cascade_repo() {
  m=${2-}
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/.steering" "$r/docs"
  if [ -f "$ROOT/assets/check-document-cascade.py" ]; then
    cp "$ROOT/assets/check-document-cascade.py" "$r/scripts/"; chmod +x "$r/scripts/check-document-cascade.py"
  fi
  d=${3:-docs/}
  mkdir -p "$r/$d"
  {
    printf '# Tech\n\n'
    printf -- '- Validators: ./scripts/check-document-cascade.py\n'
    printf -- '- Docs: %s\n' "$d"
    [ -n "$m" ] && printf -- '- Mode: %s\n' "$m"
  } > "$r/.steering/tech.md"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t )
  echo "$r"
}
run_cascade() { ( cd "$1" && python3 scripts/check-document-cascade.py >"$TMP/cout" 2>"$TMP/cerr"; printf '%s' "$?" ) }

# 1. bootstrap mode exits 0 without requiring documents
fixture r cascade_repo cas-boot bootstrap
out=$(run_cascade "$r"); [ "$out" = "0" ] && c0=ok || c0=no

# 2. minimum mode with matching SHA on DESIGN and BACKLOG exits 0
fixture r cascade_repo cas-min minimum
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/BACKLOG.md"
out=$(run_cascade "$r"); [ "$out" = "0" ] && c1=ok || c1=no

# 3. full mode with matching SHA on all four documents exits 0; NORTH_STAR carrying no line is accepted
fixture r cascade_repo cas-full full
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/BACKLOG.md"
printf '# Roadmap\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/ROADMAP.md"
printf '# Contract\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/CONTRACT.md"
printf '# North Star\n\nNo cascade line here\n' > "$r/docs/NORTH_STAR.md"
out=$(run_cascade "$r"); [ "$out" = "0" ] && c2=ok || c2=no

# 4. full mode missing CONTRACT.md fails and names it
rm "$r/docs/CONTRACT.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *CONTRACT.md*) c4=ok ;; *) c4=no ;; esac

# 5. minimum mode missing reconciliation line on DESIGN.md fails and names DESIGN.md
fixture r cascade_repo cas-min-noline minimum
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\nNo reconciliation line\n' > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/BACKLOG.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *DESIGN.md*) c6=ok ;; *) c6=no ;; esac

# 6. malformed reconciliation line fails
fixture r cascade_repo cas-min-badsha minimum
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\n- Reconciled against PRD: not-a-valid-sha\n' > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/BACKLOG.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *DESIGN.md*) c8a=ok ;; *) c8a=no ;; esac
case "$err" in *not-a-valid-sha*) c8b=ok ;; *) c8b=no ;; esac
[ "$c8a$c8b" = "okok" ] && c8=ok || c8=no

# 7. stale SHA fails, naming document, recorded sha, and current PRD sha
fixture r cascade_repo cas-min-stale minimum
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
old_sha=$( cd "$r" && git rev-parse HEAD )
echo "Updated PRD" >> "$r/docs/PRD.md"
( cd "$r" && git commit -qam "update PRD" )
new_sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\n- Reconciled against PRD: %s\n' "$old_sha" > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$new_sha" > "$r/docs/BACKLOG.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"$old_sha"*) c10a=ok ;; *) c10a=no ;; esac
case "$err" in *"$new_sha"*) c10b=ok ;; *) c10b=no ;; esac
case "$err" in *DESIGN.md*) c10c=ok ;; *) c10c=no ;; esac
[ "$c10a$c10b$c10c" = "okokok" ] && c10=ok || c10=no

# 8. uncommitted modifications to PRD.md fail closed
fixture r cascade_repo cas-min-dirty minimum
echo "Initial PRD" > "$r/docs/PRD.md"
( cd "$r" && git add docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
printf '# Design\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/DESIGN.md"
printf '# Backlog\n\n- Reconciled against PRD: %s\n' "$sha" > "$r/docs/BACKLOG.md"
echo "uncommitted change" >> "$r/docs/PRD.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c11=ok || c11=no
case "$err" in *uncommitted*) c12=ok ;; *) c12=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12" = "okokokokokokokokokokokokok" ] \
  && report "check-document-cascade enforces reconciliation against PRD commit SHA across modes" ok \
  || report "check-document-cascade enforces reconciliation against PRD commit SHA across modes" no \
     "boot=$c0 min=$c1 full=$c2 miss-doc=$c3/$c4 miss-line=$c5/$c6 bad-sha=$c7/$c8 stale=$c9/$c10 dirty=$c11/$c12"

# 460. #368 AC1–AC4 — check-document-cascade reads the PRD's commit from the repository that
#      holds `- Docs:`, so a sibling checkout verifies, and an in-repo subdirectory still does.
sib_docs_repo() { # sib_docs_repo <dir>: a documentation repository with a committed PRD.md
  mkdir -p "$1"
  ( cd "$1" && git init -q -b main && git config user.email t@t && git config user.name t \
    && echo "# PRD" > PRD.md && git add PRD.md && git commit -qm prd )
}
sib_reconcile() { # sib_reconcile <docs dir> <sha>
  printf '# D\n\n- Reconciled against PRD: %s\n' "$2" > "$1/DESIGN.md"
  printf '# B\n\n- Reconciled against PRD: %s\n' "$2" > "$1/BACKLOG.md"
}

# 1. #368's reproduction: `- Docs: ../docs` beside the project passes.
mkdir -p "$TMP/sib368"
fixture_at sib_docs_repo "$TMP/sib368/docs"
sha=$( cd "$TMP/sib368/docs" && git rev-parse HEAD )
sib_reconcile "$TMP/sib368/docs" "$sha"
( cd "$TMP/sib368/docs" && git add . && git commit -qm rest )
fixture r cascade_repo sib368/app minimum ../docs
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "0" ] && c1=ok || c1="no($err)"

# 2. A later PRD commit in the sibling makes the reconciliation stale, named with both SHAs.
echo "more" >> "$TMP/sib368/docs/PRD.md"
( cd "$TMP/sib368/docs" && git commit -qam "prd again" )
new_sha=$( cd "$TMP/sib368/docs" && git rev-parse HEAD )
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
case "$out:$err" in 1:*DESIGN.md*"$sha"*"$new_sha"*) c2=ok ;; *) c2="no($out $err)" ;; esac

# 3. Uncommitted changes to the sibling's PRD.md fail closed.
sib_reconcile "$TMP/sib368/docs" "$new_sha"
echo "dirty" >> "$TMP/sib368/docs/PRD.md"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
case "$out:$err" in 1:*uncommitted*) c3=ok ;; *) c3="no($out $err)" ;; esac

# 4. A docs directory in no repository fails, naming PRD.md and git's reason.
mkdir -p "$TMP/sib368-plain/docs"
printf '# PRD\n' > "$TMP/sib368-plain/docs/PRD.md"
sib_reconcile "$TMP/sib368-plain/docs" "$sha"
fixture r cascade_repo sib368-plain/app minimum ../docs
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
case "$out:$err" in 1:*PRD.md*"not a git repository"*) c4=ok ;; *) c4="no($out $err)" ;; esac

# 5. A docs subdirectory of the project's own repository resolves the project's commit.
fixture r cascade_repo cas-sub minimum product/docs
echo "Initial PRD" > "$r/product/docs/PRD.md"
( cd "$r" && git add product/docs/PRD.md && git commit -qm "add PRD" )
sha=$( cd "$r" && git rev-parse HEAD )
sib_reconcile "$r/product/docs" "$sha"
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "0" ] && c5=ok || c5="no($err)"

# 6. A `docs/` that is a git submodule of the project resolves the submodule's commit.
fixture_at sib_docs_repo "$TMP/sub368-src"
sha=$( cd "$TMP/sub368-src" && git rev-parse HEAD )
sib_reconcile "$TMP/sub368-src" "$sha"
( cd "$TMP/sub368-src" && git add . && git commit -qm rest )
fixture r cascade_repo sub368-app minimum docs/
rmdir "$r/docs"
( cd "$r" && git -c protocol.file.allow=always submodule add -q "$TMP/sub368-src" docs ) >/dev/null 2>&1
out=$(run_cascade "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "0" ] && c6=ok || c6="no($out $err)"

[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] \
  && report "check-document-cascade reads the PRD's commit from the repository holding - Docs:" ok \
  || report "check-document-cascade reads the PRD's commit from the repository holding - Docs:" no \
     "sibling=$c1 sibling-stale=$c2 sibling-dirty=$c3 no-repo=$c4 in-repo-subdir=$c5 submodule=$c6"

# 407. #309 AC1, AC2 — a project adopted before `- Mode:` declares a `bootstrap` that passes, and
#      its window ends at the first spec the adoption line does not name.
#
# A project installed before 0.6.0 has shipped specs and no inception documents, so case 69's
# expiry closed its window before it could open: no mode was true for it. `- Specs before
# bootstrap:` names the specs that predate the declaration, and only a spec it does not name
# ends the window. The line is the whole of the anchor, so every way it could name something
# other than what is on disk fails: a name with no directory of that exact name, a name in both
# `.specs/` and `_archive/` (one of them is new), and an entry that is not a name at all. No git
# is read, so a squash merge or a shallow clone cannot move the verdict.
adopt() { printf -- '- Specs before bootstrap: %s\n' "$2" >> "$1/.steering/tech.md"; }
adopted_tree() { # adopted_tree <name> — the issue's tree: three live specs, two archived, CONTRACT.md alone
  fixture r init_tree "$1" bootstrap
  for s in 3-login 7-export 12-search; do spec_in "$r/.specs/$s"; done
  for s in 15-audit 21-billing; do spec_in "$r/.specs/_archive/$s"; done
  mkdir -p "$r/docs"; printf 'x\n' > "$r/docs/CONTRACT.md"
  echo "$r"
}
ADOPTED='3-login, 7-export, 12-search, 15-audit, 21-billing'

# RED before the fix, for the reproduction's reason: the line is unread, and five specs exist.
fixture r adopted_tree ds-adopt-exact; adopt "$r" "$ADOPTED"
out=$(run_docset "$r"); [ "$out" = "0" ] && c1=ok || c1="no($(cat "$TMP/derr"))"
# The success line says the window is a mid-life one, so a log shows it is not a fresh install.
s=$(sout_docset "$r"); case "$s" in *"5 spec(s)"*"Specs before bootstrap"*) c2=ok ;; *) c2="no($s)" ;; esac
# The cascade check defers under any `bootstrap`, this one included.
cp "$ROOT/assets/check-document-cascade.py" "$r/scripts/"
( cd "$r" && python3 scripts/check-document-cascade.py >/dev/null 2>&1 ) && c3=ok || c3=no

# A new spec the line does not name ends the window: live, archived, and with only a spec.md on
# disk (no git here, so "written" is the only state there is — committed or not is the same).
fixture r adopted_tree ds-adopt-new; adopt "$r" "$ADOPTED"; spec_in "$r/.specs/30-new"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *"already exist"*30-new*) c5=ok ;; *) c5="no($err)" ;; esac
# The remedy is the documents, never the line extended: no `- Specs before bootstrap: <names>`
# is written out for the session to paste. C4.
case "$err" in *"Specs before bootstrap: "*) c6="no($err)" ;; *) c6=ok ;; esac
fixture r adopted_tree ds-adopt-new-arch; adopt "$r" "$ADOPTED"; spec_in "$r/.specs/_archive/30-new"
out=$(run_docset "$r"); [ "$out" = "1" ] && c7=ok || c7=no

# A name with no directory of that exact name fails, even on a tree with no spec at all —
# which passes today, because the line is unread. The comparison is exact: on a case-insensitive
# filesystem `7-Export` would find `7-export` through a path lookup.
fixture r init_tree ds-adopt-ghost bootstrap; adopt "$r" "40-later"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c8=ok || c8=no
case "$err" in *40-later*misspelt*) c9=ok ;; *) c9="no($err)" ;; esac
fixture r adopted_tree ds-adopt-case; adopt "$r" '3-login, 7-Export, 12-search, 15-audit, 21-billing'
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c10=ok || c10=no
# Both halves of a misspelling in ONE run: the unknown name and the real directory it missed.
case "$err" in *7-Export*7-export*|*7-export*7-Export*) c11=ok ;; *) c11="no($err)" ;; esac

# A named spec in both places is one name with two specs: one of them was written after the
# declaration, or an archive sweep was left half done. Neither is a pass.
fixture r adopted_tree ds-adopt-both; adopt "$r" "$ADOPTED"; spec_in "$r/.specs/15-audit"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c12=ok || c12=no
case "$err" in *".specs/15-audit"*".specs/_archive/15-audit"*|*".specs/_archive/15-audit"*".specs/15-audit"*) c13=ok ;; *) c13="no($err)" ;; esac

# An entry that is not a directory name fails and is named. Each passes today on an empty .specs/.
# Exit 1 alone proves nothing here: every one of these is also a name no directory has, so the
# unknown-name branch fails them too. The MESSAGE is the entry branch's, and the last tree names
# every spec on disk exactly, so only the trailing empty entry can fail it (found in review).
c14=ok
for v in '7-a,,8-b' '7-a,' '../7-a' '7-a/spec.md' '.' '..'; do
  fixture r init_tree "ds-adopt-bad-$(printf '%s' "$v" | tr -c 'a-z0-9' '_')" bootstrap; adopt "$r" "$v"
  out=$(run_docset "$r"); err=$(cat "$TMP/derr")
  [ "$out" = "1" ] || c14="no($v: passed)"
  case "$err" in *"not a spec directory's name"*) : ;; *) c14="no($v: $err)" ;; esac
done
fixture r adopted_tree ds-adopt-bad-only; adopt "$r" "$ADOPTED,"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$out:$err" in 1:*"not a spec directory's name"*) : ;; *) c14="no(only-entry: $out $err)" ;; esac
case "$err" in *"exact name"*|*"already exist"*) c14="no(only-entry fell through: $err)" ;; esac

# Absent and empty are the same: no adoption, and today's verdicts. An empty value is the anchor
# check's to fail, not this one's (case 409).
fixture r init_tree ds-adopt-empty bootstrap; printf -- '- Specs before bootstrap:   \n' >> "$r/.steering/tech.md"
out=$(run_docset "$r"); [ "$out" = "0" ] && c15=ok || c15="no($(cat "$TMP/derr"))"
fixture r init_tree ds-adopt-empty-spec bootstrap; printf -- '- Specs before bootstrap:\n' >> "$r/.steering/tech.md"
spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); [ "$out" = "1" ] && c16=ok || c16=no

# Spent: read only under `bootstrap`, as `- Target:` is. A settled project's old line changes
# no verdict, even one that names nothing on disk.
fixture r docset_repo ds-adopt-spent minimum; spec_in "$r/.specs/7-a-thing"; adopt "$r" "nothing-here"
out=$(run_docset "$r"); [ "$out" = "0" ] && c17=ok || c17="no($(cat "$TMP/derr"))"

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14$c15$c16$c17" = "okokokokokokokokokokokokokokokokok" ] \
  && report "an adopted project's bootstrap passes, and ends at the first spec its line does not name" ok \
  || report "an adopted project's bootstrap passes, and ends at the first spec its line does not name" no \
     "exact=$c1 says-adopted=$c2 cascade-defers=$c3 new-red=$c4 names-new=$c5 no-append-text=$c6 new-archived-red=$c7 ghost-red=$c8 ghost-causes=$c9 case-red=$c10 both-halves=$c11 both-places-red=$c12 names-both=$c13 bad-entries=$c14 empty-is-absent=$c15 empty-still-expires=$c16 spent-unread=$c17"

# 408. #309 AC3, AC4, AC8 — every refusal names a declaration that passes for the tree it was
#      printed on.
#
# The remediation text is part of the guard (#127). The absent-`Mode` refusal advised
# `bootstrap` "if the inception documents are not written yet" whatever was on disk, and a
# project with shipped specs that took the advice failed one run later: the checker
# contradicting itself, which #127 ended for a fresh install and this issue found again for an
# adopted one. So the refusal now looks at `.specs/` and `- Docs:` before advising, and the
# matrix at the end takes each refusal's own words, applies them, and runs the check again.
nomode_tree() { # nomode_tree <name> — init_tree with the `- Mode:` line removed
  fixture r init_tree "$1" bootstrap
  grep -v '^- Mode:' "$r/.steering/tech.md" > "$r/.steering/tech.new"
  mv "$r/.steering/tech.new" "$r/.steering/tech.md"
  echo "$r"
}
inception_docs() { mkdir -p "$1/docs"; for f in PRD DESIGN BACKLOG; do printf 'x\n' > "$1/docs/$f.md"; done; }

# No `.specs/` at all is no spec, not an unreadable directory: the advice is `bootstrap`, and
# the refusal still names the missing line rather than a scan it never needed.
fixture r nomode_tree ds-nm-nospecs; rmdir "$r/.specs"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *'`- Mode: bootstrap`'*"never assumed"*) c2=ok ;; *) c2="no($err)" ;; esac
case "$err" in *"cannot be read"*) c3="no($err)" ;; *) c3=ok ;; esac

# The issue's tree with no line: the adoption line, written out in full, or the documents.
fixture r nomode_tree ds-nm-adopted
for s in 3-login 7-export 12-search; do spec_in "$r/.specs/$s"; done
for s in 15-audit 21-billing; do spec_in "$r/.specs/_archive/$s"; done
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *'`- Specs before bootstrap: 12-search, 15-audit, 21-billing, 3-login, 7-export`'*) c5=ok ;; *) c5="no($err)" ;; esac
case "$err" in *"PRD.md (via prd)"*"declare \`minimum\`"*) c6=ok ;; *) c6="no($err)" ;; esac

# The documents written: `minimum`, never `bootstrap`, which would defer the cascade check
# over documents that exist.
fixture r nomode_tree ds-nm-docs; spec_in "$r/.specs/7-a-thing"; inception_docs "$r"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *'`- Mode: minimum`'*) c7=ok ;; *) c7="no($err)" ;; esac
case "$err" in *'`- Mode: bootstrap`'*|*"Specs before bootstrap: "*) c8="no($err)" ;; *) c8=ok ;; esac

# A spec directory whose name would not survive the line's split is named, and the adoption line
# is not offered: written out, it would fail one run later.
fixture r nomode_tree ds-nm-comma; spec_in "$r/.specs/7-a,b"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *"7-a,b"*) c9=ok ;; *) c9="no($err)" ;; esac
case "$err" in *"Specs before bootstrap: "*) c10="no($err)" ;; *) c10=ok ;; esac

# A remote `- Docs:` keeps today's text: the remote refusal follows whatever mode is declared.
fixture r nomode_tree ds-nm-remote; spec_in "$r/.specs/7-a-thing"
sed 's|^- Docs: .*|- Docs: https://example.invalid/docs|' "$r/.steering/tech.md" > "$r/.steering/t" && mv "$r/.steering/t" "$r/.steering/tech.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c11=ok || c11=no
case "$err" in *"Specs before bootstrap"*) c12="no($err)" ;; *) c12=ok ;; esac

# The cascade check refuses too, and points at the set check rather than restating its advice.
cp "$ROOT/assets/check-document-cascade.py" "$r/scripts/"
cerr=$( cd "$r" && python3 scripts/check-document-cascade.py 2>&1 >/dev/null ); crc=$?
[ "$crc" = "1" ] && c13=ok || c13=no
case "$cerr" in *check-document-set.py*) c14=ok ;; *) c14="no($cerr)" ;; esac

# AC4. An expired `bootstrap` with no `- Target:` names `full` only after its opt-in set — and,
# per #141, names that set as a group, not by file.
fixture r init_tree ds-nm-expired bootstrap; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *"declare \`minimum\`"*"\`full\`"*opt-in*) c15=ok ;; *) c15="no($err)" ;; esac
case "$err" in *"or \`full\` in"*) c16="no($err)" ;; *) c16=ok ;; esac
# ...and `minimum` or `full` missing a document names the skill that writes it.
fixture r docset_repo ds-nm-min-missing minimum; rm "$r/docs/DESIGN.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *"DESIGN.md (via design-doc)"*) c17=ok ;; *) c17="no($err)" ;; esac

# THE MATRIX. Each absent-`Mode` refusal across specs (none, live, archived — the fixture has no
# git, so every spec is also uncommitted) and documents (absent, present). The first `- Mode:`
# the message writes out, and the adoption line if it writes one, are applied as written, and
# the set check is run again. It must pass. The documents remedies are checked by text above.
c18=ok
for specs in none live archived; do
  for docs in absent present; do
    fixture r nomode_tree "ds-nm-mx-$specs-$docs"
    case "$specs" in live) spec_in "$r/.specs/4-one"; spec_in "$r/.specs/9-two" ;; archived) spec_in "$r/.specs/_archive/4-one" ;; esac
    [ "$docs" = present ] && inception_docs "$r"
    out=$(run_docset "$r"); err=$(cat "$TMP/derr")
    [ "$out" = "1" ] || { c18="no($specs/$docs: refusal passed)"; continue; }
    adv=$(printf '%s' "$err" | python3 -c '
import re, sys
t = sys.stdin.read()
m = re.search(r"`(- Mode: [a-z]+)`", t)
a = re.search(r"`(- Specs before bootstrap: [^`]*)`", t)
print(m.group(1) if m else "")
print(a.group(1) if a else "")')
    mline=$(printf '%s\n' "$adv" | sed -n 1p); aline=$(printf '%s\n' "$adv" | sed -n 2p)
    [ -n "$mline" ] || { c18="no($specs/$docs: names no mode: $err)"; continue; }
    printf '%s\n' "$mline" >> "$r/.steering/tech.md"
    [ -n "$aline" ] && printf '%s\n' "$aline" >> "$r/.steering/tech.md"
    out=$(run_docset "$r")
    [ "$out" = "0" ] || c18="no($specs/$docs: '$mline' '$aline' then: $(cat "$TMP/derr"))"
  done
done

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14$c15$c16$c17$c18" = "okokokokokokokokokokokokokokokokokok" ] \
  && report "every document-set refusal names a declaration that passes for its tree" ok \
  || report "every document-set refusal names a declaration that passes for its tree" no \
     "nospecs-red=$c1 nospecs-bootstrap=$c2 nospecs-not-unreadable=$c3 adopted-red=$c4 writes-line=$c5 docs-alternative=$c6 docs-minimum=$c7 docs-not-bootstrap=$c8 names-unwritable=$c9 no-unwritable-line=$c10 remote-red=$c11 remote-today=$c12 cascade-red=$c13 cascade-points=$c14 expired-sets=$c15 no-bare-full=$c16 via-skill=$c17 matrix=$c18"

# 409. #309 AC5 — `- Specs before bootstrap:` joins the anchors, in every mode, as `- Target:` did.
#
# The set check reads the line only under `bootstrap`, but it reads it with the same exact
# expression as every other anchor. `- **Specs before bootstrap: 3-login**` yields nothing, the
# window reads as undeclared, and the project is told its specs expired it: #34's silent discard
# in the line meant to stop a false block. The form is held in every mode, as `- Target:`'s is,
# because a line nobody can read is wrong whichever mode it sits beside.
c1=ok; c2=ok
for m in bootstrap minimum; do
  fixture r anchor_repo "anc-sbb-bold-$m" '- Owns: x'
  printf -- '- Mode: %s\n- **Specs before bootstrap: 3-login**\n' "$m" >> "$r/.steering/tech.md"
  out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
  [ "$out" = "1" ] || c1="no($m)"
  case "$err" in *"Specs before bootstrap"*) : ;; *) c2="no($m: $err)" ;; esac
done
# An empty value is the anchor check's to fail: the set check reads it as no line at all.
fixture r anchor_repo anc-sbb-empty '- Owns: x'
printf -- '- Mode: bootstrap\n- Specs before bootstrap:\n' >> "$r/.steering/tech.md"
out=$(run_anchors "$r"); [ "$out" = "1" ] && c3=ok || c3=no
# Correctly written passes, and absent is silent: every install without specs has no such line.
fixture r anchor_repo anc-sbb-ok '- Owns: x'
printf -- '- Mode: bootstrap\n- Specs before bootstrap: 3-login, 7-export\n' >> "$r/.steering/tech.md"
out=$(run_anchors "$r"); [ "$out" = "0" ] && c4=ok || c4="no($(cat "$TMP/aerr"))"
fixture r anchor_repo anc-sbb-absent '- Owns: x'
out=$(run_anchors "$r"); [ "$out" = "0" ] && c5=ok || c5=no

[ "$c1$c2$c3$c4$c5" = "okokokokok" ] \
  && report "a bolded or empty Specs before bootstrap fails the anchor guard in any mode, an absent one is silent" ok \
  || report "a bolded or empty Specs before bootstrap fails the anchor guard in any mode, an absent one is silent" no \
     "bold-red=$c1 names-key=$c2 empty-red=$c3 plain-green=$c4 absent-green=$c5"

# 410. #309 AC3 — with no `- Mode:` line, a `.specs/` that cannot be read is a refusal that says
#      the declaration cannot be named, and still names the missing line (found in review).
#
# The advice depends on what `.specs/` holds, so an unreadable one leaves nothing true to
# advise: neither `bootstrap` nor the adoption line. Both depths are covered, the directory
# itself and an entry inside it, with symlink loops rather than `chmod 000` so that root cannot
# make the case vacuous: no `note_skip` guard, and a filesystem without `ln -s` turns it red,
# the safe direction, as case 14 is left.
c1=ok; c2=ok; c3=ok
fixture r nomode_tree ds-nm-loop-dir; rmdir "$r/.specs"; ln -s .specs "$r/.specs"
fixture r2 nomode_tree ds-nm-loop-entry; ln -s 7-a "$r2/.specs/7-a"
for t in "$r" "$r2"; do
  out=$(run_docset "$t"); err=$(cat "$TMP/derr")
  [ "$out" = "1" ] || c1="no(${t##*/})"
  case "$err" in *"cannot be named"*) : ;; *) c2="no(${t##*/}: $err)" ;; esac
  # The refusal is about the missing line; the read error is why no remedy follows it.
  case "$err" in *"no readable \`- Mode:\` line"*"never assumed"*) : ;; *) c3="no(${t##*/}: $err)" ;; esac
  case "$err" in *"Mode: bootstrap"*|*"Specs before bootstrap: "*) c3="no(${t##*/} advised: $err)" ;; esac
done

[ "$c1$c2$c3" = "okokok" ] \
  && report "with no Mode line, an unreadable .specs/ names no declaration and still names the line" ok \
  || report "with no Mode line, an unreadable .specs/ names no declaration and still names the line" no \
     "red=$c1 cannot-be-named=$c2 names-mode=$c3"

# 411. #340 AC1, AC2, AC11 — the quality gate runs the harness checks from its own tree, so a fix
#      the plugin ships decides the verdict whatever copy the `- Validators:` line still names.
#
# The reproduction: `init` copied the guards into the project's scripts/ and named them on the
# line, so a plugin update reached the gate and not the copies. The fixture is a plugin in the
# layout the plugin cache, the release zip and this repository share — `.claude-plugin/plugin.json`
# beside hooks/, the checks in assets/ — whose check-document-set.py now blocks this tree, and a
# project whose line names a stale copy that passes. RED on b0a71bd, for that reason: the gate ran
# the line alone, the stale copy passed, and the turn ended as a pass.
hc_plugin() { # hc_plugin <fixture dir> — plugin/ in the shipped layout with passing checks, and project/
  _hp="$1"; mkdir -p "$_hp/plugin/.claude-plugin" "$_hp/plugin/hooks" "$_hp/plugin/assets" "$_hp/project/.steering" "$_hp/project/scripts"
  printf '{ "name": "gate-sdd", "version": "9.9.9" }\n' > "$_hp/plugin/.claude-plugin/plugin.json"
  cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$_hp/plugin/hooks/"
  [ ! -f "$ROOT/hooks/harness-checks.sh" ] || cp "$ROOT/hooks/harness-checks.sh" "$_hp/plugin/hooks/"
  printf 'exit 0\n' > "$_hp/plugin/assets/check-steering-anchors.sh"
  for _hn in check-locks.py check-document-set.py check-document-cascade.py; do printf 'raise SystemExit(0)\n' > "$_hp/plugin/assets/$_hn"; done
  printf 'raise SystemExit(0)\n' > "$_hp/project/scripts/check-document-set.py"
  printf -- '- Validators: python3 scripts/check-document-set.py\n' > "$_hp/project/.steering/tech.md"
  ( cd "$_hp/project" && git init -q -b main && git config user.email t@t && git config user.name t \
    && printf 'ran.log\n' > .git/info/exclude && echo one > src.txt && git add -A && git commit -qm init ) >/dev/null 2>&1
}
hc_fix() { printf 'print("check-document-set: the shipped fix blocks this tree")\nraise SystemExit(1)\n' > "$1/plugin/assets/check-document-set.py"; }
run_hc() { ( cd "$1/project" && sh "$1/plugin/hooks/quality-gate.sh" >/dev/null 2>"$TMP/hcerr" </dev/null; echo "exit=$?" ) }

p="$TMP/hc-stale"; hc_plugin "$p"; hc_fix "$p"
out=$(run_hc "$p"); err=$(cat "$TMP/hcerr")
case "$out" in *exit=2*) c1=ok ;; *) c1="no($out)" ;; esac
case "$err" in *"the shipped fix blocks this tree"*) c2=ok ;; *) c2="no($err)" ;; esac
# The runner's last line names what failed, so a block that keeps only a tail still says.
case "$err" in *"harness-checks: failed: check-document-set.py"*) c3=ok ;; *) c3="no($err)" ;; esac

# An empty line, and an absent one, still run the runner: the line holds only the project's own
# commands now, and a migration can leave it empty. No tech.md at all still passes: that is a
# project that does not use the harness.
p="$TMP/hc-empty"; hc_plugin "$p"; hc_fix "$p"; printf -- '- Validators:\n' > "$p/project/.steering/tech.md"
out=$(run_hc "$p"); case "$out" in *exit=2*) c4=ok ;; *) c4="no($out)" ;; esac
p="$TMP/hc-absent"; hc_plugin "$p"; hc_fix "$p"; printf -- '- Reviewer: r\n' > "$p/project/.steering/tech.md"
out=$(run_hc "$p"); case "$out" in *exit=2*) c5=ok ;; *) c5="no($out)" ;; esac
p="$TMP/hc-absent-green"; hc_plugin "$p"; printf -- '- Reviewer: r\n' > "$p/project/.steering/tech.md"
out=$(run_hc "$p"); case "$out" in *exit=0*) c6=ok ;; *) c6="no($out $(cat "$TMP/hcerr"))" ;; esac
p="$TMP/hc-notech"; hc_plugin "$p"; hc_fix "$p"; rm "$p/project/.steering/tech.md"
out=$(run_hc "$p"); case "$out" in *exit=0*) c7=ok ;; *) c7="no($out)" ;; esac

# A missing check fails closed and names its path: never the template's `[ -f x ] || exit 0`.
p="$TMP/hc-missing"; hc_plugin "$p"; rm "$p/plugin/assets/check-locks.py"
out=$(run_hc "$p"); err=$(cat "$TMP/hcerr")
case "$out:$err" in *exit=2*:*"plugin/assets/check-locks.py is missing"*) c8=ok ;; *) c8="no($out $err)" ;; esac

# A check reads its own tree's library, whatever GATE_SDD_HOOKS the environment exports.
p="$TMP/hc-lib"; hc_plugin "$p"
printf 'echo "lib=$GATE_SDD_HOOKS"\nexit 1\n' > "$p/plugin/assets/check-steering-anchors.sh"
out=$( cd "$p/project" && GATE_SDD_HOOKS=/elsewhere/hooks sh "$p/plugin/hooks/quality-gate.sh" >/dev/null 2>"$TMP/hcerr" </dev/null; echo "exit=$?" ); err=$(cat "$TMP/hcerr")
case "$err" in *"lib=$p/plugin/hooks"*) c9=ok ;; *) c9="no($err)" ;; esac

# A plugin path holding a space: the runner's command is a literal `eval` expands, never re-read.
p="$TMP/hc with space"; hc_plugin "$p"
out=$(run_hc "$p"); case "$out" in *exit=0*) c10=ok ;; *) c10="no($out $(cat "$TMP/hcerr"))" ;; esac
hc_fix "$p"; out=$(run_hc "$p"); case "$out" in *exit=2*) c11=ok ;; *) c11="no($out)" ;; esac

# One list, three readers: the signal block names the command that was running, counted with the
# runner first. A reader that numbered the line alone would name the command before it.
p="$TMP/hc-sig"; hc_plugin "$p"
printf -- "- Validators: true, sh -c 'kill -s HUP 0; sleep 1'\n" > "$p/project/.steering/tech.md"
( cd "$p/project" && in_session sh "$p/plugin/hooks/quality-gate.sh" >/dev/null 2>"$TMP/hcerr" </dev/null ); err=$(cat "$TMP/hcerr")
case "$err" in *"It was running: sh -c 'kill -s HUP 0; sleep 1'."*) c12=ok ;; *) c12="no($err)" ;; esac

# A pass is not trusted across a change to a check the runner runs, or to a steering value one
# reads: each edit below runs the line again, and nothing else does.
p="$TMP/hc-fp"; hc_plugin "$p"
printf -- '- Validators: sh -c "echo x >> ran.log"\n- Source globs: *.txt\n' > "$p/project/.steering/tech.md"
hc_runs() { [ -f "$p/project/ran.log" ] && wc -l < "$p/project/ran.log" | tr -d ' ' || echo 0; }
run_hc "$p" >/dev/null; run_hc "$p" >/dev/null; c13=ok; [ "$(hc_runs)" = 1 ] || c13="no(skip: $(hc_runs))"
want=1
printf '# fixed in place\nraise SystemExit(0)\n' > "$p/plugin/assets/check-locks.py"
run_hc "$p" >/dev/null; want=$((want + 1)); [ "$(hc_runs)" = "$want" ] || c13="no(check edit: $(hc_runs))"
for l in '- Docs: docs/' '- Mode: minimum' '- Target: full' '- Specs before bootstrap: 1-a'; do
  printf '%s\n' "$l" >> "$p/project/.steering/tech.md"
  run_hc "$p" >/dev/null; want=$((want + 1)); [ "$(hc_runs)" = "$want" ] || c13="no($l: $(hc_runs) of $want)"
done
run_hc "$p" >/dev/null; [ "$(hc_runs)" = "$want" ] || c13="no(re-skip: $(hc_runs))"

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13" = "okokokokokokokokokokokokok" ] \
  && report "the quality gate runs the harness checks from its own tree, whatever the line names" ok \
  || report "the quality gate runs the harness checks from its own tree, whatever the line names" no \
     "stale-red=$c1 fix-shown=$c2 names-failed=$c3 empty-line=$c4 absent-line=$c5 absent-green=$c6 no-tech-passes=$c7 missing=$c8 own-lib=$c9 space=$c10 space-red=$c11 signal-numbered=$c12 fingerprint=$c13"

# 412. #340 AC4 — check-locks.py verifies the repository it is run in, not the one it sits in.
#
# It took its root from its own location, `Path(__file__).resolve().parent.parent`, which was
# right only while it was a copy in each project's scripts/. Run from the plugin's assets/ — as the
# gate's runner now runs it — it hashed the plugin's own rulebooks and passed with the project's
# never read: a pass about the wrong tree. So the root is the git toplevel of the working
# directory, a run outside a repository fails closed, and `--update` writes that repository's
# locks alone. The plugin here holds a drifted rulebook of its own, so a checker reading the wrong
# tree cannot pass by accident in either direction.
lk_plugin() { # lk_plugin <fixture dir> — plugin/assets/check-locks.py with a drifted plugin rulebook; project/ with a pinned one
  _lk="$1"; mkdir -p "$_lk/plugin/assets" "$_lk/plugin/reviewers/shipped/rules" "$_lk/project/.claude/agents/proj/rules"
  cp "$ROOT/assets/check-locks.py" "$_lk/plugin/assets/"
  printf '# rules\n- **S-1** a shipped rule.\n' > "$_lk/plugin/reviewers/shipped/rules/s.md"
  write_lock "$_lk/plugin/reviewers/shipped" rules/s.md; echo drift >> "$_lk/plugin/reviewers/shipped/rules/s.md"
  printf '# rules\n- **P-1** a project rule.\n' > "$_lk/project/.claude/agents/proj/rules/p.md"
  write_lock "$_lk/project/.claude/agents/proj" rules/p.md
  ( cd "$_lk/project" && git init -q -b main ) >/dev/null 2>&1
}
run_lk() { ( cd "$1" && python3 "$2" ${3+"$3"} >"$TMP/lkout" 2>"$TMP/lkerr"; echo "exit=$?" ) }

p="$TMP/lk-clean"; lk_plugin "$p"
out=$(run_lk "$p/project" "$p/plugin/assets/check-locks.py")
case "$out" in *exit=0*) c1=ok ;; *) c1="no($out $(cat "$TMP/lkerr"))" ;; esac
case "$(cat "$TMP/lkout")" in *".claude/agents"*) c2=ok ;; *) c2="no($(cat "$TMP/lkout"))" ;; esac
# From a subdirectory too: the toplevel, not the cwd.
mkdir -p "$p/project/src/deep"
out=$(run_lk "$p/project/src/deep" "$p/plugin/assets/check-locks.py"); case "$out" in *exit=0*) c3=ok ;; *) c3="no($out)" ;; esac

# The project's drift is found from the plugin's copy, and the message names a re-pin command
# that would run: this file, by its own path, from the project.
p="$TMP/lk-drift"; lk_plugin "$p"; echo edit >> "$p/project/.claude/agents/proj/rules/p.md"
out=$(run_lk "$p/project" "$p/plugin/assets/check-locks.py"); err=$(cat "$TMP/lkerr")
case "$out:$err" in *exit=1*:*"proj"*"drifted"*) c4=ok ;; *) c4="no($out $err)" ;; esac
# Resolved, as the checker resolves its own path: on macOS $TMP is a link into /private.
lk_self="$(cd "$p/plugin/assets" && pwd -P)/check-locks.py"
case "$err" in *"python3 $lk_self --update"*) c5=ok ;; *) c5="no($err)" ;; esac
case "$err" in *"./scripts/check-locks.py"*) c6="no(names the old copy: $err)" ;; *) c6=ok ;; esac
# Its Claude Code form names the remedy when the variable is unset, as the digest's command does.
case "$err" in *'python3 "${GATE_SDD_PLUGIN_ROOT:?is unset; start a new Claude Code session}/assets/check-locks.py" --update'*) c10=ok ;; *) c10="no($err)" ;; esac

# `--update` from the plugin's copy re-pins the project's lock and leaves the plugin's alone.
before=$(cat "$p/plugin/reviewers/shipped/rules-lock.json")
run_lk "$p/project" "$p/plugin/assets/check-locks.py" --update >/dev/null
out=$(run_lk "$p/project" "$p/plugin/assets/check-locks.py"); case "$out" in *exit=0*) c7=ok ;; *) c7="no($out $(cat "$TMP/lkerr"))" ;; esac
[ "$(cat "$p/plugin/reviewers/shipped/rules-lock.json")" = "$before" ] && c8=ok || c8=no

# Outside any repository there is no project to verify, and that is a failure, not "nothing
# to verify": the vacuous pass is left only where a repository has no rulebook yet.
p="$TMP/lk-norepo"; lk_plugin "$p"; mkdir -p "$TMP/lk-norepo-cwd"
out=$( cd "$TMP/lk-norepo-cwd" && GIT_CEILING_DIRECTORIES="$TMP" python3 "$p/plugin/assets/check-locks.py" >/dev/null 2>"$TMP/lkerr"; echo "exit=$?" )
case "$out:$(cat "$TMP/lkerr")" in *exit=1*:*"not inside a git repository"*) c9=ok ;; *) c9="no($out $(cat "$TMP/lkerr"))" ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10" = "okokokokokokokokokok" ] \
  && report "check-locks.py verifies the repository it is run in, from any location" ok \
  || report "check-locks.py verifies the repository it is run in, from any location" no \
     "clean=$c1 names-project=$c2 subdir=$c3 drift=$c4 repin-command=$c5 no-old-copy=$c6 update=$c7 plugin-untouched=$c8 no-repo=$c9 remedy=$c10"

# 413. #340 AC5, AC6 — the runner's two layouts, its one skip, and the state where a turn end could
#      run a gate copy with no harness checks.
#
# Remote Docs: the condition `init` has always used to leave the document checks uninstalled, so
# the runner skips those two and says so, and nothing else. A missing `- Mode:` blocks with the
# document-set check's own remedy, which #309 made one a project with shipped specs can follow.
# Flat: Antigravity's `.agents/hooks/` holds the runner and the checks side by side, with no
# plugin manifest above, and the runner reads its checks from beside itself. And an Antigravity
# gate copy from before the runner existed runs only the line, which after a migration names no
# harness check, so the anchor check fails it wherever it runs: at a Claude Code turn end in a
# dual-target project, and in CI.
p="$TMP/hc-remote"; hc_plugin "$p"; hc_fix "$p"
printf -- '- Validators:\n- Docs: https://example.invalid/docs\n' > "$p/project/.steering/tech.md"
out=$(run_hc "$p"); case "$out" in *exit=0*) c1=ok ;; *) c1="no($out $(cat "$TMP/hcerr"))" ;; esac
hout=$( cd "$p/project" && sh "$p/plugin/hooks/harness-checks.sh" 2>&1 )
case "$hout" in *"check-document-set.py: not applicable"*"check-document-cascade.py: not applicable"*) c2=ok ;; *) c2="no($hout)" ;; esac
case "$hout" in *"--- check-locks.py"*) c3=ok ;; *) c3="no(skipped more: $hout)" ;; esac

# A missing `- Mode:`, through the real checks: the runner blocks, and the block carries the
# document-set check's remedy for this tree — `bootstrap` with the adoption line written out.
p="$TMP/hc-nomode"; hc_plugin "$p"
cp "$ROOT/assets/check-steering-anchors.sh" "$ROOT/assets/check-locks.py" "$ROOT/assets/check-document-set.py" "$ROOT/assets/check-document-cascade.py" "$p/plugin/assets/"
mkdir -p "$p/project/.github/ISSUE_TEMPLATE" "$p/project/.specs/3-login" "$p/project/.work_logs"
for t in feature bug chore; do printf 'x\n' > "$p/project/.github/ISSUE_TEMPLATE/$t.md"; done
printf '# Spec\n' > "$p/project/.specs/3-login/spec.md"
printf -- '- Validators:\n- Docs: docs/\n' > "$p/project/.steering/tech.md"
out=$(run_hc "$p"); err=$(cat "$TMP/hcerr")
case "$out" in *exit=2*) c4=ok ;; *) c4="no($out)" ;; esac
case "$err" in *"no readable \`- Mode:\` line"*"- Specs before bootstrap: 3-login"*) c5=ok ;; *) c5="no($err)" ;; esac

# Flat: the checks beside the runner, and the runner reads them there.
r="$TMP/hc-flat"; mkdir -p "$r/.agents/hooks" "$r/.steering"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$r/.agents/hooks/"; harness_stubs "$r/.agents/hooks"
printf 'print("flat cascade ran")\nraise SystemExit(1)\n' > "$r/.agents/hooks/check-document-cascade.py"
printf -- '- Validators:\n' > "$r/.steering/tech.md"
( cd "$r" && git init -q -b main ) >/dev/null 2>&1
out=$( cd "$r" && sh .agents/hooks/quality-gate.sh >/dev/null 2>"$TMP/hcerr"; echo "exit=$?" ); err=$(cat "$TMP/hcerr")
case "$out:$err" in *exit=2*:*"flat cascade ran"*"failed: check-document-cascade.py"*) c6=ok ;; *) c6="no($out $err)" ;; esac
case "$(sh "$r/.agents/hooks/harness-checks.sh" --files)" in *"$r/.agents/hooks/check-locks.py"*) c7=ok ;; *) c7=no ;; esac

# The anchor check fails an Antigravity gate copy with no runner beside it, and only that.
fixture r anchor_repo anc-hc-norunner '- Owns: x'; mkdir -p "$r/.agents/hooks"; ( cd "$r" && git init -q -b main ) >/dev/null 2>&1
cp "$ROOT/hooks/quality-gate.sh" "$r/.agents/hooks/"
out=$(run_anchors "$r"); err=$(cat "$TMP/aerr" 2>/dev/null)
case "$out:$err" in 1:*".agents/hooks/quality-gate.sh"*"harness-checks.sh"*) c8=ok ;; *) c8="no($out $err)" ;; esac
cp "$ROOT/hooks/harness-checks.sh" "$r/.agents/hooks/"
out=$(run_anchors "$r"); [ "$out" = 0 ] && c9=ok || c9="no($(cat "$TMP/aerr"))"
fixture r anchor_repo anc-hc-none '- Owns: x'; out=$(run_anchors "$r"); [ "$out" = 0 ] && c10=ok || c10=no

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10" = "okokokokokokokokokok" ] \
  && report "the runner skips only for remote Docs, reads either layout, and an old Antigravity gate copy fails the anchor check" ok \
  || report "the runner skips only for remote Docs, reads either layout, and an old Antigravity gate copy fails the anchor check" no \
     "remote-pass=$c1 says-na=$c2 skips-only-docs=$c3 nomode-red=$c4 nomode-remedy=$c5 flat=$c6 flat-files=$c7 old-copy-red=$c8 with-runner-green=$c9 no-agents-silent=$c10"

# 414. #340 AC3, AC7 — the digest names the runner command for the tree it ran from, and says,
#      without blocking, when the contract copy or the line has fallen behind that tree.
#
# By hand the harness checks need a command, and the right one depends on where the digest ran:
# the plugin's, through `plugin-gate.sh`, reachable from the session's shell only through
# GATE_SDD_PLUGIN_ROOT, whose `:?` names the remedy when it is unset rather than running nothing;
# a path inside the project, which is the command itself (this repository's hooks/, Antigravity's
# `.agents/hooks/`). The two notices are facts, never imperatives: a reviewer contract copy that
# differs from the one the digest's tree ships, and a line that still names a harness check.
dg_tree() { # dg_tree <hooks dir> [plugin] — the digest, its library and the runner in <hooks dir>; with "plugin", the manifest above it
  mkdir -p "$1"; cp "$ROOT/hooks/steering-digest.sh" "$ROOT/hooks/gate-lib.sh" "$1/"; harness_stubs "$1"
  [ "${2-}" != plugin ] || { mkdir -p "$1/../.claude-plugin" "$1/../reviewers/_shared"; printf '{ "version": "9.9.9" }\n' > "$1/../.claude-plugin/plugin.json"; printf 'contract v2\n' > "$1/../reviewers/_shared/reviewer-contract.md"; }
}
dg_project() { # dg_project <dir> [<validators>]
  mkdir -p "$1/.steering"; printf -- '- Validators: %s\n' "${2:-npm test}" > "$1/.steering/tech.md"
  ( cd "$1" && git init -q -b main ) >/dev/null 2>&1
}
run_dg() { ( cd "$1" && sh "$2" 2>/dev/null ) }

# From the plugin, outside the project.
d="$TMP/dg-plugin"; dg_tree "$d/plugin/hooks" plugin; dg_project "$d/project"
out=$(run_dg "$d/project" "$d/plugin/hooks/steering-digest.sh")
case "$out" in *'- Harness checks:'*'sh "${GATE_SDD_PLUGIN_ROOT:?is unset; start a new Claude Code session}/hooks/harness-checks.sh"'*) c1=ok ;; *) c1="no($out)" ;; esac
# From a path inside the project: this repository's shape, and Antigravity's.
d="$TMP/dg-repo"; dg_project "$d"; dg_tree "$d/hooks" plugin
out=$(run_dg "$d" "$d/hooks/steering-digest.sh"); case "$out" in *'- Harness checks:'*'`sh hooks/harness-checks.sh`'*) c2=ok ;; *) c2="no($out)" ;; esac
d="$TMP/dg-agents"; dg_project "$d"; dg_tree "$d/.agents/hooks"
out=$(run_dg "$d" "$d/.agents/hooks/steering-digest.sh"); case "$out" in *'`sh .agents/hooks/harness-checks.sh`'*) c3=ok ;; *) c3="no($out)" ;; esac

# The contract notice: a copy that differs from the tree's, and none for one that matches.
d="$TMP/dg-contract"; dg_tree "$d/plugin/hooks" plugin; dg_project "$d/project"
mkdir -p "$d/project/.claude/agents/_shared"; printf 'contract v1\n' > "$d/project/.claude/agents/_shared/reviewer-contract.md"
out=$(run_dg "$d/project" "$d/plugin/hooks/steering-digest.sh")
case "$out" in *".claude/agents/_shared/reviewer-contract.md differs from the one gate-sdd 9.9.9 ships"*) c4=ok ;; *) c4="no($out)" ;; esac
printf 'contract v2\n' > "$d/project/.claude/agents/_shared/reviewer-contract.md"
out=$(run_dg "$d/project" "$d/plugin/hooks/steering-digest.sh"); case "$out" in *"reviewer-contract.md differs"*) c5="no($out)" ;; *) c5=ok ;; esac

# The line notice: a harness check still named on the line, by any prefix; none otherwise.
d="$TMP/dg-line"; dg_tree "$d/plugin/hooks" plugin; dg_project "$d/project" "npm test, ./scripts/check-locks.py, sh scripts/check-steering-anchors.sh"
out=$(run_dg "$d/project" "$d/plugin/hooks/steering-digest.sh")
case "$out" in *"Validators line still names check-steering-anchors.sh, check-locks.py"*) c6=ok ;; *) c6="no($out)" ;; esac
d="$TMP/dg-line-clean"; dg_tree "$d/plugin/hooks" plugin; dg_project "$d/project"
out=$(run_dg "$d/project" "$d/plugin/hooks/steering-digest.sh"); case "$out" in *"still names"*) c7="no($out)" ;; *) c7=ok ;; esac
# Facts, never imperatives: no line the digest prints begins with a verb aimed at the reader.
case "$out" in *"- Run "*|*"- Re-run "*|*"- Update "*) c8="no($out)" ;; *) c8=ok ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8" = "okokokokokokokok" ] \
  && report "the digest names the runner for the tree it ran from, and notices a stale contract or line" ok \
  || report "the digest names the runner for the tree it ran from, and notices a stale contract or line" no \
     "plugin=$c1 repo=$c2 agents=$c3 contract-stale=$c4 contract-same=$c5 line-names=$c6 line-clean=$c7 facts=$c8"


# 415. #340 AC3 — the allow-list checker requires the harness checks beside the validators. The
#      line no longer names them, so an allow-list that covers only the line leaves a reviewer
#      unable to re-run what the gate runs first; the dogfood reviewer names this repository's
#      runner command, and every reviewer names the checks.
fixture r allowlist_repo al-hc-control; out=$(run_allowlist "$r"); [ "$out" = 0 ] && c1=ok || c1="no($(cat "$TMP/alerr"))"
fixture r allowlist_repo al-hc-norunner
grep -v 'harness-checks.sh' "$r/.claude/agents/gate-sdd-reviewer.md" > "$r/g.md" && mv "$r/g.md" "$r/.claude/agents/gate-sdd-reviewer.md"
out=$(run_allowlist "$r"); err=$(cat "$TMP/alerr")
case "$out:$err" in 1:*"absent: sh hooks/harness-checks.sh"*) c2=ok ;; *) c2="no($out $err)" ;; esac
fixture r allowlist_repo al-hc-noref
grep -v 'harness checks' "$r/reviewers/python-reviewer.md" > "$r/p.md" && mv "$r/p.md" "$r/reviewers/python-reviewer.md"
out=$(run_allowlist "$r"); err=$(cat "$TMP/alerr")
case "$out:$err" in 1:*"python-reviewer.md does not name the harness checks"*) c3=ok ;; *) c3="no($out $err)" ;; esac
[ "$c1$c2$c3" = "okokok" ] \
  && report "the reviewer allow-list checker requires the harness checks beside the validators" ok \
  || report "the reviewer allow-list checker requires the harness checks beside the validators" no "control=$c1 dogfood-runner=$c2 reference-names=$c3"

# 416. #340 AC3 — a command a reader pastes names its remedy when the variable it reads is unset.
#      `sh "$GATE_SDD_HOOKS/harness-checks.sh"` with the variable unset is `sh /harness-checks.sh`,
#      a "No such file" that says nothing about the variable, and `python3 "$GATE_SDD_PLUGIN_ROOT/…"`
#      the same. The Design gives each the `${VAR:?remedy}` form the digest already prints, so the
#      shell itself names the fix. Scanned: every Markdown statement a reader copies from, and
#      check-locks.py's drift message. docs/verified.md is left out, because it quotes the commands
#      as they were run.
hv_files=$(cd "$ROOT" && { ls README.md README.ja.md AGENTS.md CONTRIBUTING.md hooks/templates/README.md assets/check-locks.py; find skills reviewers docs -name '*.md' ! -path docs/verified.md; } 2>/dev/null)
hv_bare=$(cd "$ROOT" && printf '%s\n' "$hv_files" | while IFS= read -r f; do grep -nE '"\$(GATE_SDD_HOOKS|GATE_SDD_PLUGIN_ROOT)/' "$f" /dev/null; done)
[ -z "$hv_bare" ] && c1=ok || c1="no($hv_bare)"
# The remedy holds no apostrophe: inside "${…:?…}" bash, and so macOS's sh, reads one as an
# opening quote, and the command is a syntax error that runs nothing.
hv_run='sh "${GATE_SDD_HOOKS:?set it to the hooks/ of a plugin checkout}/harness-checks.sh"'
hv_pin='python3 "${GATE_SDD_PLUGIN_ROOT:?is unset; start a new Claude Code session}/assets/check-locks.py" --update'
c2=ok; for f in skills/init/references/ci-and-checks.md README.md README.ja.md; do grep -qF "$hv_run" "$ROOT/$f" || c2="no(runner in $f)"; done
c3=ok; for f in skills/init/references/reviewer-and-templates.md skills/contract/SKILL.md README.md README.ja.md; do grep -qF "$hv_pin" "$ROOT/$f" || c3="no(re-pin in $f)"; done
# The form does what it says: unset, the shell names the remedy and runs nothing; set, it runs.
# Under every shell present, because CI's sh is dash, which accepted the apostrophe bash refuses.
c4=ok
for hv_sh in sh bash dash zsh; do
  command -v "$hv_sh" >/dev/null 2>&1 || continue
  hv_err=$( (unset GATE_SDD_HOOKS; "$hv_sh" -c "$hv_run") 2>&1 >/dev/null ); hv_rc=$?
  case "$hv_rc:$hv_err" in
    0:*) c4="no($hv_sh exit 0: $hv_err)" ;;
    *:*"GATE_SDD_HOOKS: set it to the hooks/ of a plugin checkout"*) ;;
    *) c4="no($hv_sh $hv_rc $hv_err)" ;;
  esac
done
mkdir -p "$TMP/hv-hooks"; printf 'echo stub-runner-ran\n' > "$TMP/hv-hooks/harness-checks.sh"
case "$(GATE_SDD_HOOKS="$TMP/hv-hooks" sh -c "$hv_run" 2>&1)" in stub-runner-ran) c5=ok ;; *) c5=no ;; esac
[ "$c1$c2$c3$c4$c5" = "okokokokok" ] \
  && report "a pasted command names its remedy when the gate-sdd variable it reads is unset" ok \
  || report "a pasted command names its remedy when the gate-sdd variable it reads is unset" no "no-bare-form=$c1 runner-form=$c2 repin-form=$c3 unset-names-remedy=$c4 set-runs=$c5"

# 417. #343 C2 — the shipped-texts table names every text each copied file has had on main.
#      A re-run of `init` tells a text the plugin shipped from the project's edit by this table, so
#      a copied file whose current text is missing from it would read as the project's edit on
#      every install, and one whose old text is missing would be overwritten without a question.
#      The builder walks the first-parent chain of the merge-base of HEAD and origin/main, plus the
#      working tree, so a branch's own intermediate commits are never in it and the table is the
#      same at a branch's tip and at its merge.
st_build() { ( cd "$1" && python3 "$ROOT/scripts/build-shipped-texts.py" ${2+"$2"} >"$TMP/stout" 2>"$TMP/sterr"; echo "exit=$?" ) }
st_repo() { # st_repo <dir> — a plugin-shaped repo with one copied file, a contract and a template, on main
  _s="$1"; mkdir -p "$_s/hooks/templates" "$_s/reviewers/_shared" "$_s/assets"
  printf 'echo a1\n' > "$_s/hooks/a.sh"; printf 'contract 1\n' > "$_s/reviewers/_shared/reviewer-contract.md"
  printf '{"t": 1}\n' > "$_s/hooks/templates/antigravity.hooks.json"
  ( cd "$_s" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -qm one ) >/dev/null 2>&1
  _first=$(git -C "$_s" rev-parse HEAD)
  printf '{"format": 1, "copy_set": {".agents/hooks/a.sh": "hooks/a.sh"}, "contract": {"source": "reviewers/_shared/reviewer-contract.md", "copies": [".agents/agents/_shared/reviewer-contract.md"]}, "aliases": {}, "legacy_guards": {}, "templates_from": "%s"}\n' "$_first" > "$_s/assets/shipped-texts.json"
  ( cd "$_s" && git add -A && git -c user.email=t@t -c user.name=t commit -qm seed && git update-ref refs/remotes/origin/main HEAD ) >/dev/null 2>&1
}
st_commit() { ( cd "$1" && git add -A && git -c user.email=t@t -c user.name=t commit -qm "$2" ) >/dev/null 2>&1; }

# This repository's own table is current, and every current text is in it.
if [ -f "$ROOT/scripts/build-shipped-texts.py" ]; then
  out=$(st_build "$ROOT" --check)
  case "$out:$(cat "$TMP/stout")" in
    exit=0:*"history check skipped"*) c1=ok; note_skip "shipped-texts history check on this repository" "$(grep 'skipped' "$TMP/stout" | head -1)" ;;
    exit=0:*) c1=ok ;;
    *) c1="no($out $(cat "$TMP/stout" "$TMP/sterr"))" ;;
  esac
  c2=$(cd "$ROOT" && python3 - <<'EOF'
import hashlib, json
t = json.load(open("assets/shipped-texts.json"))
srcs = sorted(set(t["copy_set"].values()) | {t["contract"]["source"]} | set(t["legacy_guards"].values()))
h = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
miss = [p for p in srcs if h(p) not in t["texts"].get(p, [])]
if h("hooks/templates/antigravity.hooks.json") not in t["templates"]: miss.append("template")
if len(t["copy_set"]) != 11: miss.append("copy_set has %d files, not 11" % len(t["copy_set"]))
print("ok" if not miss else "no(%s)" % miss)
EOF
)
else
  c1="no(scripts/build-shipped-texts.py is missing)"; c2="no(no table)"
fi

# A branch that changes the copied file twice: the table built at its tip holds main's text and
# the tip's, never the intermediate one, and the same table passes at a merge of the branch.
p="$TMP/st-branch"; fixture_at st_repo "$p"
( cd "$p" && git checkout -qb 9-feature ) >/dev/null 2>&1
printf 'echo a2\n' > "$p/hooks/a.sh"; st_commit "$p" two
printf 'echo a3\n' > "$p/hooks/a.sh"; st_commit "$p" three
out=$(st_build "$p"); st_commit "$p" table
c3=$(cd "$p" && python3 -c '
import hashlib, json
t = json.load(open("assets/shipped-texts.json"))["texts"]["hooks/a.sh"]
h = lambda b: hashlib.sha256(b).hexdigest()
want = {h(b"echo a1\n"), h(b"echo a3\n")}
print("ok" if set(t) == want else "no(%s)" % t)')
out=$(st_build "$p" --check); case "$out" in exit=0) c4=ok ;; *) c4="no(tip: $out $(cat "$TMP/stout" "$TMP/sterr"))" ;; esac
( cd "$p" && git checkout -q main && git -c user.email=t@t -c user.name=t merge -q --no-ff -m merge 9-feature ) >/dev/null 2>&1
out=$(st_build "$p" --check); case "$out" in exit=0) c5=ok ;; *) c5="no(merge: $out $(cat "$TMP/stout" "$TMP/sterr"))" ;; esac

# A change to a copied file without a rebuild fails, naming the file and the remedy.
printf 'echo a4\n' > "$p/hooks/a.sh"
out=$(st_build "$p" --check)
case "$out:$(cat "$TMP/stout" "$TMP/sterr")" in exit=1:*"hooks/a.sh"*"build-shipped-texts.py"*) c6=ok ;; *) c6="no($out $(cat "$TMP/stout" "$TMP/sterr"))" ;; esac
# A table holding a text neither the history nor the tree has fails too.
git -C "$p" checkout -q -- hooks/a.sh
python3 - "$p/assets/shipped-texts.json" <<'EOF'
import json, sys
t = json.load(open(sys.argv[1])); t["texts"]["hooks/a.sh"].append("0" * 64); json.dump(t, open(sys.argv[1], "w"))
EOF
out=$(st_build "$p" --check); case "$out" in exit=1) c7=ok ;; *) c7="no(extra text passed: $out)" ;; esac
git -C "$p" checkout -q -- assets/shipped-texts.json

# With no origin/main the history half cannot run: a named skip, never a silent pass, and the
# current-text half still runs.
git -C "$p" update-ref -d refs/remotes/origin/main
out=$(st_build "$p" --check)
case "$out:$(cat "$TMP/stout")" in exit=0:*"history check skipped"*"origin/main"*) c8=ok ;; *) c8="no($out $(cat "$TMP/stout" "$TMP/sterr"))" ;; esac
printf 'echo a5\n' > "$p/hooks/a.sh"
out=$(st_build "$p" --check); case "$out" in exit=1) c9=ok ;; *) c9="no(no ref, stale current passed: $out)" ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9" = "okokokokokokokokok" ] \
  && report "the shipped-texts table names every text each copied file has had on main" ok \
  || report "the shipped-texts table names every text each copied file has had on main" no \
     "repo=$c1 current-texts=$c2 branch-texts=$c3 tip=$c4 merge=$c5 stale=$c6 extra=$c7 no-ref-skip=$c8 no-ref-current=$c9"

# 418. #343 AC1, AC3, AC4, AC5, AC7, AC8, AC10 — a re-run classifies each copy, judges the set
#      whole, and writes only what the answers allow. The fixture is an Antigravity install as
#      init wrote it at gate-sdd--v0.36.0, built from that tag's own texts: five gates in
#      .agents/hooks/, the five guards in scripts/, the contract in .agents/agents/_shared/, and a
#      hooks file already in the current shape, so the copies can be written (T3 is the hooks file).
UP="$ROOT/assets/upgrade-install.py"
run_up() { _d="$1"; shift; ( cd "$_d" && python3 "$UP" "$@" >"$TMP/upout" 2>"$TMP/uperr"; echo "exit=$?" ) }
up_render() { # up_render <out> <fast check> — the current template, substituted in its parsed structure
  python3 - "$ROOT/hooks/templates/antigravity.hooks.json" "$1" "$2" <<'EOF'
import json, sys
def walk(v):
    if isinstance(v, dict): return {k: walk(x) for k, x in v.items()}
    if isinstance(v, list): return [walk(x) for x in v]
    if isinstance(v, str): return v.replace("{{HOOKS_DIR}}", ".agents/hooks").replace("{{FAST_CHECK}}", sys.argv[3])
    return v
open(sys.argv[2], "w").write(json.dumps(walk(json.load(open(sys.argv[1]))), indent=2) + "\n")
EOF
}
up_v036() { # up_v036 <dir> — init's Antigravity install at v0.36.0
  _u="$1"; mkdir -p "$_u/.agents/hooks" "$_u/scripts" "$_u/.agents/agents/_shared"
  for _n in gate-lib quality-gate review-gate steering-digest steering-digest-antigravity; do
    git -C "$ROOT" show "gate-sdd--v0.36.0:hooks/$_n.sh" > "$_u/.agents/hooks/$_n.sh"; chmod 755 "$_u/.agents/hooks/$_n.sh"
  done
  for _n in check-steering-anchors.sh check-locks.py check-document-set.py check-document-cascade.py check-unreviewed-work.sh; do
    git -C "$ROOT" show "gate-sdd--v0.36.0:assets/$_n" > "$_u/scripts/$_n"
  done
  git -C "$ROOT" show "gate-sdd--v0.36.0:reviewers/_shared/reviewer-contract.md" > "$_u/.agents/agents/_shared/reviewer-contract.md"
  up_render "$_u/.agents/hooks.json" true
  ( cd "$_u" && git init -q -b main && git add -A && git -c user.email=t@t -c user.name=t commit -qm install ) >/dev/null 2>&1
}
up_tree() { ( cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | xargs shasum -a 256 ) }

if ! git -C "$ROOT" rev-parse -q --verify 'gate-sdd--v0.36.0^{commit}' >/dev/null; then
  note_skip "a re-run classifies each copy and writes only what the answers allow" "no gate-sdd--v0.36.0 tag in this clone"
else
  # The report: shipped, missing, current and the guards, and nothing written.
  p="$TMP/up-report"; up_v036 "$p"; before=$(up_tree "$p")
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  c1=ok
  case "$out" in exit=3) ;; *) c1="no(exit: $out $(cat "$TMP/uperr"))" ;; esac
  for want in "shipped  .agents/hooks/quality-gate.sh" "missing  .agents/hooks/harness-checks.sh" "missing  .agents/hooks/check-locks.py" \
              "current  .agents/hooks/steering-digest-antigravity.sh" "shipped  .agents/agents/_shared/reviewer-contract.md" \
              "guard    scripts/check-locks.py: shipped" "current  .agents/hooks.json"; do
    case "$o" in *"$want"*) ;; *) c1="no(report lacks '$want': $o)" ;; esac
  done
  [ "$(up_tree "$p")" = "$before" ] || c1="no(the report wrote a file)"

  # --write: shipped replaced, missing added, guards untouched, then a second run changes nothing.
  # Written, it still exits 3: the scripts/ guards are left for #340's migration, and they are
  # the only questions it leaves.
  out=$(run_up "$p" --project . --write); o=$(cat "$TMP/upout")
  c2=ok
  case "$out" in exit=3) ;; *) c2="no(write: $out $o $(cat "$TMP/uperr"))" ;; esac
  printf '%s\n' "$o" | grep '^  question' | grep -qv 'pre-0.41.0 guard' && c2="no(a question beyond the guards: $o)"
  cmp -s "$p/.agents/hooks/quality-gate.sh" "$ROOT/hooks/quality-gate.sh" || c2="no(quality gate not replaced)"
  cmp -s "$p/.agents/hooks/harness-checks.sh" "$ROOT/hooks/harness-checks.sh" || c2="no(runner not added)"
  cmp -s "$p/.agents/agents/_shared/reviewer-contract.md" "$ROOT/reviewers/_shared/reviewer-contract.md" || c2="no(contract not replaced)"
  [ "$(git -C "$ROOT" show gate-sdd--v0.36.0:assets/check-locks.py | shasum -a 256)" = "$(shasum -a 256 < "$p/scripts/check-locks.py")" ] || c2="no(a guard in scripts/ was written)"
  # The guards #340's migration removes still count: an install holding them is not current, so
  # a batch names it as behind. Once they are gone, a second run changes nothing.
  mid=$(up_tree "$p"); out=$(run_up "$p" --project .)
  case "$out:$(cat "$TMP/upout")" in exit=3:*"scripts/check-locks.py is a pre-0.41.0 guard"*"#340"*) c3=ok ;; *) c3="no(guards left: $out $(cat "$TMP/upout"))" ;; esac
  [ "$(up_tree "$p")" = "$mid" ] || c3="no(the guard report wrote)"
  rm "$p"/scripts/check-*; mid=$(up_tree "$p"); out=$(run_up "$p" --project .)
  case "$out:$(cat "$TMP/upout")" in exit=0:*"nothing to upgrade"*) ;; *) c3="no(second run: $out $(cat "$TMP/upout"))" ;; esac
  [ "$(up_tree "$p")" = "$mid" ] || c3="no(the second run wrote)"
  # Modes: an existing copy keeps its own, a missing one takes the source's.
  [ -x "$p/.agents/hooks/quality-gate.sh" ] && [ -x "$p/.agents/hooks/check-locks.py" ] && c4=ok || c4="no(modes: $(ls -l "$p/.agents/hooks" | tr '\n' ' '))"

  # An edited gate: shown with its diff, kept without --replace, and the set reported mixed.
  p="$TMP/up-edited"; up_v036 "$p"; printf '# our local note\n' >> "$p/.agents/hooks/review-gate.sh"; cp "$p/.agents/hooks/review-gate.sh" "$TMP/up-mine"
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  case "$out:$o" in exit=3:*"edited   .agents/hooks/review-gate.sh"*"+++ .agents/hooks/review-gate.sh (plugin)"*"-# our local note"*) c5=ok ;; *) c5="no($out $o)" ;; esac
  out=$(run_up "$p" --project . --write); o=$(cat "$TMP/upout")
  case "$out:$o" in exit=3:*"1 edit(s) kept, set mixed"*) c6=ok ;; *) c6="no($out $o $(cat "$TMP/uperr"))" ;; esac
  cmp -s "$p/.agents/hooks/review-gate.sh" "$TMP/up-mine" || c6="no(the edit was overwritten)"
  out=$(run_up "$p" --project . --write --replace .agents/hooks/review-gate.sh)
  case "$out" in exit=3) cmp -s "$p/.agents/hooks/review-gate.sh" "$ROOT/hooks/review-gate.sh" && c7=ok || c7="no(not replaced)" ;; *) c7="no($out $(cat "$TMP/upout"))" ;; esac

  # A kept edited quality gate that predates the runner names the checks it would stop running.
  p="$TMP/up-kept-qg"; up_v036 "$p"; printf '# ours\n' >> "$p/.agents/hooks/quality-gate.sh"
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  case "$o" in *"does not run harness-checks.sh"*"check-steering-anchors.sh, check-locks.py, check-document-set.py, check-document-cascade.py"*"- Validators:"*) c8=ok ;; *) c8="no($o)" ;; esac
  # A gate that names the runner only in comments does not run it either.
  sed 's/^\(.*harness-checks\.sh.*\)$/# \1/' "$ROOT/hooks/quality-gate.sh" > "$p/.agents/hooks/quality-gate.sh"
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  case "$o" in *"does not run harness-checks.sh"*) ;; *) c8="no(comment-only runner cleared the question: $o)" ;; esac

  # A symlinked copy is a question, and nothing is written through it.
  p="$TMP/up-link"; up_v036 "$p"; cp "$p/.agents/hooks/gate-lib.sh" "$TMP/up-elsewhere.sh"
  rm "$p/.agents/hooks/gate-lib.sh"; ln -s "$TMP/up-elsewhere.sh" "$p/.agents/hooks/gate-lib.sh"; before=$(shasum -a 256 < "$TMP/up-elsewhere.sh")
  out=$(run_up "$p" --project . --write); o=$(cat "$TMP/upout")
  case "$o" in *"gate-lib.sh is a symlink to $TMP/up-elsewhere.sh"*) c9=ok ;; *) c9="no($out $o)" ;; esac
  [ "$(shasum -a 256 < "$TMP/up-elsewhere.sh")" = "$before" ] && [ -L "$p/.agents/hooks/gate-lib.sh" ] || c9="no(written through the link)"

  # So is a symlink anywhere on a contract copy's path: .agents/agents/_shared here.
  p="$TMP/up-shared-link"; up_v036 "$p"; mv "$p/.agents/agents/_shared" "$TMP/up-shared-real"; ln -s "$TMP/up-shared-real" "$p/.agents/agents/_shared"
  before=$(shasum -a 256 < "$TMP/up-shared-real/reviewer-contract.md")
  out=$(run_up "$p" --project . --write); o=$(cat "$TMP/upout")
  case "$o" in *".agents/agents/_shared is a symlink to $TMP/up-shared-real"*) ;; *) c9="no(_shared link: $out $o)" ;; esac
  [ "$(shasum -a 256 < "$TMP/up-shared-real/reviewer-contract.md")" = "$before" ] || c9="no(written through the _shared link)"

  # A symlinked .agents/ is a question too: everything under it would be written through the link.
  p="$TMP/up-agents-link"; up_v036 "$p"; mv "$p/.agents" "$TMP/up-agents-real"; ln -s "$TMP/up-agents-real" "$p/.agents"
  before=$( cd "$TMP/up-agents-real" && find . -type f | LC_ALL=C sort | xargs shasum -a 256 )
  out=$(run_up "$p" --project . --write --hooks-json); o=$(cat "$TMP/upout")
  case "$o" in *".agents is a symlink to $TMP/up-agents-real"*) ;; *) c9="no(.agents link: $out $o)" ;; esac
  [ "$( cd "$TMP/up-agents-real" && find . -type f | LC_ALL=C sort | xargs shasum -a 256 )" = "$before" ] || c9="no(written through the .agents link)"

  # An unreadable copy is a refusal, never a class.
  p="$TMP/up-unread"; up_v036 "$p"; chmod 000 "$p/.agents/hooks/review-gate.sh"
  if [ -r "$p/.agents/hooks/review-gate.sh" ]; then
    note_skip "upgrade/unreadable-copy" "permissions not enforced here (running as root?)"; c10=ok
  else
    out=$(run_up "$p" --project .); case "$out:$(cat "$TMP/uperr")" in exit=1:*"review-gate.sh cannot be read"*) c10=ok ;; *) c10="no($out $(cat "$TMP/uperr"))" ;; esac
  fi
  chmod 644 "$p/.agents/hooks/review-gate.sh"

  # A directory that refuses writes is found before anything is written.
  p="$TMP/up-partial"; up_v036 "$p"; chmod 555 "$p/.agents/agents/_shared"
  # In a subshell: a failed redirection on the special built-in `:` ends dash, CI's sh, outright.
  if ( : > "$p/.agents/agents/_shared/probe" ) 2>/dev/null; then
    note_skip "upgrade/partial-write" "permissions not enforced here (running as root?)"; c11=ok; rm -f "$p/.agents/agents/_shared/probe"
  else
    before=$(up_tree "$p"); out=$(run_up "$p" --project . --write); e=$(cat "$TMP/uperr")
    case "$out:$e" in exit=1:*".agents/agents/_shared"*"cannot be written"*"nothing was written"*) c11=ok ;; *) c11="no($out $e)" ;; esac
    [ "$(up_tree "$p")" = "$before" ] || c11="no(a file was written before the refusal)"
  fi
  chmod 755 "$p/.agents/agents/_shared"

  # A Claude Code-only project: its contract line only, and nothing created under .agents/.
  p="$TMP/up-cc"; mkdir -p "$p/.claude/agents/_shared"; git -C "$ROOT" show "gate-sdd--v0.36.0:reviewers/_shared/reviewer-contract.md" > "$p/.claude/agents/_shared/reviewer-contract.md"
  ( cd "$p" && git init -q -b main ) >/dev/null 2>&1
  out=$(run_up "$p" --project . --write); o=$(cat "$TMP/upout")
  case "$out" in exit=0) ;; *) c12="no($out $o $(cat "$TMP/uperr"))" ;; esac
  [ -e "$p/.agents" ] && c12="no(.agents/ created on a Claude Code project)" || c12=${c12:-ok}
  cmp -s "$p/.claude/agents/_shared/reviewer-contract.md" "$ROOT/reviewers/_shared/reviewer-contract.md" || c12="no(contract not refreshed)"

  # No install: exit 4, never a pass; --install makes one, and it is then current.
  p="$TMP/up-none"; mkdir -p "$p"; ( cd "$p" && git init -q -b main ) >/dev/null 2>&1
  out=$(run_up "$p" --project .); case "$out:$(cat "$TMP/upout")" in exit=4:*"no install"*) c13=ok ;; *) c13="no($out $(cat "$TMP/upout"))" ;; esac
  out=$(run_up "$p" --project . --install --fast-check 'ruff check . && echo "ok"' --write)
  case "$out" in exit=0) ;; *) c13="no(install: $out $(cat "$TMP/upout" "$TMP/uperr"))" ;; esac
  out=$(run_up "$p" --project .); case "$out:$(cat "$TMP/upout")" in exit=0:*"nothing to upgrade"*) ;; *) c13="no(after install: $out $(cat "$TMP/upout"))" ;; esac
  grep -qF 'ruff check . && echo \"ok\"' "$p/.agents/hooks.json" || c13="no(fast check not escaped into the file)"

  # Outside a repository, and inside the plugin's own tree: refusals.
  mkdir -p "$TMP/up-norepo"
  out=$( cd "$TMP/up-norepo" && GIT_CEILING_DIRECTORIES="$TMP" python3 "$UP" --project . 2>"$TMP/uperr" >/dev/null; echo "exit=$?" )
  case "$out:$(cat "$TMP/uperr")" in exit=1:*"not inside a git repository"*) c14=ok ;; *) c14="no($out $(cat "$TMP/uperr"))" ;; esac
  out=$(run_up "$ROOT" --project .); case "$out:$(cat "$TMP/uperr")" in exit=1:*"plugin's own tree"*) ;; *) c14="no(plugin tree: $out $(cat "$TMP/uperr"))" ;; esac

  # A stale table in the plugin is refused before any project is read.
  sp="$TMP/up-plugin"; mkdir -p "$sp"; cp -R "$ROOT/assets" "$ROOT/hooks" "$ROOT/reviewers" "$sp/"
  printf '# drift\n' >> "$sp/hooks/gate-lib.sh"
  out=$( cd "$TMP/up-report" && python3 "$sp/assets/upgrade-install.py" --project . 2>"$TMP/uperr" >/dev/null; echo "exit=$?" )
  case "$out:$(cat "$TMP/uperr")" in exit=1:*"table is stale: hooks/gate-lib.sh"*) c15=ok ;; *) c15="no($out $(cat "$TMP/uperr"))" ;; esac
  # The template is one of the plugin's own sources too.
  cp "$ROOT/hooks/gate-lib.sh" "$sp/hooks/gate-lib.sh"; printf ' \n' >> "$sp/hooks/templates/antigravity.hooks.json"
  out=$( cd "$TMP/up-report" && python3 "$sp/assets/upgrade-install.py" --project . 2>"$TMP/uperr" >/dev/null; echo "exit=$?" )
  case "$out:$(cat "$TMP/uperr")" in exit=1:*"table is stale: hooks/templates/antigravity.hooks.json"*) ;; *) c15="no(stale template: $out $(cat "$TMP/uperr"))" ;; esac

  # A batch: one current, one behind, one refused — named, the worst code, and nothing written.
  pa="$TMP/up-report"; pb="$TMP/up-b"; up_v036 "$pb"; before=$(up_tree "$pb")
  out=$( cd "$TMP" && python3 "$UP" --project "$pa" --project "$pb" --project "$TMP/up-norepo" >"$TMP/upout" 2>"$TMP/uperr"; echo "exit=$?" )
  case "$out:$(cat "$TMP/upout")" in exit=1:*"behind: $pb; refused: $TMP/up-norepo"*) c16=ok ;; *) c16="no($out $(tail -2 "$TMP/upout") $(cat "$TMP/uperr"))" ;; esac
  [ "$(up_tree "$pb")" = "$before" ] || c16="no(the batch wrote)"
  out=$( cd "$TMP" && python3 "$UP" --project "$pa" --project "$pb" --write >/dev/null 2>"$TMP/uperr"; echo "exit=$?" )
  case "$out:$(cat "$TMP/uperr")" in exit=1:*"--write takes exactly one --project"*) ;; *) c16="no(batch write: $out $(cat "$TMP/uperr"))" ;; esac

  # A contract copy where init put it up to v0.10.0, `.agents/_shared/`, is classified too: found
  # on a real install of that era, whose re-run would otherwise have left it stale.
  p="$TMP/up-oldcontract"; up_v036 "$p"; mkdir -p "$p/.agents/_shared"
  git -C "$ROOT" show "gate-sdd--v0.10.0:agents/_shared/reviewer-contract.md" > "$p/.agents/_shared/reviewer-contract.md"
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  case "$o" in *"shipped  .agents/_shared/reviewer-contract.md"*) c17=ok ;; *) c17="no($o)" ;; esac
  out=$(run_up "$p" --project . --write)
  cmp -s "$p/.agents/_shared/reviewer-contract.md" "$ROOT/reviewers/_shared/reviewer-contract.md" || c17="no(old-path contract not replaced: $out)"

  # An edited guard is shown with its diff, so the migration's question shows the edit it asks about.
  p="$TMP/up-guard-edit"; up_v036 "$p"; printf '# our guard tweak\n' >> "$p/scripts/check-locks.py"
  out=$(run_up "$p" --project .); o=$(cat "$TMP/upout")
  case "$o" in *"guard    scripts/check-locks.py: edited"*"-# our guard tweak"*) c18=ok ;; *) c18="no($o)" ;; esac

  # A write that fails part way, after the pre-check passed, exits 1 and names what it already
  # wrote: the state T6's sandbox produced, where the check passes and the temporary file is
  # refused. Here the rename onto the contract copy is refused, so the copies are written first.
  p="$TMP/up-partway"; up_v036 "$p"
  out=$( cd "$p" && python3 - "$UP" >"$TMP/upout" 2>"$TMP/uperr" <<'EOF'
import os, runpy, sys
real = os.replace
def refuse_the_contract(src, dst, *a, **k):
    if str(dst).endswith("_shared/reviewer-contract.md"):
        raise PermissionError(1, "Operation not permitted", str(dst))
    return real(src, dst, *a, **k)
os.replace = refuse_the_contract
script = sys.argv[1]
sys.argv = [script, "--project", ".", "--write"]
runpy.run_path(script, run_name="__main__")
EOF
  echo "exit=$?" )
  e=$(cat "$TMP/uperr")
  case "$out:$e" in exit=1:*"write failed at .agents/agents/_shared/reviewer-contract.md"*"Already written: .agents/hooks/"*) c19=ok ;; *) c19="no($out $e)" ;; esac
  ls -a "$p/.agents/agents/_shared" | grep -q '^\.reviewer-contract' && c19="no(a temporary file was left behind)"

  r="$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14$c15$c16$c17$c18$c19"
  [ "$r" = "okokokokokokokokokokokokokokokokokokok" ] \
    && report "a re-run classifies each copy, judges the set whole, and writes only what the answers allow" ok \
    || report "a re-run classifies each copy, judges the set whole, and writes only what the answers allow" no \
       "report=$c1 write=$c2 again=$c3 modes=$c4 edited=$c5 kept=$c6 replace=$c7 kept-qg=$c8 symlink=$c9 unreadable=$c10 partial=$c11 claude-code=$c12 install=$c13 refusals=$c14 stale-table=$c15 batch=$c16 old-contract=$c17 edited-guard=$c18 part-way=$c19"
fi

# 419. #343 AC2, AC4, AC6, AC7 — the hooks file is re-rendered from the template that wrote it,
#      identified by its whole structure, keeping what the project chose and asking about what it
#      cannot place. The gate commands are byte-identical from v0.21.0 to v0.37.0, so a matcher
#      on the gate commands alone took every v0.33.0 to v0.36.0 render for v0.37.0, kept its old
#      fast check verbatim in `gate-sdd` and left the new group with nothing (the spec's HIGH).
#      The fixtures are the six templates the table ships, rendered, so the case needs no git.
hj_out=$(TMP="$TMP" ROOT="$ROOT" python3 - <<'EOF'
import json, os, pathlib, shutil, subprocess
ROOT = pathlib.Path(os.environ["ROOT"]); TMP = pathlib.Path(os.environ["TMP"])
UP = ROOT / "assets" / "upgrade-install.py"
table = json.loads((ROOT / "assets" / "shipped-texts.json").read_text())
def shape(text):
    o = json.loads(text); g = o["gate-sdd"]; q = g["Stop"][0]["command"]
    if "GATE_SDD_HARNESS" in q: return "v0.38"
    if "gate-sdd-fast-check" in o: return "v0.37"
    if "PreInvocation" in g: return "v0.33" if g["Stop"][0]["timeout"] == 600 else "v0.21"
    return "cd-only" if "rev-parse" in q else "v0.2.3"
T = {shape(v): (k, v) for k, v in table["templates"].items()}
def render(name, fast):
    def walk(v):
        if isinstance(v, dict): return {k: walk(x) for k, x in v.items()}
        if isinstance(v, list): return [walk(x) for x in v]
        if isinstance(v, str): return v.replace("{{HOOKS_DIR}}", ".agents/hooks").replace("{{FAST_CHECK}}", fast)
        return v
    return walk(json.loads(T[name][1]))
n = [0]
def project(obj, text=None):
    n[0] += 1; d = TMP / f"hj-{n[0]}"; (d / ".agents" / "hooks").mkdir(parents=True)
    for rel, src in table["copy_set"].items():
        shutil.copy2(ROOT / src, d / rel)
    (d / ".agents" / "hooks.json").write_text(text if text is not None else json.dumps(obj, indent=2) + "\n")
    subprocess.run(["git", "init", "-q", "-b", "main", str(d)], check=True)
    return d
def run(d, *a):
    r = subprocess.run(["python3", str(UP), "--project", str(d), *a], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr
def hooks(d): return json.loads((d / ".agents" / "hooks.json").read_text())
def switches_ok(d):
    r = subprocess.run(["sh", "-c", '. "$1/hooks/gate-lib.sh"; gate_hook_switches "$2"', "sh", str(ROOT), str(d / ".agents/hooks.json")], capture_output=True, text=True)
    return r.returncode == 0 and "{{" not in (d / ".agents/hooks.json").read_text()
res = {}
def check(name, cond, why=""):
    res[name] = "ok" if cond else f"no({why})"
# Each template keyed once: two sharing a key would leave "each identifies itself" testing five.
check("distinct", len(T) == len(table["templates"]) == 6, f"shape() keyed {len(T)} of {len(table['templates'])}")
FAST_ENV = "cd \"$(git rev-parse --show-toplevel 2>/dev/null || pwd)\" && ( {} ) 1>&2; echo '{{}}'"

# Each of the six templates, rendered, identifies itself.
bad = []
for name, (k, _t) in T.items():
    d = project(render(name, "ruff check ."))
    rc, out = run(d)
    want = "current  .agents/hooks.json" if name == "v0.38" else f"written by the template {k[:12]}"
    if want not in out: bad.append(f"{name}: {out[-300:]}")
check("identify", not bad, "; ".join(bad))

# A v0.33-v0.36 render: the fast check holding & and a quote, kept and escaped, its .* becoming
# the write-tool list, no PostToolUse left in gate-sdd, the marker and the timeouts the template's.
fast = "ruff check . && echo \"it's\""
d = project(render("v0.33", fast)); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
cur = render("v0.38", fast)
check("v036", rc == 0 and h == cur and "PostToolUse" not in h["gate-sdd"] and switches_ok(d), f"{rc} {out[-400:]}")

# A project matcher on a v0.38 render is kept; so are a project group and a project Stop entry
# placed before the gates; so is the fast-check group's enabled false.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"][0]["matcher"] = "write_file"
o["gate-sdd-fast-check"]["enabled"] = False
o["my-hooks"] = {"enabled": True, "Stop": [{"type": "command", "command": "echo mine", "timeout": 5}]}
o["gate-sdd"]["Stop"].insert(0, {"type": "command", "command": "echo first", "timeout": 5})
d = project(o); rc, out = run(d)
check("kept-current", rc == 0 and "nothing to upgrade" in out, f"{rc} {out[-300:]}")
o2 = render("v0.37", "true"); o2["gate-sdd-fast-check"]["PostToolUse"][0]["matcher"] = "write_file"
o2["gate-sdd-fast-check"]["enabled"] = False; o2["my-hooks"] = o["my-hooks"]; o2["gate-sdd"]["Stop"].insert(0, o["gate-sdd"]["Stop"][0])
d = project(o2); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
check("kept", rc == 0 and h == o and switches_ok(d), f"{rc} {out[-300:]} {json.dumps(h)[:300]}")

# A one-group enabled false switched the gates and the fast check off together: unplaced, not
# written, then written through --fast-check-enabled with the gates on and the fast check off.
o = render("v0.33", "true"); o["gate-sdd"]["enabled"] = False
d = project(o); before = (d / ".agents/hooks.json").read_text()
rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "off together" in out and (d / ".agents/hooks.json").read_text() == before
rc, out = run(d, "--write", "--hooks-json", "--fast-check-enabled", "false"); h = hooks(d)
check("one-group-off", ok1 and rc == 0 and h["gate-sdd"]["enabled"] is True and h["gate-sdd-fast-check"]["enabled"] is False and switches_ok(d), f"{ok1} {rc} {out[-300:]}")
# A later gate-sdd enabled false: unplaced, and the proposal turns the gates on.
o = render("v0.38", "true"); o["gate-sdd"]["enabled"] = False
d = project(o); rc, out = run(d)
ok1 = rc == 3 and "gate-sdd group is switched off" in out
rc, out = run(d, "--write", "--hooks-json")
check("later-off", ok1 and rc == 0 and hooks(d)["gate-sdd"]["enabled"] is True and switches_ok(d), f"{ok1} {rc} {out[-300:]}")

# An edited gate command is asked about, and written only with --replace .agents/hooks.json.
o = render("v0.38", "true"); o["gate-sdd"]["Stop"][0]["command"] = o["gate-sdd"]["Stop"][0]["command"].replace("GATE_SDD_HARNESS=", "MY=1 GATE_SDD_HARNESS=")
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "edited gate entry" in out and hooks(d) == o
rc, out = run(d, "--write", "--hooks-json", "--replace", ".agents/hooks.json")
check("edited-gate", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# A fast check outside the envelope cannot be captured: unplaced, then written through --fast-check.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"][0]["hooks"][0]["command"] = "my-own-check"
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "fast check does not fit" in out and FAST_ENV.format("my-own-check") in out
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "my-own-check")
check("fast-uncaptured", ok1 and rc == 0 and hooks(d) == render("v0.38", "my-own-check"), f"{ok1} {rc} {out[-300:]}")

# A deleted template entry is unplaced; accepting the proposal restores it. (Deleting v0.33's
# PreInvocation would not do: that file is also the cd-only template with raised timeouts.)
o = render("v0.38", "true"); del o["gate-sdd-fast-check"]
d = project(o); rc, out = run(d)
ok1 = rc == 3 and "deleted" in out
rc, out = run(d, "--write", "--hooks-json")
check("deleted", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# An empty capture becomes true, and the report says so.
d = project(render("v0.33", "")); rc, out = run(d)
ok1 = "rendered as `true`" in out
rc, out = run(d, "--write", "--hooks-json")
check("empty", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# A v0.2.0 render, whose quality gate is the validator commands inlined, fits no template; a file
# that is not JSON is unplaced too. Both are written only once --fast-check answers.
o = {"gate-sdd": {"enabled": True, "PostToolUse": [{"matcher": ".*", "hooks": [{"type": "command", "command": "true", "timeout": 60}]}],
     "Stop": [{"type": "command", "command": "ruff check . && pytest", "timeout": 180}, {"type": "command", "command": "sh .agents/hooks/review-gate.sh", "timeout": 30}]}}
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "fits no template" in out and hooks(d) == o
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "true")
ok2 = rc == 0 and hooks(d) == render("v0.38", "true")
d = project(None, text="{ not json\n"); rc, out = run(d, "--write", "--hooks-json")
ok3 = rc == 3 and "is not JSON" in out
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "true")
check("nofit-nonjson", ok1 and ok2 and ok3 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {ok2} {ok3} {rc} {out[-300:]}")

# Copies pending and the hooks proposal not accepted: nothing is written.
d = project(render("v0.33", "true")); (d / ".agents/hooks/harness-checks.sh").unlink()
rc, out = run(d, "--write")
check("declined", rc == 3 and not (d / ".agents/hooks/harness-checks.sh").exists() and "nothing written" in out, f"{rc} {out[-300:]}")

# Another whitespace and key order is current, and nothing is written.
o = render("v0.38", "true"); o = {k: dict(reversed(list(v.items()))) for k, v in reversed(list(o.items()))}
d = project(None, text=json.dumps(o, indent=4)); before = (d / ".agents/hooks.json").read_text()
rc, out = run(d, "--write")
check("whitespace", rc == 0 and (d / ".agents/hooks.json").read_text() == before, f"{rc} {out[-300:]}")
# A fast check that holds braces of its own is the project's, not a placeholder left behind.
d = project(render("v0.33", "jq '{{.a}}' x.json")); rc, out = run(d, "--write", "--hooks-json")
check("braces", rc == 0 and hooks(d) == render("v0.38", "jq '{{.a}}' x.json"), f"{rc} {out[-300:]}")
# An entry that is not an object would invalidate Antigravity's whole hooks file if carried into
# the proposal, and it crashed the reader before: it is a refusal naming the file, and a batch
# carries on to the next project.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"].append("x")
d = project(o); d2 = project(render("v0.33", "true"))
r = subprocess.run(["python3", str(UP), "--project", str(d), "--project", str(d2)], capture_output=True, text=True)
out = r.stdout + r.stderr
check("malformed", r.returncode == 1 and "is not an object" in out and "Traceback" not in out and f"behind: {d2}" in out, f"{r.returncode} {out[-400:]}")
# So is every other shape Antigravity rejects: a tool event takes the nested {matcher, hooks: [...]}
# form and every other event the flat form (docs/verified.md, scripts/check-manifests.py), and one
# entry of the wrong form makes it drop the whole file.
bad = []
nested = {"matcher": "", "hooks": [{"type": "command", "command": "sh mine.sh"}]}
flat = {"type": "command", "command": "sh mine.sh", "timeout": 5}
for name, mutate in [
    ("nested-stop", lambda o: o["gate-sdd"]["Stop"].append(nested)),
    ("flat-posttooluse", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append(flat)),
    ("hooks-not-objects", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": ["y"]})),
    ("group-not-object", lambda o: o.__setitem__("my-hooks", "x")),
    ("event-not-list", lambda o: o["gate-sdd"].__setitem__("Stop", {"type": "command"})),
    # The rejection docs/verified.md records word for word: a command hook must specify 'command'.
    ("missing-command-flat", lambda o: o.__setitem__("my-hooks", {"enabled": True, "Stop": [{"type": "command", "timeout": 5}]})),
    ("missing-command-nested", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": [{"type": "command"}]})),
    # Refused conservatively: shapes whose handling docs/verified.md does not record.
    ("type-not-command", lambda o: o.__setitem__("my-hooks", {"enabled": True, "Stop": [{"type": "http", "command": "x"}]})),
    ("empty-hooks", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": []})),
    ("no-matcher", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"hooks": [{"type": "command", "command": "x"}]})),
]:
    o = render("v0.38", "true"); mutate(o); d = project(o); rc, out = run(d)
    if rc != 1 or "Traceback" in out or "Antigravity rejects" not in out: bad.append(f"{name}: {rc} {out[-200:]}")
check("malformed-shapes", not bad, "; ".join(bad))
# Text that is not JSON though Python's reader takes it: NaN, Infinity, a number that overflows to
# infinity, and a key given twice (which gate_hook_switches reads differently). Each would be
# called current or written back as a file Antigravity drops whole. A lone surrogate cannot be
# written at all. All are refusals that name the file, never a traceback.
cur_text = json.dumps(render("v0.38", "true"), indent=2)
bad = []
for name, text in [
    ("nan", cur_text.replace('"timeout": 600', '"timeout": NaN', 1)),
    ("infinity", cur_text.replace('"timeout": 600', '"timeout": Infinity', 1)),
    ("overflow", cur_text.replace('"timeout": 600', '"timeout": 1e400', 1)),
    ("duplicate-key", cur_text.replace('"enabled": true', '"enabled": false, "enabled": true', 1)),
    ("lone-surrogate", cur_text[:-2] + ', "my-hooks": {"enabled": true, "Stop": [{"type": "command", "command": "echo \\ud800"}]}\n}'),
]:
    d = project(None, text=text); rc, out = run(d, "--write", "--hooks-json")
    if rc != 1 or "Traceback" in out or ".agents/hooks.json" not in out: bad.append(f"{name}: {rc} {out[-200:]}")
check("not-json", not bad, "; ".join(bad))
# What the project added in or beside a template-owned entry is kept: a second inner hook, a key
# beside the matcher. A project group bearing the fast-check group's name on a file older than that
# group cannot be told from the plugin's: refused. A fast-check group with no enabled stays on.
o = render("v0.37", "true"); fe = o["gate-sdd-fast-check"]["PostToolUse"][0]
fe["hooks"].append({"type": "command", "command": "echo second", "timeout": 5}); fe["note"] = "ours"
del o["gate-sdd-fast-check"]["enabled"]
d = project(o); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
he = h["gate-sdd-fast-check"]["PostToolUse"][0]
check("kept-inner", rc == 0 and len(he["hooks"]) == 2 and he["hooks"][1]["command"] == "echo second" and he.get("note") == "ours" and h["gate-sdd-fast-check"]["enabled"] is True, f"{rc} {out[-300:]} {json.dumps(he)[:200]}")
o = render("v0.21", "true"); o["gate-sdd-fast-check"] = {"enabled": True, "PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "sh mine.sh"}]}]}
d = project(o); rc, out = run(d, "--write", "--hooks-json")
check("own-fast-group", rc == 1 and "gate-sdd-fast-check" in out and hooks(d) == o, f"{rc} {out[-300:]}")
# A symlinked hooks file with copies pending: nothing written, and the reason is the link.
d = project(render("v0.38", "true")); (d / ".agents/hooks/harness-checks.sh").unlink()
real = d / "real-hooks.json"; (d / ".agents/hooks.json").rename(real); (d / ".agents/hooks.json").symlink_to(real)
rc, out = run(d, "--write", "--hooks-json")
check("symlink-hooks", rc == 3 and "symlink" in out and "accept its proposal" not in out and not (d / ".agents/hooks/harness-checks.sh").exists(), f"{rc} {out[-300:]}")
print(" ".join(f"{k}={v}" for k, v in res.items()))
EOF
)
case "$hj_out" in *"=no("*|"") report "the hooks file is re-rendered from the template that wrote it, keeping the project's values" no "$hj_out" ;;
  *) report "the hooks file is re-rendered from the template that wrote it, keeping the project's values" ok ;; esac

# 420. #343 AC8 — the copy set has one statement, the table's `copy_set`. `init`, both READMEs and
#      the templates README listed the eleven files by hand, so a twelfth copied file had five
#      places to be added and none that failed when one was missed. Each now cites the table or
#      the script that reads it, and none names eight or more of the set's eleven files on one
#      line or in one fenced block. Fewer is a different set: the four harness checks, or the
#      four gates a Claude Code migration removes.
cs_out=$(cd "$ROOT" && python3 - <<'EOF'
import json, pathlib
BT = chr(96)  # a backtick: bash scans one even inside this quoted heredoc, within $(...)
names = sorted({pathlib.Path(k).name for k in json.load(open("assets/shipped-texts.json"))["copy_set"]})
bad = []
for f in ("skills/init/SKILL.md", "skills/init/references/hooks-and-migrations.md", "README.md", "README.ja.md", "hooks/templates/README.md"):
    text = open(f, encoding="utf-8").read()
    if "shipped-texts.json" not in text and "upgrade-install.py" not in text:
        bad.append(f"{f} cites neither the table nor the script")
    units, block, start = [], None, 0
    for n, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith(BT * 3):
            if block is None:
                block, start = [], n
            else:
                units.append((start, "\n".join(block))); block = None
            continue
        if block is not None:
            block.append(line)
        else:
            units.append((n, line))
    for n, unit in units:
        hit = [x for x in names if BT + x + BT in unit or " " + x in unit or "/" + x in unit]
        if len(hit) >= 8:
            bad.append(f"{f}:{n} lists {len(hit)} of the copy set's files")
print("ok" if not bad else "no(" + "; ".join(bad) + ")")
EOF
)
[ "$cs_out" = ok ] && report "the copy set is stated once, in the table, and cited elsewhere" ok \
  || report "the copy set is stated once, in the table, and cited elsewhere" no "$cs_out"

# 420b. #362 AC1, AC2, AC3 — Antigravity SDD reviewers in `.agents/agents/` have their YAML
#       frontmatter classified (`shipped`, `current`, `edited`, `symlink`) and rewritten to
#       `subagent: true`, `mainAgent: false`, `tools: [read_file, run_command, manage_task]`
#       while preserving `name`, `description`, every byte after the closing `---` line (even on
#       `--replace`), `<name>/rules/*`, `rules-lock.json`, permissions, unrelated `.agents/agents/`
#       custom agents, and `.claude/agents/`. Unsafe `- Reviewer:` values and malformed or
#       unrendered frontmatters exit 1 without a traceback.
rv_out=$(TMP="$TMP" ROOT="$ROOT" python3 - <<'EOF'
import json, os, pathlib, shutil, subprocess
ROOT = pathlib.Path(os.environ["ROOT"]); TMP = pathlib.Path(os.environ["TMP"])
UP = ROOT / "assets" / "upgrade-install.py"
table = json.loads((ROOT / "assets" / "shipped-texts.json").read_text())
tpl_text = (ROOT / "hooks" / "templates" / "antigravity.hooks.json").read_text()
def render_hooks():
    def walk(v):
        if isinstance(v, dict): return {k: walk(x) for k, x in v.items()}
        if isinstance(v, list): return [walk(x) for x in v]
        if isinstance(v, str): return v.replace("{{HOOKS_DIR}}", ".agents/hooks").replace("{{FAST_CHECK}}", "true")
        return v
    return json.dumps(walk(json.loads(tpl_text)), indent=2) + "\n"
seq = [0]
def ag_project(with_hooks=True):
    seq[0] += 1; d = TMP / f"rv-{seq[0]}"; d.mkdir(parents=True)
    if with_hooks:
        (d / ".agents" / "hooks").mkdir(parents=True)
        for rel, src in table["copy_set"].items():
            p = d / rel; p.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(ROOT / src, p)
        (d / ".agents" / "hooks.json").write_text(render_hooks())
    subprocess.run(["git", "init", "-q", "-b", "main", str(d)], check=True)
    return d
def run(d, *a):
    r = subprocess.run(["python3", "-O", str(UP), "--project", str(d), *a], capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr
def split_after_close(raw):
    pos = 5 if raw.startswith(b"---\r\n") else 4
    while pos < len(raw):
        nl = raw.find(b"\n", pos)
        end = len(raw) if nl == -1 else nl + 1
        line = raw[pos:end]
        s = line[:-2] if line.endswith(b"\r\n") else (line[:-1] if line.endswith(b"\n") else line)
        if s == b"---":
            return raw[:pos], raw[end:]
        pos = end
    raise AssertionError("no closing ---")
res = {}
skips = []
def check(name, cond, why=""):
    res[name] = "ok" if cond else f"no({why})"

# 1. Shipped reference reviewer + custom body + rules/lock + mode + unrelated agent + Claude Code copy.
d = ag_project()
ag_agents = d / ".agents" / "agents"; cc_agents = d / ".claude" / "agents"
ag_agents.mkdir(parents=True, exist_ok=True); cc_agents.mkdir(parents=True, exist_ok=True)
shutil.copytree(ROOT / "reviewers" / "python-reviewer", ag_agents / "python-reviewer")
custom_note = b"\n## Project notes\n\n- Custom rule note with UTF-8 \xe2\x80\x94 untouched.\n"
orig_rev = (ROOT / "reviewers" / "python-reviewer.md").read_bytes() + custom_note
rev_path = ag_agents / "python-reviewer.md"; rev_path.write_bytes(orig_rev); os.chmod(rev_path, 0o640)
_, orig_body = split_after_close(orig_rev)
other_bytes = b"---\nname: other-helper\ndescription: Unrelated helper\nnested:\n  keep: true\n---\n# helper\n"
(ag_agents / "other-helper.md").write_bytes(other_bytes)
(cc_agents / "python-reviewer.md").write_bytes(orig_rev)
lock_before = (ag_agents / "python-reviewer" / "rules-lock.json").read_bytes()
rc, out, err = run(d)
ok_dry = rc == 3 and "shipped  .agents/agents/python-reviewer.md" in out and rev_path.read_bytes() == orig_rev
rc2, out2, err2 = run(d, "--write")
after_rev = rev_path.read_bytes()
fm_bytes, body_after = split_after_close(after_rev)
fm_text = fm_bytes.decode("utf-8")
rc3, out3, err3 = run(d)
check(
    "shipped-ref",
    ok_dry
    and rc2 == 0
    and "subagent: true\n" in fm_text
    and "mainAgent: false\n" in fm_text
    and "tools: [read_file, run_command, manage_task]\n" in fm_text
    and "model:" not in fm_text
    and body_after == orig_body
    and (rev_path.stat().st_mode & 0o777) == 0o640
    and (ag_agents / "python-reviewer" / "rules-lock.json").read_bytes() == lock_before
    and (ag_agents / "other-helper.md").read_bytes() == other_bytes
    and (cc_agents / "python-reviewer.md").read_bytes() == orig_rev
    and rc3 == 0
    and "current  .agents/agents/python-reviewer.md" in out3
    and "nothing to upgrade" in out3,
    f"dry={ok_dry} rc2={rc2} out2={out2[-250:]} err2={err2[-200:]} rc3={rc3} out3={out3[-200:]}",
)
# Save rewritten agent for optional `agy plugin validate --strict` check in shell below.
(TMP / "rv-rendered-agent.md").write_bytes(after_rev)

# 2. Rendered _template without `model: inherit`, CRLF, discovered via `- Reviewer:` alone with no hooks.
d2 = ag_project(with_hooks=False)
(d2 / ".steering").mkdir(); (d2 / ".steering" / "tech.md").write_text("- Reviewer: rust-reviewer\n")
(d2 / ".agents" / "agents").mkdir(parents=True)
tpl_raw = (ROOT / "reviewers" / "_template" / "reviewer.md").read_text()
tpl_rendered = (
    tpl_raw.replace("{{REVIEWER_NAME}}", "rust-reviewer")
    .replace("{{LANGUAGE}}", "Rust")
    .replace("model: inherit\n", "")
    .replace("\n", "\r\n")
).encode("utf-8")
_, tpl_body = split_after_close(tpl_rendered)
r2 = d2 / ".agents" / "agents" / "rust-reviewer.md"; r2.write_bytes(tpl_rendered)
rc, out, err = run(d2, "--write")
fm2, body2 = split_after_close(r2.read_bytes())
check(
    "template-crlf-reviewer-only",
    rc == 0
    and b'name: "rust-reviewer"\r\n' in fm2
    and b"subagent: true\r\nmainAgent: false\r\ntools: [read_file, run_command, manage_task]\r\n" in fm2
    and body2 == tpl_body,
    f"rc={rc} out={out[-200:]} err={err[-200:]}",
)

# 3. Block-sequence `tools:` and optional `model: inherit` already compliant -> `current`.
d3 = ag_project()
(d3 / ".steering").mkdir(); (d3 / ".steering" / "tech.md").write_text("- Reviewer: block-rev\n")
(d3 / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
block_bytes = (
    b"---\nname: block-rev\ndescription: Block list reviewer\nsubagent: true\nmainAgent: false\n"
    b"model: inherit\ntools:\n  - read_file\n  - run_command\n  - manage_task\n---\n\n# block-rev\n"
)
(d3 / ".agents" / "agents" / "block-rev.md").write_bytes(block_bytes)
rc, out, err = run(d3)
check(
    "current-block-seq",
    rc == 0 and "current  .agents/agents/block-rev.md" in out and "nothing to upgrade" in out
    and (d3 / ".agents" / "agents" / "block-rev.md").read_bytes() == block_bytes,
    f"rc={rc} out={out[-200:]}",
)

# 4. Claude Code-only with `- Reviewer:` and unrelated-only `.agents/agents/other.md` -> no `.agents` write / exit 4.
dcc = ag_project(with_hooks=False)
(dcc / ".steering").mkdir(); (dcc / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(dcc / ".claude" / "agents" / "python-reviewer" / "rules").mkdir(parents=True)
(dcc / ".claude" / "agents" / "python-reviewer.md").write_bytes(orig_rev)
rc_cc, out_cc, _ = run(dcc, "--write")
dunrel = ag_project(with_hooks=False)
(dunrel / ".agents" / "agents").mkdir(parents=True)
(dunrel / ".agents" / "agents" / "other-helper.md").write_bytes(other_bytes)
rc_un, out_un, _ = run(dunrel, "--write")
check(
    "isolation",
    rc_cc == 4 and not (dcc / ".agents").exists()
    and (dcc / ".claude" / "agents" / "python-reviewer.md").read_bytes() == orig_rev
    and rc_un == 4 and (dunrel / ".agents" / "agents" / "other-helper.md").read_bytes() == other_bytes,
    f"cc={rc_cc}:{out_cc[-120:]} un={rc_un}:{out_un[-120:]}",
)

# 5. Edited frontmatter: unified diff in report, kept on `--write`, frontmatter-only rewritten on `--replace`.
ded = ag_project()
(ded / ".steering").mkdir(); (ded / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(ded / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
edited_rev = (
    b"---\nname: python-reviewer\ndescription: Custom edited tools\n"
    b"tools: [read_file, view_file, run_command]\ncommandExecutionPolicy: sandbox\n---\n"
    + orig_body
)
ep = ded / ".agents" / "agents" / "python-reviewer.md"; ep.write_bytes(edited_rev)
rc_r, out_r, _ = run(ded)
rc_w, out_w, _ = run(ded, "--write")
kept_unchanged = ep.read_bytes() == edited_rev
rc_rep, out_rep, err_rep = run(ded, "--write", "--replace", ".agents/agents/python-reviewer.md")
fm_ep, body_ep = split_after_close(ep.read_bytes())
check(
    "edited-and-replace",
    rc_r == 3
    and "edited   .agents/agents/python-reviewer.md" in out_r
    and "-tools: [read_file, view_file, run_command]" in out_r
    and "+tools: [read_file, run_command, manage_task]" in out_r
    and rc_w == 3
    and "1 edit(s) kept, set mixed" in out_w
    and "--replace .agents/agents/python-reviewer.md" in out_w
    and kept_unchanged
    and rc_rep == 0
    and b"tools: [read_file, run_command, manage_task]\n" in fm_ep
    and b"commandExecutionPolicy" not in fm_ep
    and body_ep == orig_body,
    f"r={rc_r} w={rc_w} kept={kept_unchanged} rep={rc_rep} err={err_rep[-150:]} out_w={out_w[-200:]}",
)

# 6. Symlinks on `.agents/agents/<name>.md` and `.agents/agents`: reported as questions, never written through.
dsl = ag_project()
(dsl / ".steering").mkdir(); (dsl / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(dsl / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
real_f = TMP / "rv-real-file.md"; real_f.write_bytes(orig_rev)
(dsl / ".agents" / "agents" / "python-reviewer.md").symlink_to(real_f)
rc_sl1, out_sl1, _ = run(dsl, "--write")
dsl2 = ag_project()
(dsl2 / ".steering").mkdir(); (dsl2 / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
real_dir = TMP / "rv-real-agents"; real_dir.mkdir()
(real_dir / "python-reviewer.md").write_bytes(orig_rev)
(dsl2 / ".agents" / "agents").symlink_to(real_dir)
rc_sl2, out_sl2, _ = run(dsl2, "--write")
check(
    "symlinks",
    rc_sl1 == 3 and "python-reviewer.md is a symlink" in out_sl1 and real_f.read_bytes() == orig_rev
    and rc_sl2 == 3 and ".agents/agents is a symlink" in out_sl2 and (real_dir / "python-reviewer.md").read_bytes() == orig_rev,
    f"sl1={rc_sl1}:{out_sl1[-150:]} sl2={rc_sl2}:{out_sl2[-150:]}",
)

# 7. Refusals: unsafe `- Reviewer:`, non-regular path, malformed/unrendered frontmatters, unreadable paths.
bad_ref = []
for label, rval in [
    ("slash", "sub/python-reviewer"),
    ("backslash", "sub\\python-reviewer"),
    ("dotdot", ".."),
    ("dotdot-sub", "../escape"),
    ("shared", "_shared"),
    ("template", "_template"),
]:
    dr = ag_project(); (dr / ".steering").mkdir()
    (dr / ".steering" / "tech.md").write_text(f"- Reviewer: {rval}\n")
    rc, o, e = run(dr)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"rev-{label}:{rc}")
# Non-regular `.agents/agents/python-reviewer.md` (directory).
ddir = ag_project(); (ddir / ".steering").mkdir()
(ddir / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(ddir / ".agents" / "agents" / "python-reviewer.md").mkdir(parents=True)
rc, o, e = run(ddir)
if rc != 1 or "Traceback" in o + e:
    bad_ref.append(f"non-regular:{rc}")
for label, content in [
    ("no-open", b"name: x\ndescription: y\n---\n"),
    ("no-close", b"---\nname: x\ndescription: y\ntools: Read, Grep, Glob, Bash\n"),
    ("missing-name", b"---\ndescription: y\ntools: Read, Grep, Glob, Bash\n---\n"),
    ("empty-desc", b'---\nname: x\ndescription: ""\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("unrendered-name", b'---\nname: "{{REVIEWER_NAME}}"\ndescription: "ok"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("unrendered-desc", b'---\nname: "rust-reviewer"\ndescription: "Strict {{LANGUAGE}} reviewer"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("dup-key", b"---\nname: x\ndescription: y\ntools: a\ntools: b\n---\n"),
    ("tab-indent", b"---\nname: x\ndescription: y\ntools:\n\t- read_file\n---\n"),
    ("nested-map", b"---\nname: x\ndescription: y\nextra:\n  nested: 1\n---\n"),
    ("flow-map", b"---\nname: x\ndescription: y\ntools: {a: 1}\n---\n"),
    ("bad-line", b"---\nname: x\ndescription: y\nnot a key value line\n---\n"),
    ("bad-unicode-max", b'---\nname: x\ndescription: "\\Uffffffff"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("bad-surrogate", b'---\nname: x\ndescription: "\\ud800"\ntools: Read, Grep, Glob, Bash\n---\n'),
]:
    dm = ag_project(); (dm / ".steering").mkdir()
    (dm / ".steering" / "tech.md").write_text("- Reviewer: x\n")
    (dm / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
    (dm / ".agents" / "agents" / "x.md").write_bytes(content)
    rc, o, e = run(dm)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"fm-{label}:{rc}:{e[-80:]}")
# Unreadable `.steering/tech.md` and `.agents/agents/`.
du1 = ag_project(); (du1 / ".steering").mkdir()
tpath = du1 / ".steering" / "tech.md"; tpath.write_text("- Reviewer: x\n"); os.chmod(tpath, 0)
if os.access(tpath, os.R_OK):
    skips.append("upgrade-reviewer/unreadable-tech-md|permissions not enforced here (running as root?)")
else:
    rc, o, e = run(du1)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"unread-tech:{rc}")
os.chmod(tpath, 0o644)
du2 = ag_project(); adir = du2 / ".agents" / "agents"; adir.mkdir(parents=True, exist_ok=True); os.chmod(adir, 0)
if os.access(adir, os.R_OK):
    skips.append("upgrade-reviewer/unreadable-agents-dir|permissions not enforced here (running as root?)")
else:
    rc, o, e = run(du2)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"unread-agents:{rc}")
os.chmod(adir, 0o755)
check("refusals", not bad_ref, "; ".join(bad_ref))
(TMP / "rv-skips").write_text("\n".join(skips) + ("\n" if skips else ""))
print(" ".join(f"{k}={v}" for k, v in res.items()))
EOF
)
if [ -s "$TMP/rv-skips" ]; then
  while IFS='|' read -r _sk_name _sk_why; do
    [ -n "$_sk_name" ] && note_skip "$_sk_name" "$_sk_why"
  done < "$TMP/rv-skips"
fi
if [ -f "$TMP/rv-rendered-agent.md" ]; then
  if command -v agy >/dev/null 2>&1; then
    mkdir -p "$TMP/rv-agy-val/agents"
    printf '<svg xmlns="http://www.w3.org/2000/svg"/>\n' > "$TMP/rv-agy-val/logo.svg"
    printf '{"name":"probe","version":"0.0.1","description":"probe","logo":"logo.svg"}\n' > "$TMP/rv-agy-val/plugin.json"
    cp "$TMP/rv-rendered-agent.md" "$TMP/rv-agy-val/agents/python-reviewer.md"
    agy_v=$(agy plugin validate "$TMP/rv-agy-val" --strict --json 2>/dev/null) && agy_rc=0 || agy_rc=$?
    agy_chk=$(AGY_V="$agy_v" AGY_RC="$agy_rc" python3 -c '
import json, os
rc = int(os.environ["AGY_RC"]); raw = os.environ["AGY_V"]
d = json.loads(raw) if rc == 0 else {}
ok = rc == 0 and d.get("components", {}).get("agents") == 1 and d.get("findings") == []
print("ok" if ok else f"no(rc={rc} {raw[:200]})")
' 2>/dev/null || echo "no(parse:$agy_v)")
    rv_out="$rv_out agy-validate=$agy_chk"
  else
    note_skip "upgrade-reviewer/agy-validate" "no agy on PATH"
  fi
fi
case "$rv_out" in *"=no("*|"") report "Antigravity SDD reviewers have their frontmatter classified and rewritten with body and rulebook intact" no "$rv_out" ;;
  *) report "Antigravity SDD reviewers have their frontmatter classified and rewritten with body and rulebook intact" ok ;; esac

suite_file_ran reviewer-allow-list
