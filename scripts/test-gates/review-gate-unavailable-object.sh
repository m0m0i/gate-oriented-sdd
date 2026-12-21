# --- review-gate.sh, an object git cannot get (#191) ------------------------------
#
# Cases 146–150 are about WHICH tree answers. These are about a tree that says "the spec is
# here" of an object the repository does not have. Two fixtures reach that. A partial clone
# that cannot reach its remote is the ordinary one, and cases 195 and 196 build it. The others
# build the same state with plumbing and no network: one more commit on the branch, whose tree
# names a blob nobody wrote, or which names a tree nobody wrote.
#
# Built, not deleted. The first version of these cases removed the object's loose file from
# `.git/objects/`, which assumes git stored it as one. One run of this suite on #191's branch
# found the receipt's blob not at that path, in a repository that was otherwise as built. About
# three thousand repetitions of that fixture met it once more, and the cause was not found. An
# object that was never written depends on nothing about how git stores the ones that were.

# Move a branch's tip to a commit whose tree names <path> as a blob nobody wrote. It uses a
# scratch index, so the working tree and the real index are untouched. The last line is the
# fixture checking itself, and every case reads this status, so none can pass on a state that
# was not built.
unget_blob() {  # <repo> <branch> <path>
  ( cd "$1" && _i="$PWD/.git/unget-index" \
    && _f=$(printf 'nobody wrote this: %s\n' "$3" | git hash-object --stdin) \
    && GIT_INDEX_FILE="$_i" git read-tree "refs/heads/$2" \
    && GIT_INDEX_FILE="$_i" git update-index --add --cacheinfo "100644,$_f,$3" \
    && _t=$(GIT_INDEX_FILE="$_i" git write-tree --missing-ok) \
    && _c=$(git commit-tree "$_t" -p "refs/heads/$2" -m "a tree that names an object nobody wrote") \
    && git update-ref "refs/heads/$2" "$_c" && rm -f "$_i" \
    && ! git cat-file -e "$_f" 2>/dev/null ) >/dev/null 2>&1
}

# Move a branch's tip to a commit whose own tree nobody wrote, so that nothing can say what the
# branch carries. `commit-tree` refuses a tree that is not there; `hash-object` checks the
# commit's form and not what it points at.
unget_tree() {  # <repo> <branch>
  ( cd "$1" && _f=$(printf 'nobody wrote this tree\n' | git hash-object --stdin) \
    && _c=$(printf 'tree %s\nparent %s\nauthor t <t@t> 0 +0000\ncommitter t <t@t> 0 +0000\n\na commit whose tree nobody wrote\n' \
              "$_f" "$(git rev-parse "refs/heads/$2")" | git hash-object -t commit -w --stdin) \
    && git update-ref "refs/heads/$2" "$_c" \
    && ! git cat-file -e "$_f" 2>/dev/null ) >/dev/null 2>&1
}

# 192. #191 AC1 — the scan. `_gate_read` asked `git cat-file -e <ref>:<path>`, which exits
#      non-zero both when the tree does not name the path and when it names an object that is
#      not here, and read both as "no spec": the gate printed `{}` over a finished, unreviewed
#      branch. Case 76's fixture, with a tip whose tree names a spec nobody wrote.
fixture r make_repo objgone 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
unget_blob "$r" 12-parked .specs/12-parked/spec.md && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"  12-parked — its spec cannot be read"*"partial clone"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a parked spec whose object git cannot get blocks from another branch" ok \
  || report "a parked spec whose object git cannot get blocks from another branch" no "fixture=$c0 exit=$c1 json=$c2 names-branch-and-cause=$c3 ($out)"

# 193. #191 AC4 — the receipt is read through the same line. Unavailable, it read as a receipt
#      nobody wrote. That blocks, so it is not a fail-open, but the remedy it names is to run a
#      review that has already run. Case 81's fixture, with a tip whose tree names a receipt
#      nobody wrote.
fixture r make_repo rcptobjgone 1; park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
unget_blob "$r" 12-parked .specs/12-parked/.review-receipt && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — its receipt cannot be read"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"no reviewer receipt exists"*) c3=no ;; *) c3=ok ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a parked receipt whose object git cannot get is unreadable, not unwritten" ok \
  || report "a parked receipt whose object git cannot get is unreadable, not unwritten" no "fixture=$c0 exit=$c1 says-unreadable=$c2 not-unwritten=$c3 ($out)"

# 194. #191 AC5, the scan — the same flattening one level up. With the tip's own tree gone
#      nothing can say whether the spec is there, and `cat-file -e` exits 128, which read as
#      absent like any other non-zero status. `rev-parse --verify -q <ref>:<path>`, the
#      replacement the triage proposed, exits 1 here with nothing on stderr, as it does for a
#      path that is not there, so the tree cases are also what holds the reader to `ls-tree`.
#
#      RED-CAPABLE under the named mutation "the reader asks rev-parse": gate_tree_names built
#      on `git rev-parse --verify -q "$1:$2"`, 0 and 1 passed through and anything else a 2.
#      Run, not reasoned: it takes this case, case 198 and the tree half of case 199 red, and
#      nothing else.
fixture r make_repo treegone 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
unget_tree "$r" 12-parked && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — its spec cannot be read"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = "okokok" ] && report "a parked branch whose tree cannot be read blocks" ok \
  || report "a parked branch whose tree cannot be read blocks" no "fixture=$c0 exit=$c1 names-branch=$c2 ($out)"

# 195. #191 AC1 — the issue's own environment, with no damage. A blobless clone fetches a blob
#      when something reads it, so a branch made without a checkout has a tree that names its
#      spec and no blob behind the name. With the remote out of reach that fetch fails, and the
#      gate read the failure as a branch with no spec. `origin` is re-pointed at a path that
#      does not exist, which is offline as far as git can tell.
fixture r make_repo blobless 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git config uploadpack.allowFilter true ) >/dev/null 2>&1
id=$( cd "$r" && git rev-parse "12-parked:.specs/12-parked/spec.md" )
bc="$TMP/blobless-clone"
if git clone -q --filter=blob:none "file://$r" "$bc" 2>/dev/null \
   && ( cd "$bc" && git branch -q 12-parked origin/12-parked \
        && git rev-list --objects --missing=print 12-parked | grep -q "^?$id" ) 2>/dev/null; then
  ( cd "$bc" && git remote set-url origin "file://$TMP/no-such-remote" ) >/dev/null 2>&1
  out=$(run_gate "$bc"); err=$(cat "$TMP/err")
  case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
  case "$err" in *"  12-parked — its spec cannot be read"*) c2=ok ;; *) c2=no ;; esac
  [ "$c1$c2" = "okok" ] && report "an offline blobless clone blocks on a branch whose spec was never fetched" ok \
    || report "an offline blobless clone blocks on a branch whose spec was never fetched" no "exit=$c1 names-branch=$c2 ($out)"
else
  note_skip "an offline blobless clone blocks on a branch whose spec was never fetched" \
            "git clone --filter=blob:none over file:// did not leave the spec's blob out here"
fi

# 196. #191 AC6 — the issue's regression risk, pinned. Green before the fix and after, both
#      halves, because the risk is the fix: a reader that blocked whenever an object was
#      missing somewhere would block every partial clone on install.
#
#        a fresh blobless clone, offline, on its default branch      -> silent
#        the same clone with the parked branch checked out once      -> the ordinary block
#
#      The first has one local branch, which is the base, and blobs missing behind every other
#      ref. The second fetched the branch's blobs at that checkout, so offline it is read like
#      any full clone's branch and says what case 76 says.
#
#      RED-CAPABILITY: passes on first run, so established by mutation, and only for one half.
#      Named mutation "a path the tree does not name is a 2": gate_tree_names ending
#      `[ -n "$_tn" ] || return 2`. Run: the second half goes red, its missing receipt read as
#      an unreadable one, and fourteen other cases with it. The first half stays green under
#      that and under case 194's mutation, and that is said rather than dressed up, as case 148
#      does: standing on the base, the shipped-work skip returns before any state is read, and
#      the scan skips the base, so the silence is over-determined. What it constrains is a
#      reader that asks for objects ahead of that skip.
bc="$TMP/blobless-fresh"; bd="$TMP/blobless-fetched"
if git clone -q --filter=blob:none "file://$r" "$bc" 2>/dev/null \
   && git clone -q --filter=blob:none "file://$r" "$bd" 2>/dev/null \
   && ( cd "$bc" && git rev-list --objects --missing=print --all | grep -q "^?$id" ) 2>/dev/null; then
  ( cd "$bc" && git remote set-url origin "file://$TMP/no-such-remote" ) >/dev/null 2>&1
  out=$(run_gate "$bc")
  case "$out" in "{}
exit=0") c1=ok ;; *) c1=no ;; esac
  ( cd "$bd" && git checkout -q 12-parked && git checkout -q main \
    && git remote set-url origin "file://$TMP/no-such-remote" ) >/dev/null 2>&1
  out=$(run_gate "$bd"); err=$(cat "$TMP/err")
  case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
  case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c3=ok ;; *) c3=no ;; esac
  [ "$c1$c2$c3" = "okokok" ] && report "a blobless clone is silent when fresh and blocks as usual once the branch is fetched" ok \
    || report "a blobless clone is silent when fresh and blocks as usual once the branch is fetched" no "fresh-silent=$c1 fetched-blocks=$c2 ordinary-sentence=$c3 ($out)"
else
  note_skip "a blobless clone is silent when fresh and blocks as usual once the branch is fetched" \
            "git clone --filter=blob:none over file:// did not leave the spec's blob out here"
fi

# 197. #191 AC2 — the line the issue names. Standing on the branch with the spec out of the
#      working tree, check_current_branch asked `git cat-file -e HEAD:<spec> || return 0`, and
#      the scan skips this ref by name, so an object git could not get was silence on both
#      paths. Case 146's state, with a tip whose tree names a spec nobody wrote.
#
#      The second half is AC4 on this path: the spec is readable and the receipt's object is
#      not. That blocked before, as a receipt nobody wrote, and once the library could say
#      "unreadable" it blocked with this gate's remedy for a file mode.
#
#      Both halves pin what case 146 said had no cheap fixture: the sentence the two unreadable
#      states carry when the read came from the branch's own tree. It sends the person to the
#      network or to the repository, and never to a permission.
fixture r make_repo wtobjgone 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q 12-parked && rm .specs/12-parked/spec.md ) >/dev/null 2>&1
unget_blob "$r" 12-parked .specs/12-parked/spec.md && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *".specs/12-parked/spec.md cannot be read from this branch's own tree"*"git fetch"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"not in your working tree"*) c4=ok ;; *) c4=no ;; esac
case "$err" in *"permission"*|*"other than the one this turn is on"*) c5=no ;; *) c5=ok ;; esac

fixture r make_repo wtrcptobjgone 1; park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q 12-parked \
  && rm .specs/12-parked/spec.md .specs/12-parked/.review-receipt ) >/dev/null 2>&1
unget_blob "$r" 12-parked .specs/12-parked/.review-receipt && c6=ok || c6=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c7=ok ;; *) c7=no ;; esac
case "$err" in *".specs/12-parked/.review-receipt cannot be read from this branch's own tree"*"git fetch"*) c8=ok ;; *) c8=no ;; esac
case "$err" in *"permission"*) c9=no ;; *) c9=ok ;; esac
[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9" = "okokokokokokokokokok" ] \
  && report "a current branch's spec or receipt git cannot get blocks, with a remedy for an object" ok \
  || report "a current branch's spec or receipt git cannot get blocks, with a remedy for an object" no \
     "spec: fixture=$c0 exit=$c1 json=$c2 says-why=$c3 names-the-tree=$c4 no-file-mode=$c5; receipt: fixture=$c6 exit=$c7 says-why=$c8 no-file-mode=$c9 ($out)"

# 198. #191 AC5, the current branch — a tree that could not be read is not a tree that does not
#      name the spec. The reader returns 2 for it, and the fallback returns only on 1.
#
#      RED-CAPABLE under the named mutation "anything but named is nothing to gate": the
#      fallback written `gate_tree_names HEAD "$spec" || return 0`, which is how the line it
#      replaces was shaped. Run, not reasoned: it takes this case red and no other, case 197
#      included, because a blob nobody wrote leaves the tree readable and the reader answers 0.
fixture r make_repo wttreegone 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q 12-parked && rm .specs/12-parked/spec.md ) >/dev/null 2>&1
unget_tree "$r" 12-parked && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *".specs/12-parked/spec.md cannot be read from this branch's own tree"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = "okokok" ] && report "a current branch whose tree cannot be read blocks" ok \
  || report "a current branch whose tree cannot be read blocks" no "fixture=$c0 exit=$c1 says-why=$c2 ($out)"

# A finished spec at .specs/<dir>/ on a new branch <branch> off main, with a source change, all
# committed: the shape `spec` writes, on a branch not named for it. #316's fixtures.
spec_off_name() {  # <repo> <branch> <spec dir under .specs/>
  ( cd "$1" && git checkout -q -b "$2" main && mkdir -p ".specs/$3" \
    && printf '# Spec: off name\n- Slug: %s   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' "$3" > ".specs/$3/spec.md" \
    && echo work >> src/main.txt && git add .specs src && git commit -qm "work off the name" ) >/dev/null 2>&1
}

# 351. #316 AC1 — the first reproduction shape. A branch carrying a prefix, `feature/12-x`, with its
#      spec where `spec` writes it, `.specs/12-x/spec.md`. Every reader asked for
#      `.specs/feature/12-x/spec.md`, which exists nowhere, and the turn ended over finished work
#      nobody reviewed. The block names the spec found and its receipt path, and the slug carries
#      an issue number, so the branch's own name does not raise "No issue, no spec".
fixture r make_repo offprefix 1; spec_off_name "$r" feature/12-x 12-x
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"every task in .specs/12-x/spec.md is ticked, but no reviewer receipt exists"*".specs/12-x/.review-receipt"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"No issue, no spec"*) c4=no ;; *) c4=ok ;; esac
[ "$c1$c2$c3$c4" = "okokokok" ] && report "a finished spec on a prefixed branch blocks, naming the spec it found" ok \
  || report "a finished spec on a prefixed branch blocks, naming the spec it found" no "exit=$c1 json=$c2 names-spec-and-receipt=$c3 no-no-issue=$c4 ($out)"

# 352. #316 AC1 — the second shape, a typo in the branch name. No prefix rule can find this one,
#      which is why the readers derive the spec from the diff rather than from a cleaned-up name.
fixture r make_repo offtypo 1; spec_off_name "$r" 12-xx 12-x
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/12-x/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a finished spec on a branch whose name has a typo blocks" ok \
  || report "a finished spec on a branch whose name has a typo blocks" no "exit=$c1 names-spec=$c2 ($out)"

# 353. #316 AC1 — the third shape, a spec archived on its own branch before it merged. The branch
#      is named for the slug, and `archive`'s `git mv` took the spec out from under the name match;
#      `skills/archive/SKILL.md` described the silence that followed as how the gate works. Against
#      the merge base the spec was never anywhere else, so the move is an add at `_archive/`.
fixture r make_repo offarchived 1; spec_off_name "$r" 12-x 12-x
( cd "$r" && mkdir -p .specs/_archive && git mv .specs/12-x .specs/_archive/12-x \
  && git commit -qm "archived on its own branch" ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/_archive/12-x/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a finished spec archived on its own branch blocks there" ok \
  || report "a finished spec archived on its own branch blocks there" no "exit=$c1 names-archived-spec=$c2 ($out)"

# 354. #316 AC1 — a spec only in the working tree, which #26 counts: untracked, and then staged.
#      The two are different lists to git (`ls-files --others`, and a diff against the working
#      tree), so each half pins one of them.
fixture r make_repo offwtonly 1
( cd "$r" && git checkout -q -b feature/12-x main && echo work >> src/main.txt && git commit -qam work \
  && mkdir -p .specs/12-x \
  && printf '# Spec: wt\n- Slug: 12-x   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-x/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/12-x/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"not in your working tree"*) c3=no ;; *) c3=ok ;; esac
( cd "$r" && git add .specs/12-x ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c4=ok ;; *) c4=no ;; esac
case "$err" in *"every task in .specs/12-x/spec.md is ticked, but no reviewer receipt exists"*) c5=ok ;; *) c5=no ;; esac
[ "$c1$c2$c3$c4$c5" = "okokokokok" ] && report "a finished spec only in the working tree of a prefixed branch blocks" ok \
  || report "a finished spec only in the working tree of a prefixed branch blocks" no "untracked: exit=$c1 names=$c2 read-from-wt=$c3; staged: exit=$c4 names=$c5 ($out)"

# 355. #316 AC6 — a listing git could not make is not a branch with no spec. The merge base's own
#      `.specs` tree is removed from the object store, so the diff against it exits non-zero while
#      everything the name match reads is intact; the only other branch is gone, so nothing else in
#      this repository blocks. Before #316 the name match found nothing and the gate passed.
fixture r make_repo offlistfail 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git branch -qD 9-feature && t=$(git rev-parse main:.specs) \
  && rm -f ".git/objects/$(printf '%s' "$t" | cut -c1-2)/$(printf '%s' "$t" | cut -c3-)" \
  && ! git cat-file -e "$t" ) >/dev/null 2>&1 && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"git could not list the specs this branch adds"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a branch whose specs git cannot list blocks rather than passing" ok \
  || report "a branch whose specs git cannot list blocks rather than passing" no "fixture=$c0 exit=$c1 json=$c2 says-why=$c3 ($out)"

# 356. #316 AC7 — "No issue, no spec" judges the spec's slug, not the branch's name. A branch with an
#      issue number carrying a spec directory without one is unplanned work, and the check used to
#      look at the branch, find the number, and never see the directory.
fixture r make_repo offnoissue 1
( cd "$r" && git checkout -q -b 12-x main && echo work >> src/main.txt && git commit -qam work \
  && mkdir -p .specs/add-retries \
  && printf '# Spec: no issue\n- Slug: add-retries   Status: draft\n\n## 3. Tasks (TDD-ordered)\n- [ ] T1: todo\n' > .specs/add-retries/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"No issue, no spec"*".specs/add-retries/spec.md"*"'add-retries'"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a spec directory with no issue number blocks on a branch that has one" ok \
  || report "a spec directory with no issue number blocks on a branch that has one" no "exit=$c1 names-slug=$c2 ($out)"

# 357. #316 AC5, the current branch — a branch that moves a spec the base already carries, as an
#      `archive` sweep does. The move is a rename against the merge base, not an add, so the branch
#      carries no spec of its own and stays silent, as it did when the name match was the only
#      reading. The moved spec is finished with a receipt that reads stale here, and the branch
#      changes source too, so the shipped skip cannot be what keeps it silent: a reader that
#      counted the rename as an add would block on it.
fixture r make_repo offsweep 1
( cd "$r" && git checkout -q main && sed -i.bak 's/- \[ \] T1/- [x] T1/' .specs/9-feature/spec.md \
  && rm .specs/9-feature/spec.md.bak && git commit -qam "finish 9" \
  && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(git rev-parse HEAD)" > .specs/9-feature/.review-receipt \
  && git add .specs && git commit -qm "receipt" && echo later >> src/main.txt && git commit -qam "later source" \
  && git checkout -q -b sweep && mkdir -p .specs/_archive && git mv .specs/9-feature .specs/_archive/9-feature \
  && sed -i.bak 's/Status: approved/Status: archived/' .specs/_archive/9-feature/spec.md \
  && rm .specs/_archive/9-feature/spec.md.bak && echo sweepwork >> src/main.txt \
  && git commit -qam "archive the shipped spec, and some source" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a branch that moves a spec the base carries carries no spec of its own" ok ;;
                        *) report "a branch that moves a spec the base carries carries no spec of its own" no "$out $(cat "$TMP/err")" ;; esac

# 358. #316 — a branch with no merge base at all, an orphan with commits of its own. `git merge-base`
#      exits 1 having printed nothing, which is not a failure: the adds are read against the empty
#      tree, so the spec is found and judged rather than reported as a listing git could not make.
fixture r make_repo offorphan 1
( cd "$r" && git checkout -q --orphan pages && git rm -rqf --cached . && rm -rf .specs src \
  && mkdir -p .specs/12-x src && echo page > src/page.txt \
  && printf '# Spec: orphan\n- Slug: 12-x   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-x/spec.md \
  && git add .specs src && git commit -qm "orphan root" ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/12-x/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"could not list"*) c3=no ;; *) c3=ok ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "an orphan branch's specs are read against the empty tree" ok \
  || report "an orphan branch's specs are read against the empty tree" no "exit=$c1 names=$c2 not-a-listing-failure=$c3 ($out)"

# 359. #316 AC2 — case 351's branch, named from another one. The scan read `.specs/<branch>` from
#      each branch's tree, so `feature/12-x` was a branch with no spec from everywhere. The line
#      names the branch and the spec found, since the two no longer share a name.
fixture r make_repo scanprefix 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  feature/12-x — .specs/12-x/spec.md: every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a finished spec on a prefixed branch is named from another branch" ok \
  || report "a finished spec on a prefixed branch is named from another branch" no "exit=$c1 names-branch-and-spec=$c2 ($out)"

# 360. #316 AC2 and Q2 — two specs on one branch, each judged on its own, and each named.
fixture r make_repo scantwo 1; spec_off_name "$r" feature/both 12-x
( cd "$r" && mkdir -p .specs/13-y \
  && printf '# Spec: second\n- Slug: 13-y   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/13-y/spec.md \
  && git add .specs && git commit -qm "a second spec" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  feature/both — .specs/12-x/spec.md: every task is ticked"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"  feature/both — .specs/13-y/spec.md: every task is ticked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a branch carrying two unreviewed specs is named for each" ok \
  || report "a branch carrying two unreviewed specs is named for each" no "exit=$c1 first=$c2 second=$c3 ($out)"

# 361. #316 AC5 — the shipped skip follows the derived spec. A squash-merged `feature/12-x` was
#      silent before #316 only because nothing found its spec; once the scan finds it, the skip has
#      to ask the base for `12-x` rather than for `feature/12-x`, or the branch stays in the scan
#      forever, which is #182's permanent block back for every branch not named for its slug.
fixture r make_repo scansquashed 1; spec_off_name "$r" feature/12-x 12-x
squash_merge "$r" feature/12-x
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a squash-merged prefixed branch is skipped as shipped" ok ;;
                        *) report "a squash-merged prefixed branch is skipped as shipped" no "$out $(cat "$TMP/err")" ;; esac

# 362. #316 AC5, with case 134's fail-open — the skip by slug must not open what case 134 closed.
#      Squash-merge `feature/12-x` and carry on committing source to it: its spec reached the base,
#      its work did not, and it is named. This is why Q1 rejected "every spec the base tip lacks".
fixture r make_repo scancarried 1; spec_off_name "$r" feature/12-x 12-x
squash_merge "$r" feature/12-x
( cd "$r" && git checkout -q feature/12-x && echo carried >> src/main.txt \
  && git commit -qam "work after the merge" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  feature/12-x — .specs/12-x/spec.md:"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a squash-merged prefixed branch that carried on is named" ok \
  || report "a squash-merged prefixed branch that carried on is named" no "exit=$c1 names=$c2 ($out)"

# 363. #316 AC5 — two branches the scan reads and must stay silent on, each touching a spec the base
#      carries: one moves it, as `archive` does, and one fixes a typo in it. Neither adds a spec.
#      Both change source too, and the spec is finished with a receipt that reads stale at their
#      tips, so neither the shipped skip nor an empty state is what keeps them silent: a scan that
#      counted a rename or an edit would name them.
fixture r make_repo scanmoves 1
( cd "$r" && git checkout -q main && sed -i.bak 's/- \[ \] T1/- [x] T1/' .specs/9-feature/spec.md \
  && rm .specs/9-feature/spec.md.bak && git commit -qam "finish 9" \
  && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(git rev-parse HEAD)" > .specs/9-feature/.review-receipt \
  && git add .specs && git commit -qm "receipt" && git branch -qD 9-feature \
  && git checkout -q -b sweep && mkdir -p .specs/_archive && git mv .specs/9-feature .specs/_archive/9-feature \
  && echo sweepwork >> src/main.txt && git commit -qam "archive, and some source" \
  && git checkout -q -b typo main && sed -i.bak 's/# Spec: feature/# Spec: the feature/' .specs/9-feature/spec.md \
  && rm .specs/9-feature/spec.md.bak && echo typowork >> src/main.txt && git commit -qam "typo, and some source" \
  && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "branches that move or edit a spec the base carries are not named" ok ;;
                        *) report "branches that move or edit a spec the base carries are not named" no "$out $(cat "$TMP/err")" ;; esac

# 364. #316 AC6, the scan — a branch whose specs git cannot list is named, saying so. Case 355's
#      damage, read from `main`: the merge base's `.specs` tree is gone from the object store.
fixture r make_repo scanlistfail 1; spec_off_name "$r" feature/12-x 12-x
( cd "$r" && git checkout -q main && git branch -qD 9-feature && t=$(git rev-parse main:.specs) \
  && rm -f ".git/objects/$(printf '%s' "$t" | cut -c1-2)/$(printf '%s' "$t" | cut -c3-)" \
  && ! git cat-file -e "$t" ) >/dev/null 2>&1 && c0=ok || c0=no
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  feature/12-x — git could not list the specs it adds"*) c2=ok ;; *) c2=no ;; esac
[ "$c0$c1$c2" = "okokok" ] && report "a branch whose specs git cannot list is named from another branch" ok \
  || report "a branch whose specs git cannot list is named from another branch" no "fixture=$c0 exit=$c1 says-why=$c2 ($out)"

# 90. A receipt whose reviewed_sha this repository cannot resolve must BLOCK. Two shapes,
#     one reading. Both used to pass silently, and both are worse than a stale receipt: the
#     gate cannot compare anything at all, so exiting 0 asserts a comparison it never made.
#
#     An absent field is the sharper of the two, because `git diff ..<tip>` resolves an
#     omitted left side to HEAD — which on the current branch is <tip> itself, so the diff
#     comes back empty and a receipt recording no commit whatsoever reads as current.
fixture r make_repo shaless 0
printf 'verdict=CLEAN\n' > "$r/.specs/9-feature/.review-receipt"
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out$err" in *"exit=2"*"cannot be resolved"*) report "a CLEAN receipt with no reviewed_sha blocks" ok ;;
                 *) report "a CLEAN receipt with no reviewed_sha blocks" no "$out $err" ;; esac

fixture r make_repo shagone 0
printf 'reviewed_sha=deadbeefdeadbeefdeadbeefdeadbeefdeadbeef\nverdict=CLEAN\n' > "$r/.specs/9-feature/.review-receipt"
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out$err" in *"exit=2"*"cannot be resolved"*) report "a receipt naming an unreachable commit blocks" ok ;;
                 *) report "a receipt naming an unreachable commit blocks" no "$out $err" ;; esac

# There is deliberately no case here for "a current receipt must not reach the sha check".
# It was written and removed: its fixture was byte-identical to case 5, and moving the
# resolution check above the short-circuit leaves it green, because a current sha resolves.
# The ordering is only observable when the sha equals the tip AND does not resolve, which
# cannot happen. Case 5 covers the behaviour; a second case that cannot fail would have
# asserted the ordering was pinned when it was not.

# 92. The scan must report a parked branch's non-CLEAN verdict, not merely its existence.
fixture r make_repo parkedblocked 1; park_spec "$r" 12-parked 0 BLOCKED
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"BLOCKED"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "the scan names a parked branch's non-CLEAN verdict" ok \
  || report "the scan names a parked branch's non-CLEAN verdict" no "exit=$c1 names-verdict=$c2"

# 93. A stale parked branch is named with the FILES that moved — not with the patch.
#
# `git diff` without --name-only returns the whole unified diff, and every message that
# consumes this state inlines it into stderr and into the JSON reason. The suite was green
# through exactly that regression, because no case had ever asserted the payload: case 7 and
# the three-spelling loop both assert `exit=2` and nothing more.
fixture r make_repo parkedstale 1; park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q 12-parked && echo five >> src/main.txt && git commit -qam more \
  && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"src/main.txt"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"diff --git"*|*"@@"*) c3=no ;; *) c3=ok ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a stale parked branch is named by file, not by patch" ok \
  || report "a stale parked branch is named by file, not by patch" no "exit=$c1 names-file=$c2 no-patch=$c3"

# 94. A project whose default branch is not `main` and which has no origin must not have
#     every old spec branch block every turn forever.
#
# `base` falls back through origin/HEAD, origin/main, main. On a `master` repository with no
# remote all three miss, and before this the empty base only cost a false block while you
# stood on your own merged branch. Widened to every branch, an unresolvable base turns each
# shipped-but-undeleted spec branch into a permanent block with no way to clear it but
# `git branch -D`. That is how a gate gets switched off.
r="$TMP/masterdefault"; mkdir -p "$r/hooks" "$r/.steering" "$r/src"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"
printf -- '- Reviewer: test-reviewer\n- Source globs: %s\n' "'*.txt'" > "$r/.steering/tech.md"
( cd "$r" && git init -q -b master && git config user.email t@t && git config user.name t \
  && echo one > src/main.txt && git add -A && git commit -qm init ) >/dev/null 2>&1
park_spec_on "$r" 12-shipped master
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a merged branch on a master-default repo with no origin stays silent" ok ;;
                        *) report "a merged branch on a master-default repo with no origin stays silent" no "$out" ;; esac

# 96. A repository whose default branch resolves to nothing must SAY so when it blocks.
#
# `base` falls back through five refs and can still come back empty — a `trunk` default with
# no remote. The merged check then never fires for any branch, so every finished spec branch
# is named, including ones that shipped long ago. Blocking is the fail-closed direction and
# is kept; what must not happen is naming them with no explanation of why an obviously
# merged branch is in the list.
r="$TMP/nobase"; mkdir -p "$r/hooks" "$r/.steering" "$r/src"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"
printf -- '- Reviewer: test-reviewer\n- Source globs: %s\n' "'*.txt'" > "$r/.steering/tech.md"
( cd "$r" && git init -q -b trunk && git config user.email t@t && git config user.name t \
  && echo one > src/main.txt && git add -A && git commit -qm init ) >/dev/null 2>&1
park_spec_on "$r" 12-parked trunk
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"no resolvable default branch"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "an unresolvable default branch is named in the block, not hidden" ok \
  || report "an unresolvable default branch is named in the block, not hidden" no "exit=$c1 says-why=$c2"

# 97. The other half of the widened fallback chain: a remote-only `origin/master`, with no
#     local branch of that name. Without it, case 94 pins `master` and leaves `origin/master`
#     free to be deleted from the chain.
r="$TMP/originmaster"; mkdir -p "$r/hooks" "$r/.steering" "$r/src"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"
printf -- '- Reviewer: test-reviewer\n- Source globs: %s\n' "'*.txt'" > "$r/.steering/tech.md"
( cd "$r" && git init -q -b trunk && git config user.email t@t && git config user.name t \
  && echo one > src/main.txt && git add -A && git commit -qm init ) >/dev/null 2>&1
park_spec_on "$r" 12-shipped trunk
( cd "$r" && git update-ref refs/remotes/origin/master refs/heads/trunk && git branch -qD trunk 2>/dev/null
  git checkout -q --detach refs/remotes/origin/master ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a branch merged into a remote-only origin/master stays silent" ok ;;
                        *) report "a branch merged into a remote-only origin/master stays silent" no "$out" ;; esac

# 98. The scan names an unresolvable reviewed_sha as such, rather than falling through to the
#     generic sentence. Cases 92 and 93 do this for the other two states.
fixture r make_repo parkedghost 1; park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q 12-parked \
  && printf 'reviewed_sha=deadbeefdeadbeefdeadbeefdeadbeefdeadbeef\nverdict=CLEAN\n' > .specs/12-parked/.review-receipt \
  && git commit -qam "ghost receipt" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"12-parked"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"cannot be resolved"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "the scan names an unresolvable reviewed_sha" ok \
  || report "the scan names an unresolvable reviewed_sha" no "exit=$c1 names-branch=$c2 says-why=$c3"

suite_file_ran review-gate-unavailable-object
