
# Every place the shipped checks look for gate-lib.sh is a variable a case sets on purpose, and
# none is inherited. Run from a Claude Code session with the plugin installed, the Bash tool
# carries GATE_SDD_PLUGIN_ROOT from the plugin's SessionStart hook (#264), so a "found nowhere"
# half would find the installed library and pass; and CLAUDE_ENV_FILE, if a session exports it,
# is that session's own env file, which a plugin-gate.sh case must never append to. So is
# CLAUDE_PROJECT_DIR: the quality gate runs this suite from a Stop hook, where it names this
# repository, and the wrapper's stand-down reads the settings under it (#262).
# And GATE_SDD_HARNESS, which this repository's own settings set on its gates, the suite among their
# validators, and which would otherwise read every Antigravity case here as Claude Code (#302).
# And CLAUDE_CONFIG_DIR and XDG_DATA_HOME, which would point the gh guard's registration check and
# its installer at this machine's own Claude Code configuration and install (#361).
unset GATE_SDD_HOOKS GATE_SDD_PLUGIN_ROOT CLAUDE_PLUGIN_ROOT CLAUDE_ENV_FILE CLAUDE_PROJECT_DIR ANTIGRAVITY_CONVERSATION_ID ANTIGRAVITY_AGENT GATE_SDD_HARNESS CLAUDE_CONFIG_DIR XDG_DATA_HOME

# --- the frame begins ---------------------------------------------------------------------
# How a run starts, counts and ends. The cases under "how a run ends" copy these lines out of the
# suite's text, down to the line that says the frame ends, and run them as a process of their own,
# so the frame stands on nothing above it but `set -u` (#382).
#
# The quality gate shows the last twenty lines of a failing validator, so those lines say which
# cases failed. Every failed case is kept as one line, its detail on that line and cut at 200
# bytes, and `suite_finish` prints them again directly above the count, 18 at most.
# A run that ends before its count says so: `suite_exit`, the EXIT trap, prints 10 of them at most
# above one ABORTED line, and ends non-zero whatever status the shell was leaving with. Whether the
# count was printed is a flag, because `$?` is 0 in the trap after `exit 0` and after the file's
# last line alike.
# Under dash no signal reaches an EXIT trap, so HUP, INT and TERM are trapped to `exit`, which does.
pass=0; fail=0; skipped=0
suite_last=""; suite_fails=""; suite_counted=""; suite_sig=""
suite_fold() { # suite_fold <text> <bytes> — on one line, cut at that many bytes, a character the cut opened dropped whole
  printf '%s' "$1" | LC_ALL=C tr '\n\r\t' '   ' | LC_ALL=C awk -v n="$2" '{
    s = $0
    if (length(s) > n) {
      s = substr(s, 1, n); t = s; k = 0
      while (k < 3 && t ~ /[\200-\277]$/) { t = substr(t, 1, length(t) - 1); k++ }
      need = k
      if (t ~ /[\300-\337]$/) need = 1; else if (t ~ /[\340-\357]$/) need = 2; else if (t ~ /[\360-\367]$/) need = 3
      if (k < need) s = substr(t, 1, length(t) - 1)
      s = s "…"
    }
    printf "%s", s }'
}
suite_list() { # suite_list <lines> — the failed cases again, on stderr: all of them when they fit in that many lines, else one fewer and a line for the rest
  if [ "$fail" -le "$1" ]; then printf '%s' "$suite_fails"
  else
    printf '%s' "$suite_fails" | sed -n "1,$(($1 - 1))p"
    printf '  … and %d more failed, each on a FAIL line where it ran\n' "$((fail - $1 + 1))"
  fi
} >&2
suite_exit() { # suite_exit <status> — the EXIT trap
  trap '' HUP INT TERM
  if [ -z "$suite_counted" ]; then
    printf '\n'; suite_list 10
    if [ -n "$suite_sig" ]; then _se_how="by $suite_sig"; else _se_how="with status $1"; fi
    if [ -n "$suite_last" ]; then _se_last="last case reported: $suite_last"; else _se_last="no case was reported"; fi
    printf 'test-gates: ABORTED %s after %d cases, %d of them failed; %s\n' "$_se_how" "$((pass + fail))" "$fail" "$_se_last"
    rm -rf "$TMP"
    [ "$1" -ne 0 ] || exit 1
    exit "$1"
  fi
  rm -rf "$TMP"
}
suite_signals() { # HUP, INT and TERM leave through suite_exit; a stretch that listened for one of them itself calls this when it is done
  trap 'suite_sig=HUP; exit 129' HUP
  trap 'suite_sig=INT; exit 130' INT
  trap 'suite_sig=TERM; exit 143' TERM
}
TMP=$(mktemp -d)
trap 'suite_exit $?' EXIT
suite_signals

# The suite stands in a directory of its own, so that a command given an empty path runs there
# and not in the checkout it was started from (#381).
mkdir "$TMP/.suite-cwd" && cd "$TMP/.suite-cwd" || exit 1

# A case gets its fixture through `fixture`, or the suite stops (#381). A builder says where its
# fixture is, and a path nobody checked may be empty, which `cd` accepts. `fixture` keeps the
# builder's status, takes only an existing directory under $TMP, and assigns after both.
# The builder runs under `set -e` in a subshell of its own, so a failed step of its setup is its
# status, and no builder has to chain its steps by hand.
# `fixture_abort` is the one way out: one line on stderr, a mark, exit 1, which `suite_exit` answers (#382). The mark is for a stop
# inside a `$(…)` or a `( … )`, where `exit` ends that shell alone: the suite reads it before it
# asks for another fixture, before it reports another result, and before its count.
FIXTURE_STOP="$TMP/.fixture-stop"
fixture_abort() { # fixture_abort <builder> <reason>
  [ -e "$FIXTURE_STOP" ] || printf 'test-gates: fixture builder %s failed: %s. The suite stops here.\n' "$1" "$2" >&2
  { echo "$1" >> "$FIXTURE_STOP"; } 2>/dev/null
  exit 1
}
fixture_stopped() { [ ! -e "$FIXTURE_STOP" ] || exit 1; }
fixture() { # fixture <variable> <builder> [<argument>...] — for a builder that prints where it built
  fixture_stopped
  _fx_v=$1; _fx_b=$2; shift 2
  case $_fx_v in ''|[!A-Za-z_]*|*[!A-Za-z_0-9]*) fixture_abort "$_fx_b" "[$_fx_v] is not a variable name" ;; esac
  _fx_s=0; _fx_p=$(set -e; "$_fx_b" "$@") || _fx_s=$?
  [ "$_fx_s" -eq 0 ] || fixture_abort "$_fx_b" "status $_fx_s"
  case $_fx_p in "$TMP"/?*) ;; *) fixture_abort "$_fx_b" "it gave back [$_fx_p], which is not under \$TMP" ;; esac
  [ -d "$_fx_p" ] || fixture_abort "$_fx_b" "it gave back [$_fx_p], which is not a directory"
  eval "$_fx_v=\$_fx_p"
}
fixture_at() { # fixture_at <builder> <directory> [<argument>...] — for a builder that is told where to build
  fixture_stopped
  _fx_b=$1; shift
  case $1 in "$TMP"/?*) ;; *) fixture_abort "$_fx_b" "it was told to build at [$1], which is not under \$TMP" ;; esac
  ( set -e; "$_fx_b" "$@" ); _fx_s=$?
  [ "$_fx_s" -eq 0 ] || fixture_abort "$_fx_b" "status $_fx_s"
  [ -d "$1" ] || fixture_abort "$_fx_b" "it left [$1], which is not a directory"
}

# The paragraph every block ends with, after a blank line (#329; its section is "every block says
# who it is for"). Stated here, not read from the library, so a rewording is a decision this file
# records; the cases that compare a whole block expect it too.
ADR_PARA='This block is for the session doing the work. A reviewer that receives it ends its turn: it writes nothing, fixes nothing, starts nothing and waits for nothing.'
report() { # report <name> <ok|no> <detail>
  fixture_stopped
  suite_last=$1
  if [ "$2" = ok ]; then pass=$((pass+1)); printf '  ok   %s\n' "$1"
  else
    fail=$((fail+1)); printf '  FAIL %s — %s\n' "$1" "$3" >&2
    suite_fails="$suite_fails  FAIL $(suite_fold "$1" 200) — $(suite_fold "$3" 200)
"
  fi
}

# A half that could not run is not a half that passed.
#
# Several cases below self-disable when the environment cannot produce the state they need —
# `chmod 000` under root is the live one, and skipping beats a case that silently cannot fail.
# But those branches then set their variable to `ok`, the aggregate matches, and `report` prints
# the same line it prints for a real pass: G-1 one layer out, in the suite that exists to
# enforce G-1. Under root — any container-based CI step — four halves of case 69 stop testing
# anything and the output is identical. So the skip is spoken, and the count is printed at the
# end beside the passes.
#
# TWENTY-NINE sites as of #304: twenty-three until #297 added four, and twenty-seven until #304 added two. The recipe at the
# end of this paragraph is the authority, and the figure drifted after #304: it gave thirty on `main` at 0.41.0, and thirty-one
# once #343 added its shipped-texts guard, the one site below that is about missing history rather than permissions. The first cut converted ten and said
# seven; the recount that caught that said twelve and nine, in the paragraph whose subject is not counting. Two of the three the
# first cut missed were worse than any half: they called `report ... ok` on the skip path,
# manufacturing a pass and incrementing the counter. Those two are whole cases and now report
# nothing at all, which is why the summary says `skipped` rather than `half-case(s) skipped`.
#
# How to get twenty-nine, as of #304: count the GUARDS, not the `chmod 000` lines. There are twenty-three of
# those and TWENTY-TWO guards among them, because case 14 has no self-disabling branch — under
# root it goes red rather than skipping, which is the safe direction and deliberately left
# alone. Do not "fix" that asymmetry: `docs/BACKLOG.md` row 1 asked for it and was corrected
# rather than obeyed, on #39's branch. The last five guards are not permission-based at all —
# `bootstrap/symlinked-slug` and `bootstrap/dangling-symlink` self-disable when `ln -s` fails,
# the shallow-clone guard when the fixture cannot be shallowed, and #191's two blobless-clone
# guards when the clone comes back with every blob in it. And two are permission-based without
# a `chmod 000`: #297's read-only record directory, `chmod 555`, twice. 22 + 2 + 5 = 29.
#
# The old figure was 13, by a formula that omitted the shallow-clone guard, so it was already
# short by one on `main` against fourteen sites, before #39 added six, #194 one and #191 two. Counted by command and
# then RECOUNTED by command after the last case landed, which is the step the first attempt
# skipped: it said seventeen and nineteen, correct until review round 3 added one more of
# each. Both recipes filter comments, or they match the line documenting them and return one
# more than they should: `grep "chmod 000" … | grep -v "^#"`, `grep 'note_skip "' … | grep -v "^#"`.
note_skip() { fixture_stopped; skipped=$((skipped+1)); printf '  skip %s — %s\n' "$1" "$2"; }

suite_finish() { # the file's last line: the failed cases again, the count, and the run's status
  fixture_stopped
  printf '\n'; suite_list 18
  printf 'test-gates: %d passed, %d failed, %d skipped\n' "$pass" "$fail" "$skipped"
  suite_counted=1
  [ "$fail" -eq 0 ] || exit 1
}
# --- the frame ends -----------------------------------------------------------------------

# The harness checks a fixture's gate runs (#340). The quality gate runs hooks/harness-checks.sh
# from its own directory before the `- Validators:` line, and fails closed on a missing check, so
# every fixture that runs the gate carries the runner and four checks. Here they are stubs that
# pass, in the flat layout — beside the runner, as Antigravity's `.agents/hooks/` holds them —
# because these fixtures test the gate, not the checks; the cases under #340 test the checks.
harness_stubs() { # harness_stubs <hooks dir> — the runner, and four checks that pass, beside it
  cp "$ROOT/hooks/harness-checks.sh" "$1/" 2>/dev/null || return 0
  printf 'exit 0\n' > "$1/check-steering-anchors.sh"
  for _hs in check-locks.py check-document-set.py check-document-cascade.py; do
    printf 'raise SystemExit(0)\n' > "$1/$_hs"
  done
}

# A repo with the harness installed and one spec branch.
#
# Source lives one directory down, in src/, and the glob defaults to the quoted form the
# init skill documents. Both are deliberate. An earlier fixture put its only source file
# at the repository root and wrote the glob bare, which meant the staleness case passed
# because the shell expanded `*.txt` into exactly the changed file — the gate could have
# been doing nothing and the test would not have known.
#
# $1 = repo name, $2 = open tasks (0 or 1), $3 = the Source globs value (optional)
make_repo() {
  r="$TMP/$1"; mkdir -p "$r/hooks" "$r/.steering" "$r/.specs/9-feature" "$r/src"
  cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"
  globs=${3:-}
  [ -n "$globs" ] || globs="'*.txt'"
  printf -- '- Reviewer: test-reviewer\n- Source globs: %s\n' "$globs" > "$r/.steering/tech.md"
  if [ "$2" = 0 ]; then box='- [x]'; else box='- [ ]'; fi
  cat > "$r/.specs/9-feature/spec.md" <<EOF
# Spec: feature
- Slug: 9-feature   Status: approved

## 1. Requirements
- [ ] **AC1:** an acceptance criterion, deliberately left unticked.

## 3. Tasks (TDD-ordered)
$box T1: do the thing
EOF
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t \
    && echo one > src/main.txt && git add -A && git commit -qm init \
    && git checkout -q -b 9-feature && echo two >> src/main.txt && git commit -qam work ) >/dev/null 2>&1
  echo "$r"
}

run_gate() { ( cd "$1" && sh hooks/review-gate.sh 2>"$TMP/err" ; echo "exit=$?" ) }

suite_file_ran lib
