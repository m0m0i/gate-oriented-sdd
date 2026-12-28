# --- assets/check-unreviewed-work.sh, the layer with no working tree (#26) --------
#
# The hook above is a fast local signal and it can be switched off. This is the same question
# asked where the author cannot stand somewhere else: a pull request has no HEAD to move. It
# takes the head branch and head commit as arguments because that is what the event carries —
# `actions/checkout` leaves a PR on a detached merge ref, so a checker reading `HEAD` would be
# asking about a commit that exists nowhere else.

uw_repo() {  # <name> [<open tasks on 9-feature, default 1>]
  fixture _r make_repo "$1" "${2:-1}"
  mkdir -p "$_r/scripts"
  cp "$ROOT/assets/check-unreviewed-work.sh" "$_r/scripts/"
  echo "$_r"
}
run_uw() { _d=$1; shift; ( cd "$_d" || exit 9; sh scripts/check-unreviewed-work.sh "$@" 2>"$TMP/uwerr"; echo "exit=$?" ) }

# 84. A head branch carrying finished, unreviewed work fails the check.
fixture r uw_repo uw-unreviewed 0
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"9-feature"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work fails a pull request carrying an unreviewed spec" ok \
  || report "check-unreviewed-work fails a pull request carrying an unreviewed spec" no "exit=$c1 names-branch=$c2"

# 85. THE POINT OF THIS LAYER. The same repository, with HEAD parked somewhere else entirely,
#     and the branch and commit supplied the way the pull-request event supplies them. Moving
#     HEAD is what silences the hook; it must do nothing here.
fixture r uw_repo uw-detached 1; park_spec "$r" 12-parked 0
tip=$( cd "$r" && git rev-parse 12-parked )
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_uw "$r" 12-parked "$tip"); err=$(cat "$TMP/uwerr")
# The exit code alone is not enough here: a missing script also exits non-zero, so this case
# would have reported a pass against a checker that did not exist.
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"12-parked"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work cannot be satisfied by moving HEAD" ok \
  || report "check-unreviewed-work cannot be satisfied by moving HEAD" no "exit=$c1 names-branch=$c2 ($out)"

# 86. A reviewed head branch passes.
fixture r uw_repo uw-clean 1; park_spec "$r" 12-parked 0 CLEAN
tip=$( cd "$r" && git rev-parse 12-parked )
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_uw "$r" 12-parked "$tip")
case "$out" in *"exit=0"*) report "check-unreviewed-work passes a reviewed branch" ok ;;
                        *) report "check-unreviewed-work passes a reviewed branch" no "$out — $(cat "$TMP/uwerr")" ;; esac

# 87. A head branch with no spec passes — most pull requests in most projects — but it must
#     say what it examined. "Nothing to check" and "checked, clean" sharing one sentence is
#     #16's shape and the thing #39 is open about.
fixture r uw_repo uw-nospec 1
( cd "$r" && git checkout -q -b bookkeeping ) >/dev/null 2>&1
out=$(run_uw "$r"); said=$(printf '%s' "$out" | sed 's/exit=[0-9]*//')
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$said" in *"no spec"*|*"bookkeeping"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work passes a spec-less branch, and says so" ok \
  || report "check-unreviewed-work passes a spec-less branch, and says so" no "exit=$c1 said=$c2 out=$out"

# 88. It must FAIL, not skip, when it cannot find gate-lib.sh. A guard that cannot ask its
#     question and reports success is the bug this whole spec is about, one layer out.
fixture r uw_repo uw-nolib 0; rm -f "$r/hooks/gate-lib.sh"
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=0"*) c1=no ;; *) c1=ok ;; esac
case "$err" in *gate-lib*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work fails rather than skips without gate-lib.sh" ok \
  || report "check-unreviewed-work fails rather than skips without gate-lib.sh" no "nonzero=$c1 names-lib=$c2"

# 89. And with the RIGHT diagnosis when the library is there but predates the function — the
#     state every project installed before this shipped is in. Case 29 is the same failure for
#     the same reason: a correct diagnosis sends the author to re-copy the hook, a wrong one
#     sends them to edit a spec that is fine.
fixture r uw_repo uw-oldlib 0
cat > "$r/hooks/gate-lib.sh" <<'OLDLIB'
gate_pass() { printf '{}\n'; exit 0; }
gate_block() { printf '%s\n' "$1" >&2; exit 2; }
gate_steering_value() { sed -n "s/^ *- *$2: *//p" "$1" 2>/dev/null | head -1; }
OLDLIB
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=0"*) c1=no ;; *) c1=ok ;; esac
case "$err" in *"gate_spec_review_state"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"re-copy"*|*"Re-copy"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "check-unreviewed-work names a gate-lib.sh that predates the shared question" ok \
  || report "check-unreviewed-work names a gate-lib.sh that predates the shared question" no "nonzero=$c1 names-fn=$c2 says-recopy=$c3"

# 95. A head commit this clone cannot see must FAIL, not pass as "no spec".
#
# The checker's test was `git cat-file -e "$sha:$spec"`, which fails for two unrelated reasons
# — the commit exists and has no spec, and the commit is not here at all — and reading the
# second as the first passed every pull request while printing a success sentence. A third
# reason, an object that is not here, is #191 and case 199. The live trigger is the default
# `actions/checkout`: on a pull_request event with fetch-depth 1 only the merge commit is
# fetched and head.sha is absent, so the whole layer would have been a no-op wherever the
# init instruction's `fetch-depth: 0` was not followed. A force-push reproduces it with full
# history. Both READMEs describe this layer as the one that cannot be stepped around.
fixture r uw_repo uw-nosha 0
out=$(run_uw "$r" 9-feature deadbeefdeadbeefdeadbeefdeadbeefdeadbeef); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=0"*) c1=no ;; *) c1=ok ;; esac
case "$err" in *"cannot resolve"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"fetch-depth"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "check-unreviewed-work fails on a head commit it cannot see" ok \
  || report "check-unreviewed-work fails on a head commit it cannot see" no "nonzero=$c1 says-why=$c2 names-remedy=$c3"

# 184. #233 — run by hand with no arguments on a branch a tag shadows. The default name came from
#      `rev-parse --abbrev-ref HEAD`, which lengthens to `heads/12-parked`, so the checker said
#      the branch "carries no spec" and exited 0 over a finished, unreviewed one. CI passes both
#      arguments from the event and never reached this; a person checking their own branch did.
fixture r uw_repo uw-tagshadow 1; park_spec "$r" 12-parked 0
( cd "$r" && git tag 12-parked 12-parked && git checkout -q 12-parked ) >/dev/null 2>&1
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work by hand names a branch a tag shadows by its own name" ok \
  || report "check-unreviewed-work by hand names a branch a tag shadows by its own name" no "exit=$c1 names-branch=$c2 ($out)"

# 185. #233 — the branch name given alone, with a tag of the same name at another commit. The
#      commit came from resolving the bare name, which takes the tag first, so the checker read
#      `main`'s tree in the branch's place and said it carried no spec.
fixture r uw_repo uw-tagelsewhere 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git tag 12-parked main ) >/dev/null 2>&1
out=$(run_uw "$r" 12-parked); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work reads a named branch's own tip, not a tag's" ok \
  || report "check-unreviewed-work reads a named branch's own tip, not a tag's" no "exit=$c1 names-branch=$c2 ($out)"

# 199. #191 AC3 and AC5 — the checker carried its own copy of the test, in front of the library
#      call: `git cat-file -e "$sha:$spec"`, and on any non-zero status "carries no spec … nothing
#      else examined" with exit 0. The issue's triage said the checker reads through the library,
#      which is true of every line after that one. Two fixtures, one reading: a tip whose tree
#      names a spec nobody wrote, and a tip whose own tree nobody wrote. Case 95 is the same
#      sentence refused for a commit that is not here; this is an object that is not.
#
#      RED-CAPABLE under the named mutation "anything but named is no spec": the checker's test
#      written `if ! gate_tree_names "$sha" "$spec"; then`. Run, not reasoned: it takes the tree
#      half red, leaves the blob half green as in case 198, and touches no other case.
fixture r uw_repo uw-objgone 0
unget_blob "$r" 9-feature .specs/9-feature/spec.md && c0=ok || c0=no
tip=$( cd "$r" && git rev-parse 9-feature )
out=$(run_uw "$r" 9-feature "$tip"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  9-feature — its spec cannot be read"*) c2=ok ;; *) c2=no ;; esac
case "$out" in *"carries no spec"*) c3=no ;; *) c3=ok ;; esac

fixture r uw_repo uw-treegone 0
unget_tree "$r" 9-feature && c4=ok || c4=no
tip=$( cd "$r" && git rev-parse 9-feature )
out=$(run_uw "$r" 9-feature "$tip"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c5=ok ;; *) c5=no ;; esac
case "$err" in *"  9-feature — its spec cannot be read"*) c6=ok ;; *) c6=no ;; esac
[ "$c0$c1$c2$c3$c4$c5$c6" = "okokokokokokok" ] \
  && report "check-unreviewed-work fails on a spec git cannot get, rather than saying there is none" ok \
  || report "check-unreviewed-work fails on a spec git cannot get, rather than saying there is none" no \
     "blob: fixture=$c0 exit=$c1 says-unreadable=$c2 not-no-spec=$c3; tree: fixture=$c4 exit=$c5 says-unreadable=$c6 ($out)"

# 200. #191 AC8 — a gate-lib.sh without the reader, under this checker. Case 89 is the same
#      guard for the question itself. Unlike #233's two readers, which sit on by-hand paths and
#      got no guard, this one is on the path CI takes. Against a library that predates the
#      reader the checker's own call is a command not found, 127 is not the status it reads as
#      "no spec", and a branch with none goes on to "holds no finished, unreviewed work", a
#      sentence that claims a check.
#
#      The fixture takes the reader out of the current library, as case 190 does, which is a
#      harsher state than an old library: `_gate_read` calls the reader too. The second half
#      holds `_gate_read` to its own contract there, since a project's own script may source
#      the library with no guard of its own: anything that is not "named" or "read, and not
#      named" is a 2. Before that mapping the 127 reached gate_spec_review_state, which reads
#      any status but 1 and 2 as a spec it read, and this fixture's finished, unreviewed branch
#      passed.
fixture r uw_repo uw-noreader 0
python3 - "$r" gate_tree_names <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh")
src = p.read_text()
i = src.index(sys.argv[2] + "() {")
j = src.index("\n}\n", i) + 3
p.write_text(src[:i] + src[j:])
PYEOF
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"gate_tree_names"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"re-copy"*|*"Re-copy"*) c3=ok ;; *) c3=no ;; esac
rd=$( cd "$r" && . hooks/gate-lib.sh && _gate_read HEAD .specs/9-feature/spec.md >/dev/null 2>&1; echo "$?" )
[ "$rd" = 2 ] && c4=ok || c4=no
[ "$c1$c2$c3$c4" = "okokokok" ] && report "check-unreviewed-work names a gate-lib.sh that predates the tree reader" ok \
  || report "check-unreviewed-work names a gate-lib.sh that predates the tree reader" no "exit=$c1 names-fn=$c2 says-recopy=$c3 read-status=$c4 ($rd)"

# 365. #316 AC3 — the three reproduction shapes, under the check CI runs. Each pull request's head
#      is passed the way the event passes it, two arguments, with HEAD parked on `main`. The check
#      read `.specs/<head ref>/spec.md`, printed "carries no spec … nothing else examined", and
#      exited 0 on all three.
c=''
for shape in "feature/12-x 12-x .specs/12-x" "12-xx 12-x .specs/12-x" "12-x 12-x .specs/_archive/12-x"; do
  set -- $shape
  fixture r uw_repo "uw-off-$(printf '%s' "$1" | tr '/' '-')" 1; spec_off_name "$r" "$1" "$2"
  [ "$3" = .specs/12-x ] || ( cd "$r" && mkdir -p .specs/_archive && git mv .specs/12-x .specs/_archive/12-x \
    && git commit -qm "archived on its own branch" ) >/dev/null 2>&1
  tip=$( cd "$r" && git rev-parse "refs/heads/$1" ); ( cd "$r" && git checkout -q main ) >/dev/null 2>&1
  out=$(run_uw "$r" "$1" "$tip"); err=$(cat "$TMP/uwerr")
  case "$out" in *"exit=1") c="$c ok" ;; *) c="$c no:$1:exit" ;; esac
  case "$err" in *"  $1 — $3/spec.md: every task is ticked and no reviewer receipt exists"*"$3/.review-receipt"*) c="$c ok" ;; *) c="$c no:$1:names" ;; esac
done
case "$c" in *no*) report "check-unreviewed-work fails each reproduction shape of a spec not named for its branch" no "$c ($out)" ;;
               *) report "check-unreviewed-work fails each reproduction shape of a spec not named for its branch" ok ;; esac

# 366. #316 AC3 — the third argument, the event's `pull_request.base.sha`. The merge base is taken
#      against it rather than against the candidate list: here local `main` has merged the spec
#      branch, so the list would answer with a base that already holds the spec and the head would
#      add nothing against it. The base the pull request names does not.
fixture r uw_repo uw-off-base 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git checkout -q main && git tag prbase main && git merge -q feature/12-x ) >/dev/null 2>&1
tip=$( cd "$r" && git rev-parse feature/12-x ); pb=$( cd "$r" && git rev-parse prbase )
out=$(run_uw "$r" feature/12-x "$tip"); c1=$out
out=$(run_uw "$r" feature/12-x "$tip" "$pb"); err=$(cat "$TMP/uwerr")
case "$c1" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *"exit=1") c2=ok ;; *) c2=no ;; esac
case "$err" in *"  feature/12-x — .specs/12-x/spec.md: every task is ticked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "check-unreviewed-work measures the head against the base the pull request names" ok \
  || report "check-unreviewed-work measures the head against the base the pull request names" no "two-args-against-merged-main=$c1 three-args-exit=$c2 names=$c3 ($out)"

# 367. #316 — the base argument is an assertion about a repository this process has not checked, as
#      the head commit is (case 95), and a base it cannot resolve fails rather than falling back to
#      a reading the event did not ask for.
fixture r uw_repo uw-off-nobase 1
( cd "$r" && git checkout -q -b bookkeeping ) >/dev/null 2>&1
tip=$( cd "$r" && git rev-parse bookkeeping )
out=$(run_uw "$r" bookkeeping "$tip" deadbeefdeadbeefdeadbeefdeadbeefdeadbeef); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1") c1=ok ;; *) c1=no ;; esac
case "$err" in *"cannot resolve base commit"*"fetch-depth"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work fails on a base commit it cannot see" ok \
  || report "check-unreviewed-work fails on a base commit it cannot see" no "exit=$c1 says-why=$c2 ($out)"

# 368. #316 AC6, CI — a head whose specs git cannot list fails, saying so. Case 355's damage.
fixture r uw_repo uw-off-listfail 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git checkout -q main && t=$(git rev-parse main:.specs) \
  && rm -f ".git/objects/$(printf '%s' "$t" | cut -c1-2)/$(printf '%s' "$t" | cut -c3-)" \
  && ! git cat-file -e "$t" ) >/dev/null 2>&1 && c0=ok || c0=no
tip=$( cd "$r" && git rev-parse feature/12-x )
out=$(run_uw "$r" feature/12-x "$tip"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1") c1=ok ;; *) c1=no ;; esac
case "$err" in *"could not list the specs"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = "okokok" ] && report "check-unreviewed-work fails a head whose specs git cannot list" ok \
  || report "check-unreviewed-work fails a head whose specs git cannot list" no "fixture=$c0 exit=$c1 says-why=$c2 ($out)"

# 369. #316 — a gate-lib.sh without gate_branch_specs, under this checker: case 200's guard for the
#      reader this spec added. Against an older library the call is a command not found, the list
#      comes back empty, and a head carrying a spec not named for it goes on to "carries no spec".
fixture r uw_repo uw-off-oldlib 1; spec_off_name "$r" feature/12-x 12-x
python3 - "$r" gate_branch_specs <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh")
src = p.read_text()
i = src.index(sys.argv[2] + "() {")
j = src.index("\n}\n", i) + 3
p.write_text(src[:i] + src[j:])
PYEOF
out=$(run_uw "$r"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1") c1=ok ;; *) c1=no ;; esac
case "$err" in *"gate_branch_specs"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"re-copy"*|*"Re-copy"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "check-unreviewed-work names a gate-lib.sh that predates gate_branch_specs" ok \
  || report "check-unreviewed-work names a gate-lib.sh that predates gate_branch_specs" no "exit=$c1 names-fn=$c2 says-recopy=$c3 ($out)"

# 370. #316 AC5, CI — a head that moves a spec the base carries adds none, and passes saying what it
#      examined: case 87's sentence, not a success it did not earn.
fixture r uw_repo uw-off-sweep 1
( cd "$r" && git checkout -q -b sweep main && mkdir -p .specs/_archive && git mv .specs/9-feature .specs/_archive/9-feature \
  && echo sweepwork >> src/main.txt && git commit -qam "archive, and some source" && git checkout -q main ) >/dev/null 2>&1
tip=$( cd "$r" && git rev-parse sweep )
out=$(run_uw "$r" sweep "$tip")
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *"carries no spec"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work passes a head that only moves a spec the base carries" ok \
  || report "check-unreviewed-work passes a head that only moves a spec the base carries" no "exit=$c1 says-no-spec=$c2 ($out)"

# 373. #316 review round 1, HIGH 1 — git's rename pairing is not a definition of "added". A branch
#      that deletes a spec the base carries and adds a finished look-alike under another name: `-M`
#      pairs the two at git's 50% similarity, and every spec shares the template's headings, so the
#      diff said "renamed", `--diff-filter=A` dropped the new spec, and the gate and CI passed.
#      c0 asserts the pairing really happens here, or the case would prove nothing.
fixture r uw_repo lookalike 1
( cd "$r" && git checkout -q main && git branch -qD 9-feature && git checkout -q -b feature/40-new main && mkdir -p .specs/40-new \
  && sed 's/9-feature/40-new/; s/- \[ \] T1/- [x] T1/' .specs/9-feature/spec.md > .specs/40-new/spec.md \
  && git rm -rq .specs/9-feature && echo work >> src/main.txt && git add .specs src \
  && git commit -qm "replace a shipped spec with a look-alike" ) >/dev/null 2>&1
case "$( cd "$r" && git diff -M --name-status main HEAD -- .specs/ )" in R*) c0=ok ;; *) c0=no ;; esac
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2") c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/40-new/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
tip=$( cd "$r" && git rev-parse HEAD )
out=$(run_uw "$r" feature/40-new "$tip"); uerr=$(cat "$TMP/uwerr")
case "$out" in *"exit=1") c3=ok ;; *) c3=no ;; esac
case "$uerr" in *".specs/40-new/spec.md: every task is ticked"*) c4=ok ;; *) c4=no ;; esac
[ "$c0$c1$c2$c3$c4" = "okokokokok" ] && report "a new spec git would pair with a deleted look-alike is still the branch's own" ok \
  || report "a new spec git would pair with a deleted look-alike is still the branch's own" no "paired=$c0 gate-exit=$c1 gate-names=$c2 ci-exit=$c3 ci-names=$c4 ($out)"

# 374. #316 review round 1, HIGH 2 — a local `main` ahead of `origin/main`, holding two merged and
#      reviewed specs: merges not yet pushed, or a fork whose `origin` is never synced. Measured from
#      `origin/main` alone, both specs became `main`'s own and each receipt read stale at the merge
#      tip, so the gate blocked on `main`, on a branch cut from it, and named `main` from elsewhere.
#      The merge base is taken against every candidate, so all three are silent, as before #316.
fixture r make_repo lagbase 1
( cd "$r" && git checkout -q main && git update-ref refs/remotes/origin/main main ) >/dev/null 2>&1
park_spec "$r" 12-a 0 CLEAN
# 13-b by hand, at its own file: park_spec appends the same line to src/main.txt on every branch,
# so two of them merge to the same content, and neither receipt would read stale at the merge.
( cd "$r" && git checkout -q -b 13-b main && mkdir -p .specs/13-b \
  && printf '# Spec: b\n- Slug: 13-b   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/13-b/spec.md \
  && echo b > src/b.txt && git add .specs src && git commit -qm "13-b work" \
  && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(git rev-parse HEAD)" > .specs/13-b/.review-receipt \
  && git add .specs && git commit -qm "13-b receipt" ) >/dev/null 2>&1
( cd "$r" && git checkout -q main && git merge -q 12-a && git merge -q --no-ff -m "merge 13-b" 13-b ) >/dev/null 2>&1
out=$(run_gate "$r"); e1=$(cat "$TMP/err")
case "$out" in *"exit=0") c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q -b 14-c && echo more >> src/main.txt && git commit -qam "work off local main" ) >/dev/null 2>&1
out=$(run_gate "$r"); e2=$(cat "$TMP/err")
case "$out" in *"exit=0") c2=ok ;; *) c2=no ;; esac
( cd "$r" && git checkout -q 9-feature ) >/dev/null 2>&1
out=$(run_gate "$r"); e3=$(cat "$TMP/err")
case "$out" in *"exit=0") c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a local main ahead of origin/main with reviewed merges is not blocked" ok \
  || report "a local main ahead of origin/main with reviewed merges is not blocked" no "on-main=$c1 cut-from-main=$c2 scan=$c3 ($e1 | $e2 | $e3)"

# 375. #316 review round 1, HIGH 3 — CI with no base to measure against. A two-argument workflow in a
#      repository whose default branch is neither `main` nor `master`, with no `origin/HEAD`, resolves
#      no candidate; the check then printed that the head adds no spec, and exited 0, without having
#      asked. A pull request always has a base, so it fails and names the missing argument.
fixture r uw_repo uw-nobase 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git branch -m main trunk ) >/dev/null 2>&1
tip=$( cd "$r" && git rev-parse feature/12-x )
out=$(run_uw "$r" feature/12-x "$tip"); err=$(cat "$TMP/uwerr")
case "$out" in *"exit=1") c1=ok ;; *) c1=no ;; esac
case "$err" in *"no base"*"base.sha"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "check-unreviewed-work fails when it has no base to measure the head against" ok \
  || report "check-unreviewed-work fails when it has no base to measure the head against" no "exit=$c1 says-why=$c2 ($out)"

# 376. #316 review round 1, LOW — the digest has no channel to block on, but it must not say "no spec"
#      when git could not list the specs. Case 355's damage.
fixture r make_repo dg-listfail 1; spec_off_name "$r" feature/12-x 12-x
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && t=$(git rev-parse main:.specs) \
  && rm -f ".git/objects/$(printf '%s' "$t" | cut -c1-2)/$(printf '%s' "$t" | cut -c3-)" ) >/dev/null 2>&1
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in *"has no spec directory"*) c1=no ;; *) c1=ok ;; esac
case "$(cat "$TMP/dgout")" in *"could not be listed"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "the digest does not deny a spec it could not list" ok \
  || report "the digest does not deny a spec it could not list" no "no-denial=$c1 says-why=$c2 ($(grep -F 'active branch' "$TMP/dgout"))"

# 201. #191 — the class rather than the instance. `git cat-file -e <ref>:<path>` asks whether an
#      object is here, and each of the three sites this spec changed used it to ask whether a
#      tree names a path. Cases 192–200 pin those sites; this one goes red at the fourth, before
#      it ships. Outside whole-line comments, the test may appear in the shipped shell only on
#      gate_work_reached_base's two lines. There a failure leaves the shipped-work skip unfired,
#      which is the safe direction, and it is #182's function, which #191 left alone.
#
#      The exemption is held to exactly those two lines, so it cannot outlive them: whoever
#      moves them to the tree reader deletes it here in the same change. Whole-line comments are
#      skipped for case 189's reason, and a trailing comment is not stripped, for that case's
#      other reason. The matcher is exercised on known lines first, and awk's own status is read,
#      so a broken pattern or an empty file list cannot report ok having checked nothing.
object_test_reads() {  # <file>... — prints file:line: text for each `cat-file -e` outside a comment line
  awk '!/^[[:space:]]*#/ && /cat-file[[:space:]]+-e/ { print FILENAME ":" FNR ": " $0 }' "$@"
}
object_test_kept='hooks/gate-lib\.sh:[0-9]+: .*git cat-file -e "\$_wbase:\$_w(live|arch)"'
printf '%s\n' 'git cat-file -e "HEAD:$spec" 2>/dev/null || return 0' \
  'if ! git cat-file -e "$sha:$spec" 2>/dev/null; then' \
  'echo "see #16"; git cat-file  -e "$1:$2" || return 1  # trailing' > "$TMP/objneedle-hit.sh"
printf '%s\n' '# git cat-file -e "HEAD:$spec" 2>/dev/null || return 0' '    # was `git cat-file -e`' \
  't=$(git cat-file -t "$id")' '_tn=$(git ls-tree --full-tree "$1" -- "$2")' > "$TMP/objneedle-miss.sh"
n_hit=$(object_test_reads "$TMP/objneedle-hit.sh" | wc -l | tr -d ' ')
n_miss=$(object_test_reads "$TMP/objneedle-miss.sh" | wc -l | tr -d ' ')
reads=$(object_test_reads "$ROOT"/hooks/*.sh "$ROOT"/assets/*.sh); rc=$?
kept=$(printf '%s\n' "$reads" | grep -cE "$object_test_kept")
extra=$(printf '%s\n' "$reads" | grep -vE "$object_test_kept")
if [ "$n_hit$n_miss" != 30 ]; then
  report "no shipped shell asks for an object when it means a tree" no "matcher self-test: $n_hit of 3 hits, $n_miss of 0 misses"
elif [ "$rc" -ne 0 ]; then
  report "no shipped shell asks for an object when it means a tree" no "awk exited $rc, so nothing was read"
elif [ -n "$extra" ]; then
  report "no shipped shell asks for an object when it means a tree" no "$(printf '%s' "$extra" | sed "s|$ROOT/||" | tr '\n' ';')"
elif [ "$kept" -ne 2 ]; then
  report "no shipped shell asks for an object when it means a tree" no "the exemption names gate_work_reached_base's two lines and matched $kept; if they moved to the tree reader, delete the exemption"
else
  report "no shipped shell asks for an object when it means a tree" ok
fi

# 461. #176 AC5 — a review state check_current_branch has no arm for blocks the turn and names
#      the state. The scan and CI block on it already, through gate_review_state_sentence's
#      default arm. Every real state has an arm, so the fixture's library is given one that has
#      none. RED-CAPABLE under "delete the `*)` arm in check_current_branch".
fixture r make_repo unknownstate 0
printf '\ngate_spec_review_state() { printf %%s some-new-state; }\n' >> "$r/hooks/gate-lib.sh"
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"'some-new-state'"*"does not recognise"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a review state the current-branch reader has no arm for blocks" ok \
  || report "a review state the current-branch reader has no arm for blocks" no "exit=$c1 json=$c2 names-state=$c3 ($out)"

# 462. #232 AC1, AC3 — the staleness diff reads git's status, not whether it printed anything.
#      `:(globs)` is one letter off `:(glob)`: git exits 128 with nothing on stdout, and nothing
#      was read as "no reviewable source moved", so a receipt behind a source change passed. The
#      control is `:(glob)` with a documentation-only commit after the receipt: the diff runs,
#      succeeds, and the gate stays silent.
#      RED-CAPABLE under "discard the diff's status in gate_spec_review_state", and the message
#      half under "delete the `uncompared=*` arm in check_current_branch".
fixture r make_repo badglobstale 0 ':(globs)src/**/*.txt'
printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(cd "$r" && git rev-parse HEAD)" > "$r/.specs/9-feature/.review-receipt"
( cd "$r" && echo three >> src/main.txt && git commit -qam more ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"could not compare"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"- Source globs:"*) c4=ok ;; *) c4=no ;; esac
case "$err" in *"Invalid pathspec magic 'globs'"*) c5=ok ;; *) c5=no ;; esac
fixture r make_repo goodglobcurrent 0 ':(glob)src/**/*.txt'
printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(cd "$r" && git rev-parse HEAD)" > "$r/.specs/9-feature/.review-receipt"
( cd "$r" && echo note > NOTES.md && git add NOTES.md && git commit -qm docs ) >/dev/null 2>&1
ctl=$(run_gate "$r")
case "$ctl" in *"exit=0"*) c6=ok ;; *) c6=no ;; esac
[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] && report "a Source globs value git rejects blocks a receipt it cannot compare" ok \
  || report "a Source globs value git rejects blocks a receipt it cannot compare" no "exit=$c1 json=$c2 says-uncompared=$c3 names-line=$c4 git-reason=$c5 control-silent=$c6 ($out)"

# 463. #232 AC2, AC3 — the same receipt read from another branch by the scan, and by
#      check-unreviewed-work.sh. Both name the branch and say the comparison could not be made;
#      under `:(glob)` with no source change after the receipt, both stay silent.
#      RED-CAPABLE under "discard the diff's status in gate_spec_review_state", and the message
#      half under "delete the `uncompared=*` arm in gate_review_state_sentence".
fixture r make_repo badglobscan 1 ':(globs)src/**/*.txt'; mkdir -p "$r/scripts"
cp "$ROOT/assets/check-unreviewed-work.sh" "$r/scripts/"
park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q 12-parked && echo more >> src/main.txt && git commit -qam more \
  && git checkout -q 9-feature ) >/dev/null 2>&1
tip=$( cd "$r" && git rev-parse 12-parked )
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — git could not compare"*"Invalid pathspec magic 'globs'"*) c2=ok ;; *) c2=no ;; esac
uw=$(run_uw "$r" 12-parked "$tip"); uwerr=$(cat "$TMP/uwerr")
case "$uw" in *"exit=1"*) c3=ok ;; *) c3=no ;; esac
case "$uwerr" in *"12-parked — git could not compare"*"- Source globs:"*) c4=ok ;; *) c4=no ;; esac
fixture r make_repo goodglobscan 1 ':(glob)src/**/*.txt'; mkdir -p "$r/scripts"
cp "$ROOT/assets/check-unreviewed-work.sh" "$r/scripts/"
park_spec "$r" 12-parked 0 CLEAN
tip=$( cd "$r" && git rev-parse 12-parked )
ctl=$(run_gate "$r"); ctluw=$(run_uw "$r" 12-parked "$tip")
case "$ctl$ctluw" in *"exit=0"*"exit=0"*) c5=ok ;; *) c5=no ;; esac
[ "$c1$c2$c3$c4$c5" = "okokokokok" ] && report "the scan and the CI check block a receipt git could not compare" ok \
  || report "the scan and the CI check block a receipt git could not compare" no "scan=$c1 scan-says=$c2 ci=$c3 ci-says=$c4 controls-silent=$c5 ($out | $uw $uwerr)"

suite_file_ran unreviewed-work
