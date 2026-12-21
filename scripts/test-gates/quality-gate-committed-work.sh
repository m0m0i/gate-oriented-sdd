# --- quality gate: source changed since the last pass, committed or not (#297) ---------
#
# `implement` commits every task, and until #297 the skip asked `git status`, which sees only
# uncommitted change: a red task committed during the turn ended it with `{}` and no validator
# run. Every case above leaves its change uncommitted, which is how that went unseen. These drive
# commits through the gate. The validator logs each run to `ran.log` — untracked, and not a
# `*.txt`, so not source — and fails only while `src.txt` holds RED, so a case can tell a skip
# from a pass and a pass from a block.
qgp_repo() { # $1 = name — the :1866 fixture with a validator that is red only on a marker
  r="$TMP/$1"; mkdir -p "$r/hooks" "$r/.steering"
  cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$r/hooks/"; harness_stubs "$r/hooks"
  printf -- '- Validators: sh -c "echo x >> ran.log; ! grep -q RED src.txt || { echo RAN-RED >&2; exit 1; }"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
  ( cd "$r" && git init -q -b main && git config user.email t@t && git config user.name t \
    && printf 'ran.log\n' > .git/info/exclude && echo one > src.txt && echo doc > NOTES.md \
    && git add -A && git commit -qm init ) >/dev/null 2>&1
  echo "$r"
}
qgp_runs() { [ -f "$1/ran.log" ] && wc -l < "$1/ran.log" | tr -d ' ' || echo 0; }
qgp_commit() { ( cd "$1" && git add -A && git commit -qm "$2" ) >/dev/null 2>&1; }

# 239. #297 AC1, AC4 — a red change committed before the gate's first run blocks. There is no
#      recorded pass, so the gate runs; seeding a record from HEAD instead was measured to pass
#      this exact tree, which is why no record means run. RED on main: exit 0, no run.
fixture r qgp_repo qgp-first; echo RED >> "$r/src.txt"; qgp_commit "$r" red
out=$(run_qg "$r"); err=$(cat "$TMP/qerr")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *RAN-RED*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = okok ] && report "a red task committed before the quality gate's first run blocks" ok \
  || report "a red task committed before the quality gate's first run blocks" no "$out ran=$c2"

# 240. #297 AC1 — the issue's reproduction: a turn passes, the next task is committed red, and
#      the turn ends. RED on main: the second run is `{}` exit 0 with no validator run.
fixture r qgp_repo qgp-commit; echo two >> "$r/src.txt"; out1=$(run_qg "$r")
echo RED >> "$r/src.txt"; qgp_commit "$r" 'task 1'; out2=$(run_qg "$r"); err=$(cat "$TMP/qerr")
case "$out1" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$out2" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *RAN-RED*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = okokok ] && report "a red task committed during the turn blocks at the turn's end" ok \
  || report "a red task committed during the turn blocks at the turn's end" no "pass=$c1 blocks=$c2 ran=$c3"

# 241. #297 AC3 — a red commit, then a turn that only commits the work log. The red is not fixed,
#      so the turn is not clean. RED on main: both runs are `{}` exit 0.
fixture r qgp_repo qgp-docs-after; echo RED >> "$r/src.txt"; qgp_commit "$r" red; run_qg "$r" >/dev/null
echo log >> "$r/NOTES.md"; qgp_commit "$r" worklog; out=$(run_qg "$r")
case "$out" in *"exit=2"*) report "a docs-only turn after a red commit still blocks" ok ;;
                        *) report "a docs-only turn after a red commit still blocks" no "$out" ;; esac

# 242. #297 AC1 — the same on a feature branch cut from main, which is where `implement` works.
#      RED on main: exit 0.
fixture r qgp_repo qgp-branch; ( cd "$r" && git checkout -qb 1-feature ) >/dev/null 2>&1
echo RED >> "$r/src.txt"; qgp_commit "$r" red; out=$(run_qg "$r")
case "$out" in *"exit=2"*) report "a red task committed on a feature branch blocks" ok ;;
                        *) report "a red task committed on a feature branch blocks" no "$out" ;; esac

# 243. #297 AC2 — the cost #15 bought back stays bought: a change that passed while uncommitted
#      is then committed, and a turn after that changes nothing. Neither runs the validators,
#      because committing content that passed is not a change. Green on main too, which skips
#      both for the wrong reason. RED-CAPABLE under "never read the record" (`elif false`),
#      which also turns the four silence cases above red: measured.
fixture r qgp_repo qgp-commit-passed; echo two >> "$r/src.txt"; run_qg "$r" >/dev/null; n1=$(qgp_runs "$r")
qgp_commit "$r" 'task 1'; out1=$(run_qg "$r"); out2=$(run_qg "$r"); n2=$(qgp_runs "$r")
case "$out1$out2" in *"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
[ "$n1:$n2" = "1:1" ] && c2=ok || c2=no
[ "$c1$c2" = okok ] && report "committing content that already passed, and an idle turn after, run no validator" ok \
  || report "committing content that already passed, and an idle turn after, run no validator" no "silent=$c1 runs=$n1:$n2"

# 244. #297 AC5 — a step that decides whether source changed fails, and the gate runs rather
#      than reading the failure as "nothing changed". `:(globs)` is one letter off `:(glob)`; git
#      exits 128, and on main `| grep -q .` turned that into `gate_pass` — `{}`, exit 0, a red
#      change unseen. Q2 of the spec: the stderr names the step, whatever the validators find.
#      RED on main: exit 0.
fixture r qgp_repo qgp-badspec
printf -- '- Validators: sh -c "echo x >> ran.log; ! grep -q RED src.txt || { echo RAN-RED >&2; exit 1; }"\n- Source globs: :(globs)*.txt\n' > "$r/.steering/tech.md"
echo RED >> "$r/src.txt"; out=$(run_qg "$r"); err=$(cat "$TMP/qerr")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"could not tell whether source changed"*"git ls-files failed"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = okok ] && report "a Source globs value git rejects runs the validators and names the failed step" ok \
  || report "a Source globs value git rejects runs the validators and names the failed step" no "blocks=$c1 names-step=$c2"

# 245. #297 AC1 — an untracked source file is a source change, also when
#      `status.showUntrackedFiles=no` hides it from `git status`, which is what the skip asked on
#      main. A pass is recorded first, so the run below can only come from the file being seen:
#      unseeded, the gate ran on AC4 alone and the case could not fail for its own reason (#297's
#      review, HIGH). RED on main: exit 0. RED-CAPABLE under "drop `-o` from `git ls-files`".
fixture r qgp_repo qgp-hideuntracked; ( cd "$r" && git config status.showUntrackedFiles no )
printf -- '- Validators: sh -c "echo x >> ran.log; ! grep -q RED *.txt || { echo RAN-RED >&2; exit 1; }"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
run_qg "$r" >/dev/null; echo RED > "$r/new.txt"; out=$(run_qg "$r")
case "$out" in *"exit=2"*) report "an untracked source file counts under status.showUntrackedFiles=no" ok ;;
                        *) report "an untracked source file counts under status.showUntrackedFiles=no" no "$out" ;; esac

# 246. #297 AC5 — a record that exists and cannot be read is not a record that matched: the gate
#      runs, and says it could not read it. RED on main, which has no record and skips a clean tree.
fixture r qgp_repo qgp-unreadrec; run_qg "$r" >/dev/null; rec="$r/.git/gate-sdd/quality-pass"
chmod 000 "$rec" 2>/dev/null
if cat "$rec" >/dev/null 2>&1; then
  chmod 644 "$rec" 2>/dev/null
  note_skip "qg/unreadable-record" "permissions not enforced here (running as root?)"
else
  out=$(run_qg "$r"); err=$(cat "$TMP/qerr"); n=$(qgp_runs "$r")
  chmod 644 "$rec" 2>/dev/null
  case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
  [ "$n" = 2 ] && c2=ok || c2=no
  case "$err" in *"reading .git/gate-sdd/quality-pass failed"*) c3=ok ;; *) c3=no ;; esac
  [ "$c1$c2$c3" = okokok ] && report "an unreadable pass record runs the validators and says so" ok \
    || report "an unreadable pass record runs the validators and says so" no "pass=$c1 runs=$n names=$c3"
fi

# 247. #297 AC5 — a pass that cannot be recorded costs the next turn a run, never a pass, and says
#      so. The record's directory is read-only; both turns run, both pass. RED on main, which
#      prints nothing and runs nothing on a clean tree.
fixture r qgp_repo qgp-unwritable; mkdir -p "$r/.git/gate-sdd"; chmod 555 "$r/.git/gate-sdd" 2>/dev/null
if ( : > "$r/.git/gate-sdd/probe" ) 2>/dev/null; then
  rm -f "$r/.git/gate-sdd/probe"; chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  note_skip "qg/unwritable-record" "permissions not enforced here (running as root?)"
else
  out1=$(run_qg "$r"); err=$(cat "$TMP/qerr"); out2=$(run_qg "$r"); n=$(qgp_runs "$r")
  chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  case "$out1$out2" in *"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
  [ "$n" = 2 ] && c2=ok || c2=no
  case "$err" in *"could not be recorded"*) c3=ok ;; *) c3=no ;; esac
  [ "$c1$c2$c3" = okokok ] && report "a pass that cannot be recorded runs again next turn and says so" ok \
    || report "a pass that cannot be recorded runs again next turn and says so" no "pass=$c1 runs=$n names=$c3"
fi

# 258. #297 AC5 — the two failure paths cases 244-247 do not reach. A record that cannot be
#      REMOVED — its directory made read-only after a pass, then a source edit — still runs, and
#      says so; an index that cannot be read leaves the copy unmade, and runs, naming that step.
#      RED on main, which keeps no record and reads `git status` rather than copying the index.
fixture r qgp_repo qgp-unremovable; run_qg "$r" >/dev/null; chmod 555 "$r/.git/gate-sdd" 2>/dev/null
if ( : > "$r/.git/gate-sdd/probe" ) 2>/dev/null; then
  rm -f "$r/.git/gate-sdd/probe"; chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  note_skip "qg/unremovable-record" "permissions not enforced here (running as root?)"
else
  echo two >> "$r/src.txt"; run_qg "$r" >/dev/null; err=$(cat "$TMP/qerr"); n=$(qgp_runs "$r")
  chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  case "$err" in *"could not remove the last pass record"*) c1=ok ;; *) c1=no ;; esac
  [ "$n" = 2 ] && c2=ok || c2=no
  [ "$c1$c2" = okok ] && report "a pass record that cannot be removed runs the validators and says so" ok \
    || report "a pass record that cannot be removed runs the validators and says so" no "names=$c1 runs=$n"
fi
fixture r qgp_repo qgp-unreadindex; run_qg "$r" >/dev/null; echo two >> "$r/src.txt"
chmod 000 "$r/.git/index" 2>/dev/null
if cat "$r/.git/index" >/dev/null 2>&1; then
  chmod 644 "$r/.git/index" 2>/dev/null
  note_skip "qg/unreadable-index" "permissions not enforced here (running as root?)"
else
  run_qg "$r" >/dev/null; err=$(cat "$TMP/qerr"); n=$(qgp_runs "$r")
  chmod 644 "$r/.git/index" 2>/dev/null
  case "$err" in *"could not tell whether source changed"*"failed"*) c1=ok ;; *) c1=no ;; esac
  [ "$n" = 2 ] && c2=ok || c2=no
  [ "$c1$c2" = okok ] && report "an unreadable index runs the validators and names the failed step" ok \
    || report "an unreadable index runs the validators and names the failed step" no "names=$c1 runs=$n"
fi

# 248. #297 AC3 — a failed run leaves no pass behind. The validator here is also red while
#      `bad.cfg` exists, a file outside the globs. A turn passes; the next adds bad.cfg and edits
#      source, and blocks; then the source edit is reverted and bad.cfg stays. The source is back
#      to the state that passed, so a record kept through the failure matched it and the gate
#      skipped a tree that is still red — measured on #297's T2 commit, exit 0. RED-CAPABLE
#      under "keep the record on failure" (drop the removal before the validators run).
fixture r qgp_repo qgp-revert
printf -- '- Validators: sh -c "echo x >> ran.log; test ! -f bad.cfg && ! grep -q RED src.txt"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
run_qg "$r" >/dev/null
: > "$r/bad.cfg"; echo more >> "$r/src.txt"; ( cd "$r" && git commit -qm edit src.txt ) >/dev/null 2>&1
out1=$(run_qg "$r")
( cd "$r" && git revert --no-edit HEAD ) >/dev/null 2>&1; out2=$(run_qg "$r")
case "$(cat "$r/src.txt")" in one) c0=ok ;; *) c0=no ;; esac   # the revert happened, or the case proves nothing
case "$out1" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out2" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = okokok ] && report "restoring source that passed before a failure does not skip a run that is still red" ok \
  || report "restoring source that passed before a failure does not skip a run that is still red" no "reverted=$c0 first-blocks=$c1 after-revert-blocks=$c2"

# 249. #297 AC2 — a dirty tree that passed is not re-run on every turn end. Main re-ran it each
#      time while the source stayed uncommitted, and staging it changed nothing it could see.
#      A pass with `src.txt` modified, then an idle turn, then a turn that only `git add`s it:
#      one run in all. RED on main: three runs.
fixture r qgp_repo qgp-dirty-passed; echo two >> "$r/src.txt"; run_qg "$r" >/dev/null
out1=$(run_qg "$r"); ( cd "$r" && git add src.txt ); out2=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out1$out2" in *"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
[ "$c1" = ok ] && [ "$n" = 1 ] && report "an uncommitted state that passed, idle and then staged, runs no validator again" ok \
  || report "an uncommitted state that passed, idle and then staged, runs no validator again" no "silent=$c1 runs=$n"

# 250. #297 AC6 — a pass is recorded for the source the validators ran against, not for the tree
#      after them. The validator edits `src.txt` during its run, as a formatter would, and passes;
#      the next turn end runs again, because the edit is one no validator saw. RED-CAPABLE under
#      "record the fingerprint computed after the run": one run, then a skip.
fixture r qgp_repo qgp-midrun
printf -- '- Validators: sh -c "echo x >> ran.log; grep -q fmt src.txt || echo fmt >> src.txt"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
run_qg "$r" >/dev/null; run_qg "$r" >/dev/null; n=$(qgp_runs "$r")
[ "$n" = 2 ] && report "a source edit made while the validators run is not recorded as passed" ok \
  || report "a source edit made while the validators run is not recorded as passed" no "runs=$n"

# 251. #297 AC6 — the index copy keeps git's racy-entry check. git trusts an entry's stat data only
#      when the entry is older than the index FILE; one stamped at the index's own mtime is
#      re-read. A copy made with plain `cp` is stamped "now", so a same-size red edit carrying that
#      same mtime matched on stat alone and kept its old blob id — a red tree passing. Made
#      deterministic with `core.trustctime=false` and `touch -t`, which fake what a same-second
#      edit does on its own. RED-CAPABLE under "`cp` without `-p`": measured.
fixture r qgp_repo qgp-racy; t=202601010000
( cd "$r" && git config core.trustctime false && touch -t $t src.txt && git add src.txt && touch -t $t .git/index ) >/dev/null 2>&1
run_qg "$r" >/dev/null
printf 'RED\n' > "$r/src.txt"; touch -t $t "$r/src.txt"; out=$(run_qg "$r")
case "$out" in *"exit=2"*) report "a same-size red edit at the index's own mtime is still seen" ok ;;
                        *) report "a same-size red edit at the index's own mtime is still seen" no "$out" ;; esac

# 252. #297 AC7 — what decides the verdict besides the source is part of the record. Each half
#      passes once on an unchanged tree, then changes one input and runs again: the Validators
#      line, the Source globs line (to a value that matches the same files), the gate's own code,
#      and the plugin-root environment, which is #264's two environments — a by-hand run in the
#      session's shell and the turn-end run must not vouch for each other. RED on main, which
#      skips an unchanged clean tree every time.
fixture r qgp_repo qgp-keys; run_qg "$r" >/dev/null
sed 's/^- Validators: \(.*\)$/- Validators: \1, true/' "$r/.steering/tech.md" > "$r/t" && mv "$r/t" "$r/.steering/tech.md"
run_qg "$r" >/dev/null; n1=$(qgp_runs "$r")
sed 's/^- Source globs: .*/- Source globs: :(glob)*.txt/' "$r/.steering/tech.md" > "$r/t" && mv "$r/t" "$r/.steering/tech.md"
run_qg "$r" >/dev/null; n2=$(qgp_runs "$r")
echo '# changed' >> "$r/hooks/quality-gate.sh"; run_qg "$r" >/dev/null; n3=$(qgp_runs "$r")
( cd "$r" && CLAUDE_PLUGIN_ROOT=/a sh hooks/quality-gate.sh ) >/dev/null 2>&1
( cd "$r" && CLAUDE_PLUGIN_ROOT=/b sh hooks/quality-gate.sh ) >/dev/null 2>&1; n4=$(qgp_runs "$r")
#      The other two keys, each changed alone and then held: GATE_SDD_PLUGIN_ROOT, the session
#      shell's half of #264, and the library's hash. Then the same inputs again, which skips.
( cd "$r" && CLAUDE_PLUGIN_ROOT=/b GATE_SDD_PLUGIN_ROOT=/g sh hooks/quality-gate.sh ) >/dev/null 2>&1; n5=$(qgp_runs "$r")
echo '# changed' >> "$r/hooks/gate-lib.sh"
( cd "$r" && CLAUDE_PLUGIN_ROOT=/b GATE_SDD_PLUGIN_ROOT=/g sh hooks/quality-gate.sh ) >/dev/null 2>&1; n6=$(qgp_runs "$r")
( cd "$r" && CLAUDE_PLUGIN_ROOT=/b GATE_SDD_PLUGIN_ROOT=/g sh hooks/quality-gate.sh ) >/dev/null 2>&1; n7=$(qgp_runs "$r")
[ "$n1:$n2:$n3:$n4:$n5:$n6:$n7" = "2:3:4:6:7:8:8" ] && report "a changed Validators line, globs line, gate, library or plugin root runs the validators again" ok \
  || report "a changed Validators line, globs line, gate, library or plugin root runs the validators again" no "runs=$n1:$n2:$n3:$n4:$n5:$n6:$n7 (want 2:3:4:6:7:8:8)"

# 257. #297 AC3 — a turn that fails with no `- Source globs:` line leaves no pass behind either.
#      The record was removed only inside the globs branch, so: a turn passes with the line; the
#      line is dropped (a branch whose tech.md lacks it) and `bad.cfg` makes the next turn fail;
#      the line comes back with the source unchanged, and the old pass matched a tree still red
#      (#297's review, HIGH: measured exit 0). RED-CAPABLE under "remove the record inside the
#      globs branch only".
fixture r qgp_repo qgp-noglobs-fail
printf -- '- Validators: sh -c "echo x >> ran.log; test ! -f bad.cfg"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
run_qg "$r" >/dev/null
printf -- '- Validators: sh -c "echo x >> ran.log; test ! -f bad.cfg"\n' > "$r/.steering/tech.md"; : > "$r/bad.cfg"
out1=$(run_qg "$r")
printf -- '- Validators: sh -c "echo x >> ran.log; test ! -f bad.cfg"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
out2=$(run_qg "$r")
case "$out1" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out2" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = okok ] && report "a turn that fails with no Source globs line leaves no pass behind" ok \
  || report "a turn that fails with no Source globs line leaves no pass behind" no "fails=$c1 restored-blocks=$c2"

# 253. #297 AC8, unchanged — with no `- Source globs:` line the gate runs on every turn end, as it
#      always has: a project that has not said what source is gets no skip. RED-CAPABLE under
#      "fingerprint the whole tree when the line is absent" (`[ -n "$globs" ]` -> `true`), which
#      skips the second, unchanged turn.
fixture r qgp_repo qgp-noglobs
printf -- '- Validators: sh -c "echo x >> ran.log"\n' > "$r/.steering/tech.md"
run_qg "$r" >/dev/null; run_qg "$r" >/dev/null; n=$(qgp_runs "$r")
[ "$n" = 2 ] && report "with no Source globs line the quality gate runs on every turn end" ok \
  || report "with no Source globs line the quality gate runs on every turn end" no "runs=$n"

# 254. #297 AC8, unchanged — outside a git work tree there is nothing to fingerprint, and the gate
#      runs every time. RED-CAPABLE under "not a work tree, so pass" — an early
#      `[ "$(git rev-parse --is-inside-work-tree)" = true ] || gate_pass`: measured.
r="$TMP/qgp-nogit"; mkdir -p "$r/hooks" "$r/.steering"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/quality-gate.sh" "$r/hooks/"; harness_stubs "$r/hooks"
printf -- '- Validators: sh -c "echo x >> ran.log"\n- Source globs: *.txt\n' > "$r/.steering/tech.md"; echo one > "$r/src.txt"
( cd "$r" && GIT_CEILING_DIRECTORIES="$TMP" sh hooks/quality-gate.sh; GIT_CEILING_DIRECTORIES="$TMP" sh hooks/quality-gate.sh ) >/dev/null 2>&1
n=$(qgp_runs "$r")
[ "$n" = 2 ] && report "outside a git work tree the quality gate runs on every turn end" ok \
  || report "outside a git work tree the quality gate runs on every turn end" no "runs=$n"

# 255. #297 AC8 — the gate writes no git object and leaves the real index alone. The fingerprint is
#      built in a copy with `--info-only`; main's `git status` rewrote `.git/index` whenever an
#      entry was stat-dirty, under the index lock a concurrent `git commit` needs. Here a source
#      file is touched without changing (stat-dirty), another is edited, and one is untracked.
#      Index bytes: RED on main. Objects: RED-CAPABLE under "drop `--info-only`".
fixture r qgp_repo qgp-noindexwrite; echo two > "$r/b.txt"; qgp_commit "$r" b
touch -t 202601010000 "$r/src.txt"; echo more >> "$r/b.txt"; echo new > "$r/c.txt"
i1=$(cksum < "$r/.git/index"); o1=$( cd "$r" && git count-objects -v | sed -n 's/^count: //p' )
run_qg "$r" >/dev/null
i2=$(cksum < "$r/.git/index"); o2=$( cd "$r" && git count-objects -v | sed -n 's/^count: //p' )
[ "$i1" = "$i2" ] && c1=ok || c1=no
[ "$o1" = "$o2" ] && c2=ok || c2=no
[ "$c1$c2" = okok ] && report "the quality gate leaves the index unmodified and writes no git object" ok \
  || report "the quality gate leaves the index unmodified and writes no git object" no "index=$c1 objects=$c2 ($o1 -> $o2)"

# 256. #297 AC8 — the record is per worktree: a linked worktree of a checkout that passed has no
#      record of its own, so its first turn end runs, and writes its record under its own git
#      directory without touching the main checkout's. RED on main, which keeps no record.
fixture r qgp_repo qgp-worktree; run_qg "$r" >/dev/null; rec1=$(cat "$r/.git/gate-sdd/quality-pass" 2>/dev/null)
( cd "$r" && git worktree add -q -b wt2 "$TMP/qgp-worktree-wt" ) >/dev/null 2>&1
run_qg "$TMP/qgp-worktree-wt" >/dev/null; n=$(qgp_runs "$TMP/qgp-worktree-wt")
[ -n "$rec1" ] && c1=ok || c1=no
[ "$n" = 1 ] && c2=ok || c2=no
[ -s "$r/.git/worktrees/qgp-worktree-wt/gate-sdd/quality-pass" ] && c3=ok || c3=no
[ "$(cat "$r/.git/gate-sdd/quality-pass" 2>/dev/null)" = "$rec1" ] && c4=ok || c4=no
[ "$c1$c2$c3$c4" = okokokok ] && report "a linked worktree runs once and keeps its own pass record" ok \
  || report "a linked worktree runs once and keeps its own pass record" no "main-record=$c1 wt-ran=$c2 wt-record=$c3 main-untouched=$c4"

# 340. #331 AC1, #297's AC3 under two runs at once — a failed run leaves no pass behind, even when an earlier
#      run in the same worktree is still going. Two Stop hooks share one worktree whenever two
#      sessions do, or Antigravity runs the workspace gates in a reviewer subagent's turn (#329).
#      Run A starts on a green tree and holds in its validator; `bad.cfg`, outside the globs,
#      turns the tree red; run B runs, fails and blocks; then A finishes green and records the
#      fingerprint it took before B ever ran. The next turn end, with `bad.cfg` still there, must
#      run the validators again. Sequenced by marker files, not sleeps, so the interleaving is the
#      same on every run; every wait is bounded, so a fixture that cannot reach it fails here
#      rather than hanging the suite. RED on main if the late pass is kept: C is `{}` with no run.
fixture r qgp_repo qgp-race
cat > "$r/check.sh" <<'EOF'
echo x >> ran.log
[ -f bad.cfg ] && exit 1
: > a.started
i=0; while [ ! -f b.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
exit 0
EOF
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.started" ] && c0=ok || c0=no
: > "$r/bad.cfg"; out_b=$(run_qg "$r")
: > "$r/b.done"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_b" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out_a" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$n" = 3 ] && c4=ok || c4=no
[ "$c0$c1$c2$c3$c4" = okokokokok ] && report "a pass recorded by an earlier run after a later run failed does not skip a red tree" ok \
  || report "a pass recorded by an earlier run after a later run failed does not skip a red tree" no "a-held=$c0 b-blocks=$c1 a-passes=$c2 next-blocks=$c3 runs=$n (want 3)"

# 341. #331 AC1 — a record is honoured only while its writer is still the latest run to start or
#      fail here. A pass, then the token naming some other run — one that started since, or was
#      killed after it wrote its own record — and the next turn end runs; a third, with the token
#      now its own again, skips. The order-free half of case 340: no timing at all, so a change
#      that skips on a record without asking the token goes red here first. RED on main, which
#      keeps no token and skips the second turn end (runs=1).
fixture r qgp_repo qgp-stale-writer; out1=$(run_qg "$r")
[ -n "$(sed -n 2p "$r/.git/gate-sdd/quality-pass" 2>/dev/null)" ] && c0=ok || c0=no   # run 1 recorded a writer, or the case proves nothing
printf 'another-run\n' > "$r/.git/gate-sdd/quality-run"
out2=$(run_qg "$r"); err2=$(cat "$TMP/qerr"); n2=$(qgp_runs "$r"); out3=$(run_qg "$r"); n3=$(qgp_runs "$r")
case "$out1$out2$out3" in *"exit=0"*"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$err2" in *"another run has started or failed"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = okokok ] && [ "$n2$n3" = 22 ] && report "a pass recorded by a run that is no longer the latest is not skipped on" ok \
  || report "a pass recorded by a run that is no longer the latest is not skipped on" no "writer=$c0 passes=$c1 says-why=$c2 runs=$n2$n3 (want 22)"

# 342. #331 AC2 — a failure ends a pass already recorded by a run that started after it began.
#      Run A starts and holds; run B starts after it, passes and records; `bad.cfg` turns the tree
#      red; A fails. The next turn end must run, though B's record still matches the source and B
#      was the latest run to start. A takes its role from `a.role`, which it removes, so B and the
#      third run take the other branch. RED after T1, where a failure orders nothing: C skips.
fixture r qgp_repo qgp-race-fail-after
cat > "$r/check.sh" <<'EOF'
echo x >> ran.log
if [ -f a.role ]; then
  rm -f a.role; : > a.started
  i=0; while [ ! -f b.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
fi
[ ! -f bad.cfg ]
EOF
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
: > "$r/a.role"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.started" ] && c0=ok || c0=no
out_b=$(run_qg "$r"); [ -s "$r/.git/gate-sdd/quality-pass" ] && cr=ok || cr=no
: > "$r/bad.cfg"; : > "$r/b.done"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_b" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$out_a" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$cr$c1$c2$c3" = okokokokok ] && [ "$n" = 3 ] && report "a failure ends a pass a later-started run recorded before it" ok \
  || report "a failure ends a pass a later-started run recorded before it" no "a-held=$c0 b-recorded=$cr b-passes=$c1 a-blocks=$c2 next-blocks=$c3 runs=$n (want 3)"

# 343. #331 AC2 — the other order of finishing: A fails and finishes while B, started after it, is
#      still running, and B then passes. B's pass must not be recorded, so the next turn end runs.
#      B checks the tree before `bad.cfg` exists and A after, so the two disagree about one source.
#      RED after T1: the token still names B when B finishes, B records, and C skips.
fixture r qgp_repo qgp-race-fail-during
cat > "$r/check.sh" <<'EOF'
echo x >> ran.log
if [ -f a.role ]; then
  rm -f a.role; : > a.started
  i=0; while [ ! -f go.a ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
  [ ! -f bad.cfg ]; exit
fi
[ ! -f bad.cfg ] || exit 1
[ -f a.started ] || exit 0
: > b.started
i=0; while [ ! -f a.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
EOF
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
: > "$r/a.role"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-b" 2>&1; echo "exit=$?" >> "$TMP/qrace-b" ) &
qrace_b=$!
i=0; while [ ! -f "$r/b.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.started" ] && [ -f "$r/b.started" ] && c0=ok || c0=no
: > "$r/bad.cfg"; : > "$r/go.a"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
: > "$r/a.done"; wait "$qrace_b"; out_b=$(cat "$TMP/qrace-b")
rm -f "$r/a.started"; out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_a" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out_b" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = okokokok ] && [ "$n" = 3 ] && report "a failure that finishes first ends the pass of a run started after it" ok \
  || report "a failure that finishes first ends the pass of a run started after it" no "both-held=$c0 a-blocks=$c1 b-passes=$c2 next-blocks=$c3 runs=$n (want 3)"

# 344. #331 AC2 — a run that failed a validator and was then cut off has still failed. A fails its
#      first validator and hangs in its second until its deadline cuts it off; B, started after
#      it, is still running and passes once A has gone. A's budget is 5 s; tech.md is rewritten
#      with a 60 s one after A has read it, so B outlasts A's deadline without racing its own.
#      RED after T1: nothing orders a failure, the parent's block finds no record to remove, the
#      token still names B, B records, and C skips.
fixture r qgp_repo qgp-race-fail-cutoff
cat > "$r/check.sh" <<'EOF'
echo x >> ran.log
if [ -f a.role ]; then
  rm -f a.role; : > a.started
  i=0; while [ ! -f go.a ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  [ ! -f bad.cfg ] || { : > a.hang; exit 1; }
  exit 0
fi
[ ! -f bad.cfg ] || exit 1
[ -f a.started ] || exit 0
: > b.started
i=0; while [ ! -f a.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
EOF
printf '[ -f a.hang ] || exit 0\nrm -f a.hang\nexec sleep 20\n' > "$r/hang.sh"
printf -- '- Validators: sh check.sh, sh hang.sh\n- Source globs: *.txt\n- Validator budget: 5\n' > "$r/.steering/tech.md"
: > "$r/a.role"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
printf -- '- Validators: sh check.sh, sh hang.sh\n- Source globs: *.txt\n- Validator budget: 60\n' > "$r/.steering/tech.md"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-b" 2>&1; echo "exit=$?" >> "$TMP/qrace-b" ) &
qrace_b=$!
i=0; while [ ! -f "$r/b.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.started" ] && [ -f "$r/b.started" ] && c0=ok || c0=no
: > "$r/bad.cfg"; : > "$r/go.a"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
case "$out_a" in *"--- sh hang.sh (cut off at the deadline)"*) cc=ok ;; *) cc=no ;; esac   # A failed its first and was cut off in its second, or the case proves nothing
: > "$r/a.done"; wait "$qrace_b"; out_b=$(cat "$TMP/qrace-b")
rm -f "$r/a.started"; out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_a" in *"budget of 5 s"*"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out_b" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$cc$c1$c2$c3" = okokokokok ] && [ "$n" = 3 ] && report "a run cut off after a failed validator ends the pass of a run started after it" ok \
  || report "a run cut off after a failed validator ends the pass of a run started after it" no "both-held=$c0 a-reached-v2=$cc a-cut-off=$c1 b-passes=$c2 next-blocks=$c3 runs=$n (want 3)"

# 345. #331 AC2 — the same with no validator failed first: A's only validator hangs on the red
#      tree until the deadline cuts it off, so the only failure there is to order is the block the
#      parent builds. Pins the parent's half of Design step 3, which 344 cannot, since there the
#      child's half alone turns it green. RED after T1, and with the parent's token write
#      removed: C skips.
fixture r qgp_repo qgp-race-hang-cutoff
cat > "$r/check.sh" <<'EOF'
echo x >> ran.log
if [ -f a.role ]; then
  rm -f a.role; : > a.started
  i=0; while [ ! -f go.a ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  [ ! -f bad.cfg ] || exec sleep 20
  exit 0
fi
[ ! -f bad.cfg ] || exit 1
[ -f a.started ] || exit 0
: > b.started
i=0; while [ ! -f a.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
EOF
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n- Validator budget: 5\n' > "$r/.steering/tech.md"
: > "$r/a.role"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n- Validator budget: 60\n' > "$r/.steering/tech.md"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-b" 2>&1; echo "exit=$?" >> "$TMP/qrace-b" ) &
qrace_b=$!
i=0; while [ ! -f "$r/b.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.started" ] && [ -f "$r/b.started" ] && c0=ok || c0=no
: > "$r/bad.cfg"; : > "$r/go.a"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
: > "$r/a.done"; wait "$qrace_b"; out_b=$(cat "$TMP/qrace-b")
rm -f "$r/a.started"; out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_a" in *"budget of 5 s"*"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out_b" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = okokokok ] && [ "$n" = 3 ] && report "a run cut off with no failed validator ends the pass of a run started after it" ok \
  || report "a run cut off with no failed validator ends the pass of a run started after it" no "both-held=$c0 a-cut-off=$c1 b-passes=$c2 next-blocks=$c3 runs=$n (want 3)"

# 346. #331 AC2 — every failure orders the runs, not only a run's first. A fails its first
#      validator before B starts, then holds in its second; B starts, passes its first and holds;
#      `bad.cfg` turns the tree red; A's second fails and A finishes; then B passes. A's second
#      failure came after B started, so B's pass must not stand. RED after T1, and with only the
#      first failure written: the token names B again by then, B records, and C skips.
fixture r qgp_repo qgp-race-second-fail
cat > "$r/v1.sh" <<'EOF'
echo x >> ran.log
if [ -f a.role ]; then rm -f a.role; : > a.in-v2; exit 1; fi
[ ! -f bad.cfg ]
EOF
cat > "$r/v2.sh" <<'EOF'
if [ -f a.in-v2 ]; then
  rm -f a.in-v2; : > a.held
  i=0; while [ ! -f go.a ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
  [ ! -f bad.cfg ]; exit
fi
[ ! -f bad.cfg ] || exit 1
[ -f a.held ] || exit 0
: > b.started
i=0; while [ ! -f a.done ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i+1)); done
EOF
printf -- '- Validators: sh v1.sh, sh v2.sh\n- Source globs: *.txt\n' > "$r/.steering/tech.md"
: > "$r/a.role"
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-a" 2>&1; echo "exit=$?" >> "$TMP/qrace-a" ) &
qrace_a=$!
i=0; while [ ! -f "$r/a.held" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
( cd "$r" && sh hooks/quality-gate.sh > "$TMP/qrace-b" 2>&1; echo "exit=$?" >> "$TMP/qrace-b" ) &
qrace_b=$!
i=0; while [ ! -f "$r/b.started" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
[ -f "$r/a.held" ] && [ -f "$r/b.started" ] && c0=ok || c0=no
: > "$r/bad.cfg"; : > "$r/go.a"; wait "$qrace_a"; out_a=$(cat "$TMP/qrace-a")
: > "$r/a.done"; wait "$qrace_b"; out_b=$(cat "$TMP/qrace-b")
rm -f "$r/a.held"; out_c=$(run_qg "$r"); n=$(qgp_runs "$r")
case "$out_a" in *"--- sh v1.sh"*"--- sh v2.sh"*"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out_b" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
case "$out_c" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = okokokok ] && [ "$n" = 3 ] && report "a run's second failure ends the pass of a run started between its failures" ok \
  || report "a run's second failure ends the pass of a run started between its failures" no "both-held=$c0 a-failed-both=$c1 b-passes=$c2 next-blocks=$c3 runs=$n (want 3)"

# 347. #331 AC3 — a directory at the token path. `mv` onto a directory moves the file into it and
#      reports success, on BSD and GNU alike, so a run that wrote there unchecked would believe its
#      start recorded. Every write — a run's start, a failed validator, and the parent's block at a
#      cut-off — must leave the directory empty and record no pass, and the passing run must say
#      the pass could not be recorded and why. RED after T2: the start drops a file into it.
fixture r qgp_repo qgp-token-dir
printf 'echo x >> ran.log\n[ ! -f fail.cfg ] || exit 1\n[ ! -f hang.cfg ] || exec sleep 20\n' > "$r/check.sh"
printf -- '- Validators: sh check.sh\n- Source globs: *.txt\n- Validator budget: 3\n' > "$r/.steering/tech.md"
qd="$r/.git/gate-sdd/quality-run"; mkdir -p "$qd"
qd_empty() { for f in "$qd"/* "$qd"/.[!.]*; do [ -e "$f" ] && return 1; done; return 0; }
out1=$(run_qg "$r"); err1=$(cat "$TMP/qerr"); qd_empty && e1=ok || e1=no
[ -e "$r/.git/gate-sdd/quality-pass" ] && rec=yes || rec=no
out2=$(run_qg "$r"); n=$(qgp_runs "$r")
: > "$r/fail.cfg"; out3=$(run_qg "$r"); qd_empty && e3=ok || e3=no
rm -f "$r/fail.cfg"; : > "$r/hang.cfg"; out4=$(run_qg "$r"); qd_empty && e4=ok || e4=no; rm -f "$r/hang.cfg"
case "$out1$out2" in *"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$out3$out4" in *"exit=2"*"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err1" in *"could not be recorded"*".git/gate-sdd/quality-run"*"not a regular file"*) c3=ok ;; *) c3=no ;; esac
[ "$e1$e3$e4$c1$c2$c3" = okokokokokok ] && [ "$rec" = no ] && [ "$n" = 2 ] && report "a directory at the token path is left empty, records no pass, and is named" ok \
  || report "a directory at the token path is left empty, records no pass, and is named" no "empty-after-start=$e1 -fail=$e3 -cutoff=$e4 passes=$c1 blocks=$c2 names=$c3 record=$rec runs=$n (want 2) err=$(printf '%s' "$err1" | head -c 200)"

# 348. #331 AC3, #297 AC5 — a pass whose record cannot be moved into place costs the next turn end a
#      run, says so, and leaves no temp file behind. Case 247's read-only directory now fails at
#      the start token first, so this is the one case that reaches the record's own write: the
#      fixture's `mv` fails only on a last argument ending in /quality-pass. RED-CAPABLE under
#      "the record write ignores mv's status", which neither names the failure nor removes its
#      temp file (names=no left=yes).
fixture r qgp_repo qgp-record-mv
mkdir -p "$TMP/qgp-mvfail"; printf '#!/bin/sh\nfor a; do :; done\ncase "$a" in */quality-pass) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v mv)" > "$TMP/qgp-mvfail/mv"; chmod +x "$TMP/qgp-mvfail/mv"
out1=$( PATH="$TMP/qgp-mvfail:$PATH"; export PATH; run_qg "$r" ); err1=$(cat "$TMP/qerr")
out2=$( PATH="$TMP/qgp-mvfail:$PATH"; export PATH; run_qg "$r" ); n=$(qgp_runs "$r")
left=no; for f in "$r/.git/gate-sdd"/quality-pass* "$r/.git/gate-sdd"/quality-run.*; do [ -e "$f" ] && left=yes; done
case "$out1$out2" in *"exit=0"*"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$err1" in *"could not be recorded at"*"quality-pass, so the next turn end runs them again"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = okok ] && [ "$n" = 2 ] && [ "$left" = no ] && report "a pass record that cannot be moved into place runs again next turn, says so, and leaves nothing" ok \
  || report "a pass record that cannot be moved into place runs again next turn, says so, and leaves nothing" no "passes=$c1 names=$c2 runs=$n (want 2) left=$left err=$(printf '%s' "$err1" | head -c 200)"

# 349. #331 AC3 — a token that can be neither written nor removed. After a pass, the record's
#      directory is made read-only and the source turns red: the run cannot record its start or
#      its failure, and cannot remove the token, which still names the run that passed. It blocks
#      on the red tree, and says at its start and in its block that a pass may still be skipped
#      on, naming the record it could not remove as qg_block does; then a run cut off at its
#      deadline says the same in the parent's block. RED-CAPABLE under "ignore a token that
#      cannot be written", which says none of it.
fixture r qgp_repo qgp-token-stuck; run_qg "$r" >/dev/null; chmod 555 "$r/.git/gate-sdd" 2>/dev/null
if ( : > "$r/.git/gate-sdd/probe" ) 2>/dev/null; then
  rm -f "$r/.git/gate-sdd/probe"; chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  note_skip "qg/stuck-token" "permissions not enforced here (running as root?)"
else
  echo RED >> "$r/src.txt"; out=$(run_qg "$r"); err=$(cat "$TMP/qerr")
  printf -- '- Validators: sh -c "exec sleep 20"\n- Source globs: *.txt\n- Validator budget: 3\n' > "$r/.steering/tech.md"
  out2=$(run_qg "$r"); err2=$(cat "$TMP/qerr")
  chmod 755 "$r/.git/gate-sdd" 2>/dev/null
  case "$out$out2" in *"exit=2"*"exit=2"*) c1=ok ;; *) c1=no ;; esac
  case "$err" in *"start could not be recorded at"*"could not be removed, so a pass an earlier run records may still be skipped on"*) c2=ok ;; *) c2=no ;; esac
  case "$err" in *"RAN-RED"*"This failure could not be recorded at"*"may still be skipped on at the next turn end"*"last pass record at"*"could not be removed"*) c3=ok ;; *) c3=no ;; esac
  case "$err2" in *"budget of 3 s"*"This failure could not be recorded at"*"quality-run"*) c4=ok ;; *) c4=no ;; esac
  [ "$c1$c2$c3$c4" = okokokok ] && report "a token that can be neither written nor removed is named at the start and in both halves' blocks" ok \
    || report "a token that can be neither written nor removed is named at the start and in both halves' blocks" no "blocks=$c1 start-names=$c2 child-block-names=$c3 parent-block-names=$c4 err=$(printf '%s' "$err" | head -c 300)"
fi

# 350. #331 AC3 — a token that cannot be written is removed, so it names no run and the next turn
#      end runs. The fixture's `mv` fails only on a last argument ending in /quality-run. After a
#      pass, a run with that `mv` cannot record its start: it passes, removes the token, says why,
#      and leaves no temp file; then a red run with the same `mv` cannot record its failure,
#      blocks, and removes the token again. RED-CAPABLE under "a drop that does not remove":
#      the token naming the first run survives (token=yes).
fixture r qgp_repo qgp-token-mv; run_qg "$r" >/dev/null
mkdir -p "$TMP/qgp-mvtok"; printf '#!/bin/sh\nfor a; do :; done\ncase "$a" in */quality-run) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v mv)" > "$TMP/qgp-mvtok/mv"; chmod +x "$TMP/qgp-mvtok/mv"
echo two >> "$r/src.txt"
out1=$( PATH="$TMP/qgp-mvtok:$PATH"; export PATH; run_qg "$r" ); err1=$(cat "$TMP/qerr")
[ -e "$r/.git/gate-sdd/quality-run" ] && t1=yes || t1=no
printf 'another-run\n' > "$r/.git/gate-sdd/quality-run"; echo RED >> "$r/src.txt"
out2=$( PATH="$TMP/qgp-mvtok:$PATH"; export PATH; run_qg "$r" ); err2=$(cat "$TMP/qerr")
[ -e "$r/.git/gate-sdd/quality-run" ] && t2=yes || t2=no
left=no; for f in "$r/.git/gate-sdd"/quality-run.*; do [ -e "$f" ] && left=yes; done
case "$out1$out2" in *"exit=0"*"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err1" in *"start could not be recorded at"*"could not be moved into place"*) c2=ok ;; *) c2=no ;; esac
case "$err2" in *RAN-RED*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = okokok ] && [ "$t1$t2$left" = nonono ] && report "a token that cannot be written is removed, at a run's start and at its failure" ok \
  || report "a token that cannot be written is removed, at a run's start and at its failure" no "verdicts=$c1 names=$c2 ran-red=$c3 token-after-start=$t1 token-after-fail=$t2 left=$left err=$(printf '%s' "$err1" | head -c 200)"

suite_file_ran quality-gate-committed-work
