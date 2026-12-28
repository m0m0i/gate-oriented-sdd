# --- review-gate.sh, the repository-wide question (#26) ---------------------------
#
# Numbers continue the file's global sequence rather than this section's, which is how every
# later group was appended.
#
# Everything above asks about the branch HEAD points at. That is a narrower question than the
# claim the gate backs, and the difference is one `git checkout` wide. The fixtures below put
# the spec ONLY on the parked branch, as the flow actually does — the spec is that branch's
# first commit — so a scan of the working tree would find nothing and these cases would pass
# while the gate did nothing. Read them as: the gate must look at branches, not at `.specs/`.

# Park a second spec branch and come back. $1 repo, $2 slug, $3 open tasks (0|1),
# $4 receipt verdict (optional; the receipt commit lands AFTER the reviewed sha, as it does
# in the real flow, and must not be read as staleness because it touches no source).
#
# It stages its own paths rather than `-A`: a broad add sweeps up whatever the calling case
# left untracked in the working tree — the copied checker, in cases 85 and 86 — and then
# checking the branch back out deletes it, so the case runs against a script that is gone.
park_spec() {
  _r=$1; _slug=$2; _open=$3; _verdict=${4:-}
  if [ "$_open" = 0 ]; then _box='- [x]'; else _box='- [ ]'; fi
  ( cd "$_r" && _cur=$(git rev-parse --abbrev-ref HEAD) \
    && git checkout -q -b "$_slug" main \
    && mkdir -p ".specs/$_slug" \
    && printf '# Spec: parked\n- Slug: %s   Status: approved\n\n## 3. Tasks (TDD-ordered)\n%s T1: do the thing\n' \
         "$_slug" "$_box" > ".specs/$_slug/spec.md" \
    && echo parked >> src/main.txt \
    && git add ".specs/$_slug" src/main.txt && git commit -qm "parked work" \
    && if [ -n "$_verdict" ]; then \
         printf 'reviewed_sha=%s\nverdict=%s\n' "$(git rev-parse HEAD)" "$_verdict" > ".specs/$_slug/.review-receipt" \
         && git add ".specs/$_slug/.review-receipt" && git commit -qm "receipt"; \
       fi \
    && git checkout -q "$_cur" ) >/dev/null 2>&1
}

# Park a finished spec branch on a named base and merge it back. Three cases build their own
# repository rather than using make_repo, which hardcodes `-b main` and would resolve the base
# through the wrong fallback.
park_spec_on() { ( cd "$1" && git checkout -q -b "$2" "$3" && mkdir -p ".specs/$2" \
  && printf '# Spec: parked\n- Slug: %s   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' "$2" > ".specs/$2/spec.md" \
  && echo parked >> src/main.txt && git add ".specs/$2" src/main.txt && git commit -qm parked \
  && git checkout -q "$3" && git merge -q "$2" ) >/dev/null 2>&1; }

# 76. THE BUG. Finished, unreviewed work on a parked branch blocks from a branch with no spec
#     — on both channels, naming the branch, and saying that moving HEAD does not clear it.
fixture r make_repo parked 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err"); basesha=$( cd "$r" && git rev-parse main )
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
# The message must carry no stray payload. `${base:-...}` substitutes the VALUE of base when
# base is set and non-null, which is always — so an attempt to append a note "only when the
# base is missing" appended the base sha instead, to every block, with no separator.
case "$err" in *"$basesha"*) c4=no ;; *) c4=ok ;; esac
[ "$c1$c2$c3$c4" = "okokokok" ] && report "parked unreviewed work blocks from another branch" ok \
  || report "parked unreviewed work blocks from another branch" no "exit=$c1 json=$c2 names-branch=$c3 no-stray-sha=$c4"

# 77. A detached HEAD is not an exit either. `git checkout <sha>` leaves no branch name for
#     the branch-scoped question to be asked about, which is the same hole one step quieter.
fixture r make_repo detached 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git checkout -q "$(git rev-parse HEAD)" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) report "parked unreviewed work blocks from a detached HEAD" ok ;;
                        *) report "parked unreviewed work blocks from a detached HEAD" no "$out" ;; esac

# 171. #228 — an unborn branch is case 77's hole one step further. `git checkout --orphan` names a
#      branch with no commit yet, and the gate used to ask `rev-parse` for HEAD's name, which
#      answers by resolving a commit: it exited 128, and the line in front of both checks passed.
#      The scan has to run from here as from anywhere, and say what it says from a born branch.
fixture r make_repo unborn 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git checkout -q --orphan scratch ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"on a branch other than the one this turn is on"*) c4=ok ;; *) c4=no ;; esac
[ "$c1$c2$c3$c4" = "okokokok" ] && report "parked unreviewed work blocks from an unborn branch" ok \
  || report "parked unreviewed work blocks from an unborn branch" no "exit=$c1 json=$c2 names-branch=$c3 scan-sentence=$c4 ($out)"

# 172. #228 — the door that has to stay open. A fresh `git init` is an unborn branch too, with no
#      spec and no other branch, and every install passes through it before its first commit. A
#      gate that blocked here would block every install, which is how a gate gets switched off.
r="$TMP/freshinit"; mkdir -p "$r/hooks" "$r/.steering"
cp "$ROOT/hooks/gate-lib.sh" "$ROOT/hooks/review-gate.sh" "$r/hooks/"
printf -- '- Reviewer: test-reviewer\n- Source globs: %s\n' "'*.txt'" > "$r/.steering/tech.md"
( cd "$r" && git init -q -b main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in "{}
exit=0") report "a fresh git init with no commits stays silent" ok ;;
                *) report "a fresh git init with no commits stays silent" no "$out" ;; esac

# 173. #228 — the unborn branch's own working tree counts, as any branch's does: #26 counts a spec
#      that is not committed yet, and an unborn branch is a branch with nothing committed. Finished
#      and unreviewed there is the same block, worded the same way, as on a born branch.
fixture r make_repo unbornown 1
( cd "$r" && git checkout -q main && git checkout -q --orphan 13-unborn && mkdir -p .specs/13-unborn \
  && printf '# Spec: unborn\n- Slug: 13-unborn   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' \
       > .specs/13-unborn/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/13-unborn/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a finished spec in an unborn branch's own tree blocks without a receipt" ok \
  || report "a finished spec in an unborn branch's own tree blocks without a receipt" no "exit=$c1 says-no-receipt=$c2 ($out)"

# 174. #228 — git that cannot say which branch HEAD is on. `git symbolic-ref` exits 128 when the ref
#      store cannot be read, and the line that used to ask `rev-parse` passed on that too, before
#      either check. A garbage line in `packed-refs` produces it with no file mode involved, so the
#      case needs no root skip. The fixture is one the gate is silent on when healthy — its only
#      spec has a task open — so a block here is the new arm and nothing else.
fixture r make_repo badrefs 1
( cd "$r" && git pack-refs --all && printf 'garbage\n' >> .git/packed-refs ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"which branch HEAD is on"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a ref store git cannot read blocks rather than passing" ok \
  || report "a ref store git cannot read blocks rather than passing" no "exit=$c1 json=$c2 says-why=$c3 ($out)"

# 175. #228 — a receipt on an unborn branch. The branch has no commit, so whatever reviewed_sha names
#      is some other branch's, and the review cannot describe code here. Reached through the
#      staleness diff, which has no tip to compare a CLEAN receipt naming `main`'s commit against
#      and reports `uncompared=` (#232); the gate names the cause, a branch with no commits. Red
#      against case 173's fix alone, and under "the unborn check accepts only the empty state".
fixture r make_repo unbornrcpt 1
( cd "$r" && git checkout -q main && mainsha=$(git rev-parse HEAD) \
  && git checkout -q --orphan 13-unborn && mkdir -p .specs/13-unborn \
  && printf '# Spec: unborn\n- Slug: 13-unborn   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' \
       > .specs/13-unborn/spec.md \
  && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$mainsha" > .specs/13-unborn/.review-receipt ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"has no commits yet"*) c3=ok ;; *) c3=no ;; esac
# The other state the unborn check answers: a CLEAN receipt recording no reviewed_sha equals the
# tip that is not there, so the library returns the empty state. Red under "the unborn check
# accepts only `uncompared=`" (#299 AC8).
printf 'verdict=CLEAN\n' > "$r/.specs/13-unborn/.review-receipt"
out2=$(run_gate "$r"); err2=$(cat "$TMP/err")
case "$out2" in *"exit=2"*) c4=ok ;; *) c4=no ;; esac
case "$err2" in *"has no commits yet"*) c5=ok ;; *) c5=no ;; esac
[ "$c1$c2$c3$c4$c5" = "okokokokok" ] && report "a receipt on an unborn branch blocks, having no commit to describe" ok \
  || report "a receipt on an unborn branch blocks, having no commit to describe" no "exit=$c1 json=$c2 says-why=$c3 no-sha-exit=$c4 no-sha-says-why=$c5 ($out | $out2)"

# 176. #233 — a tag that shares a spec branch's name. Git shortens a name only as far as stays
#      unambiguous, so the scan's short form for a tag-shadowed branch was `heads/12-parked`, and
#      that string was used as the slug: `.specs/heads/12-parked/spec.md` exists nowhere, and the
#      gate printed `{}`. One ordinary command, no damage. The branch is named by its own name.
fixture r make_repo tagshadow 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git tag 12-parked 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"heads/12-parked"*) c4=no ;; *) c4=ok ;; esac
[ "$c1$c2$c3$c4" = "okokokok" ] && report "a branch a tag shadows blocks from another branch, by its own name" ok \
  || report "a branch a tag shadows blocks from another branch, by its own name" no "exit=$c1 json=$c2 names-branch=$c3 no-heads-prefix=$c4 ($out)"

# 177. #233 — the same tag, standing on the branch. `symbolic-ref --short` lengthened the name the
#      same way, so the current-branch check looked for `.specs/heads/12-parked/` in both trees,
#      found neither, and returned; the scan then skipped `heads/12-parked` by name. The block is
#      the one an unshadowed branch gets in this state, worded the same way.
fixture r make_repo tagshadowon 1; park_spec "$r" 12-parked 0
( cd "$r" && git tag 12-parked 12-parked && git checkout -q 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/12-parked/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "standing on a branch a tag shadows blocks as on any other" ok \
  || report "standing on a branch a tag shadows blocks as on any other" no "exit=$c1 says-no-receipt=$c2 ($out)"

# 178. #233 — a tag is not the only shadow. `refs/remotes/origin/HEAD` makes the bare name `origin`
#      ambiguous, so a branch named `origin` shortened to `heads/origin` in the scan. #228's review
#      measured this standing on the branch, where it blocks, and called it no fail-open; scanned
#      from `main` it was one.
fixture r make_repo originbranch 1; park_spec "$r" origin 0
( cd "$r" && git checkout -q main && git update-ref refs/remotes/origin/main main \
  && git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  origin — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a branch named origin beside origin/HEAD blocks from another branch" ok \
  || report "a branch named origin beside origin/HEAD blocks from another branch" no "exit=$c1 names-branch=$c2 ($out)"

# 179. #233 — pin, green before the fix and after: a slashed spec branch keeps its slug byte for
#      byte. `refs/heads/` is stripped once, from the front, so the rest of the name — slash and
#      all — is the directory under `.specs/`, from both sides.
fixture r make_repo slashed 1; park_spec "$r" 12-feat/sub 0
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-feat/sub — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
( cd "$r" && git checkout -q 12-feat/sub ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
case "$err" in *"every task in .specs/12-feat/sub/spec.md is ticked, but no reviewer receipt exists"*) c4=ok ;; *) c4=no ;; esac
[ "$c1$c2$c3$c4" = "okokokok" ] && report "a slashed spec branch keeps its slug from both sides" ok \
  || report "a slashed spec branch keeps its slug from both sides" no "scan-exit=$c1 scan-names=$c2 own-exit=$c3 own-message=$c4 ($out)"

# 180. #233 — pin, green before the fix and after: in a linked worktree HEAD is that worktree's own,
#      so the branch it names is the one checked out there, not the main checkout's.
fixture r make_repo linked 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git worktree add -q "$TMP/linked-wt" 12-parked ) >/dev/null 2>&1
out=$(run_gate "$TMP/linked-wt"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"every task in .specs/12-parked/spec.md is ticked, but no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a linked worktree's gate reads that worktree's branch" ok \
  || report "a linked worktree's gate reads that worktree's branch" no "exit=$c1 own-message=$c2 ($out)"

# 181. #233 — the base, asked by bare name, is a short name too, and git resolves a bare name to a
#      tag before a branch. A tag `main` at an unreviewed tip made that tip the base, so the scan
#      read the branch as shipped and skipped it. The base is asked for by full refname now.
fixture r make_repo tagbase 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git tag main 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a tag named main cannot make an unreviewed branch read as shipped" ok \
  || report "a tag named main cannot make an unreviewed branch read as shipped" no "exit=$c1 names-branch=$c2 ($out)"

# 182. #233 — the same with a remote, where the first candidate is `origin/HEAD`: a tag of that name
#      shadows the remote-tracking symref.
fixture r make_repo tagoriginhead 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git update-ref refs/remotes/origin/main main \
  && git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main && git tag origin/HEAD 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a tag named origin/HEAD cannot make an unreviewed branch read as shipped" ok \
  || report "a tag named origin/HEAD cannot make an unreviewed branch read as shipped" no "exit=$c1 names-branch=$c2 ($out)"

# 183. #233 — pin, green before the fix and after, for the half of the fix a plain full refname
#      does not give. `rev-parse` disambiguates a full refname too: with no `main` branch,
#      `refs/heads/main` resolves a tag literally named `refs/heads/main` — measured. The base is
#      therefore asked whether that exact ref exists first, so here it is empty and the scan names
#      the branch under the no-base note, rather than reading the tag's tip as shipped.
fixture r make_repo tagfullname 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git branch -m main trunk && git tag refs/heads/main 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"no resolvable default branch"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a tag named like a full branch ref is not read as the base" ok \
  || report "a tag named like a full branch ref is not read as the base" no "exit=$c1 names-branch=$c2 no-base-note=$c3 ($out)"

# 191. #233 — pin, green before the fix and after: gate_ref_commit follows the symbolic
#      `refs/remotes/origin/HEAD`. In cases 178 and 182 it points at `origin/main`, the next
#      candidate, so they pass whether or not it is followed. Here it points at `origin/trunk`,
#      which has no `origin/main` or `origin/master` behind it, and local `main` has merged the
#      unreviewed branch: if `show-ref --verify` stopped following the symref, the base would fall
#      through to `main` and the branch would read as shipped. Review round 1's LOW.
fixture r make_repo symrefbase 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git update-ref refs/remotes/origin/trunk main \
  && git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk && git merge -q 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"  12-parked — every task is ticked and no reviewer receipt exists"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "the base follows origin/HEAD to a branch that is not the next candidate" ok \
  || report "the base follows origin/HEAD to a branch that is not the next candidate" no "exit=$c1 names-branch=$c2 ($out)"

# 189. #233 — the class rather than the instance. A short ref name is ambiguous whenever another
#      ref shares it, and every place this repository used one to name a branch hid that branch:
#      the gate's two naming lines, its base, the by-hand checker and the digest. Cases 176–188
#      pin those five sites; this one goes red at the sixth, before it ships. It reads every line
#      of the shipped shell except whole-line comments, which is where prose cites the old
#      commands as history. A trailing comment is NOT stripped: the first version cut from the
#      first whitespace-`#` on the line, and `echo "see #16"; <a short-name read>` — an issue cite
#      in a message, this repository's house style — lost the read with the comment. Review round
#      1's HIGH. `rev-parse --short <sha>` abbreviates a commit, not a ref, and is not matched.
#      The matcher is exercised on known lines first, and awk's own status is read, so a broken
#      pattern or an empty file list cannot report ok having checked nothing.
short_ref_re='refname:short|--abbrev-ref|symbolic-ref.*--short'
short_ref_reads() {  # <file>... — prints file:line: text for each short-name read outside a comment line
  awk -v re="$short_ref_re" '!/^[[:space:]]*#/ && $0 ~ re { print FILENAME ":" FNR ": " $0 }' "$@"
}
printf '%s\n' 'b=$(git rev-parse --abbrev-ref HEAD)' 'x=${y#z}; b=$(git symbolic-ref -q --short HEAD)' \
  "for r in \$(git for-each-ref --format='%(refname:short)')" \
  'echo "see #16"; b=$(git rev-parse --abbrev-ref HEAD)' 'b=$(git symbolic-ref -q HEAD)  # not --abbrev-ref' \
  > "$TMP/needle-hit.sh"
printf '%s\n' '# b=$(git rev-parse --abbrev-ref HEAD)' '    # b=$(git rev-parse --abbrev-ref HEAD)' \
  's=$(git rev-parse --short "$sha")' > "$TMP/needle-miss.sh"
n_hit=$(short_ref_reads "$TMP/needle-hit.sh" | wc -l | tr -d ' ')
n_miss=$(short_ref_reads "$TMP/needle-miss.sh" | wc -l | tr -d ' ')
reads=$(short_ref_reads "$ROOT"/hooks/*.sh "$ROOT"/assets/*.sh); rc=$?
if [ "$n_hit$n_miss" != 50 ]; then
  report "no shipped shell names a branch by git's short form" no "matcher self-test: $n_hit of 5 hits, $n_miss of 0 misses"
elif [ "$rc" -ne 0 ]; then
  report "no shipped shell names a branch by git's short form" no "awk exited $rc, so nothing was read"
elif [ -n "$reads" ]; then
  report "no shipped shell names a branch by git's short form" no "$(printf '%s' "$reads" | sed "s|$ROOT/||" | tr '\n' ';')"
else
  report "no shipped shell names a branch by git's short form" ok
fi

# 190. #233 — a gate-lib.sh that predates the two readers this spec added. Without a guard the
#      gate still blocked, since a missing gate_head_branch exits 127 and reaches the naming
#      line's `*)` arm — but that arm says the ref store is damaged and sends the person to repair
#      a healthy repository, every turn. A missing gate_ref_commit was quieter: the base came back
#      empty and the gate went on, naming every branch as unshipped. Either one is the library
#      being older than the gate, and the remedy is quality-gate.sh's: re-copy hooks/. Review
#      round 1's MEDIUM. The fixture is one the gate is silent on when healthy.
#
#      #191 added a third reader, gate_tree_names, and AC8 holds it to the same guard. Without
#      one this fixture is silent, since its spec is in the working tree and the reader is never
#      called; where it is called, the missing function's 127 is not the 1 the fallback returns
#      on, so the gate would go on to block with `command not found` on the stderr it hands over.
for fn in gate_head_branch gate_ref_commit gate_tree_names; do
  fixture r make_repo "skew-$fn" 1
  python3 - "$r" "$fn" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "hooks", "gate-lib.sh")
src = p.read_text()
i = src.index(sys.argv[2] + "() {")
j = src.index("\n}\n", i) + 3
p.write_text(src[:i] + src[j:])
PYEOF
  out=$(run_gate "$r"); err=$(cat "$TMP/err")
  case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
  case "$out" in *"predates $fn"*"Re-copy the plugin's hooks/"*) c2=ok ;; *) c2=no ;; esac
  case "$out" in *"ref store"*) c3=no ;; *) c3=ok ;; esac
  [ "$c1$c2$c3" = "okokok" ] && report "a gate-lib without $fn blocks the review gate with the re-copy remedy" ok \
    || report "a gate-lib without $fn blocks the review gate with the re-copy remedy" no "exit=$c1 names-fn-and-remedy=$c2 no-damage-claim=$c3 ($out)"
done

# 78. Standing on a spec branch of your own does not buy silence about someone else's. Without
#     this, `git checkout -b` onto a directory holding a task-less spec is a second one-command
#     bypass: the current branch's own checks return early at "no tasks authored" and the
#     repository-wide question is never reached.
fixture r make_repo ownspec 1; park_spec "$r" 12-parked 0
out=$(run_gate "$r")
case "$out" in *"exit=2"*) report "an unfinished spec of your own does not hide another branch" ok ;;
                        *) report "an unfinished spec of your own does not hide another branch" no "$out" ;; esac

# 79. Nor does standing on a MERGED branch, which returns early for a reason that says nothing
#     about the rest of the repository.
fixture r make_repo mergedstand 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git merge -q 9-feature \
  && git update-ref refs/remotes/origin/main refs/heads/main && git checkout -q 9-feature ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) report "a merged current branch does not hide another branch" ok ;;
                        *) report "a merged current branch does not hide another branch" no "$out" ;; esac

# 80. The other half, and the one that decides whether this is a gate people keep: a parked
#     branch still being implemented is NOT finished work, so it is silent. This is the state
#     the baseline round trip to main runs in (#26's comment), for both the author and the
#     reviewer, and blocking it would be the false block that gets the gate switched off.
fixture r make_repo parkedopen 1; park_spec "$r" 12-parked 1
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a parked branch mid-implementation stays silent" ok ;;
                        *) report "a parked branch mid-implementation stays silent" no "$out" ;; esac

# 81. A parked branch that WAS reviewed is silent — the receipt is what clears it, from
#     anywhere. The receipt commit lands after the reviewed sha and must not read as stale.
fixture r make_repo parkedclean 1; park_spec "$r" 12-parked 0 CLEAN
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a parked branch with a CLEAN receipt stays silent" ok ;;
                        *) report "a parked branch with a CLEAN receipt stays silent" no "$out" ;; esac

# 82. A merged parked branch is silent, for the same reason case 8 is: on install, every
#     historical branch would otherwise trip a gate about work that shipped.
fixture r make_repo parkedmerged 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git merge -q 12-parked \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a merged parked branch stays silent" ok ;;
                        *) report "a merged parked branch stays silent" no "$out" ;; esac

# 83. Two shapes of debris, both silent. A `.specs/` directory whose branch no longer exists
#     is a shipped spec left behind by a sweep that has not run; a directory with no spec.md
#     at all is real on this repository's own main today. Neither is unreviewed work, and a
#     gate that blocked on either would be blocking on litter.
fixture r make_repo debris 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git merge -q 12-parked \
  && git update-ref refs/remotes/origin/main refs/heads/main \
  && git branch -qD 12-parked && mkdir -p .specs/109-swept-away ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a deleted branch and an empty spec directory are litter, not work" ok ;;
                        *) report "a deleted branch and an empty spec directory are litter, not work" no "$out" ;; esac

# Squash-merge <branch> into main and publish main as origin/main.
#
# Cases 8 and 82 above keep their `git merge -q` fixture; these are the siblings they needed.
# A suite that covers only the merge style the project does NOT use is the whole of #182 — both
# of those cases passed for three releases while the skip they assert never fired once here.
squash_merge() { ( cd "$1" && git checkout -q main && git merge --squash -q "$2" >/dev/null \
  && git commit -qm "squashed $2 (#1)" \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1; }

# 132. #182 AC1, the scan — case 82 under this project's own merge style. A squash merge writes
#      a commit with no parent link to the branch, so the tip is never an ancestor of the base
#      and the `merge-base --is-ancestor` in scan_other_branches can never succeed again. The
#      skip therefore needs evidence that the WORK reached the base, not that the commit did.
#      Named by function rather than by line: this change moves both skip sites, so a line
#      number written here is wrong by the time the commit that writes it lands.
fixture r make_repo sqparkedmerged 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a squash-merged parked branch stays silent" ok ;;
                        *) report "a squash-merged parked branch stays silent" no "$out" ;; esac

# 133. #182 AC1, the current branch — case 8's sibling. The same defect in
#      check_current_branch, and the commoner case: you merge your own pull request and stay
#      standing on the branch.
fixture r make_repo sqmergedstand 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a squash-merged branch you are standing on stays silent" ok ;;
                        *) report "a squash-merged branch you are standing on stays silent" no "$out" ;; esac

# 134. #182 AC2 — the fail-open the fix must not open, and the reason the skip cannot rest on
#      the spec's presence alone. Merge, then carry on committing source to the same branch:
#      the slug is in the base, but the branch now holds work nobody reviewed. A slug reaching
#      the base is a fact about the SPEC, not about the branch, and reading the first as the
#      second is #26's defect returning through the door built to close its side effects.
#
#      RED-CAPABLE under the named mutation "skip on evidence alone" — `return 0` in
#      gate_work_reached_base immediately after the `git cat-file -e` pair, dropping the
#      footprint half. Measured, not assumed, and re-measured after every case added since:
#      that mutation takes this case red on both paths and SEVENTEEN cases red in total —
#      every case whose fixture puts a spec on the base. That is NOT the same set as "every
#      case that asserts a block", which is what this comment claimed for two rounds: many
#      block-asserting cases stay green under it. Re-measure this number when adding a case.
#      make_repo commits its spec on main at init, so every fixture satisfies the evidence half
#      from its first commit, and a skip resting on evidence alone disarms the gate outright.
#      The blast radius is the argument: step 1 is a filter, never a verdict.
fixture r make_repo sqcarriedon 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && echo carried >> src/main.txt \
  && git commit -qam "work after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a shipped branch that carried on is not skipped" ok \
  || report "a shipped branch that carried on is not skipped" no "standing=$c1 scan=$c2 names=$c3"

# 135. #182 AC3 — a true merge commit, which this suite did not have before this change. Seven
#      cases merged: 8, 79, 82, 83, 94, 96 and 97, the last three through park_spec_on. Every
#      one of them merges a base that has NOT moved, so all seven fast-forward and not one
#      produces a merge commit; case 138 adds an eighth fast-forward. That is #182's own shape
#      one style over — a fixture asserting a general property while exercising a single case
#      of it. This comment's own count was wrong in each of three review rounds, the last time
#      because it was written in the present tense about a file this branch was still adding
#      to. Recount against the file, and say which file you counted.
#
#      NOT red-capable by a single-arm mutation, and that was measured rather than assumed:
#      under "drop the ancestry arm" this case stays green, because gate_work_reached_base
#      answers the merge-commit shape too. Two arms cover it, so no one mutation removes the
#      refusal. Case 138 is where ancestry is pinned on its own.
fixture r make_repo noffmerged 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git merge -q --no-ff -m "merge commit" 12-parked \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1
out=$(run_gate "$r"); mc=$( cd "$r" && git rev-list --count --merges HEAD )
case "$out$mc" in *"exit=0"*1*) report "a branch joined by a real merge commit stays silent" ok ;;
                             *) report "a branch joined by a real merge commit stays silent" no "$out merges=$mc" ;; esac

# 136. #182 AC1 and AC3 after the sweep, and the case that pins two decisions at once.
#
#      `archive` git-mv's a shipped spec into .specs/_archive/, so the slug leaves the location
#      the skip looks in first — which is why both locations count and neither alone does.
#      And that `git mv` is a LATER commit touching the very paths the anchor is resolved from,
#      so an anchor taken as the last such commit instead of the first would land on it and
#      compare the branch against a tree it never had. RED-CAPABLE under the named mutation
#      "drop --reverse", which flips this case alone. The commit ORDER below is what makes that
#      true and is not incidental: review round 1 measured the first cut, where the sweep
#      landed before the later work, and the mutation was undetectable — the mv commit's tree
#      still matched the branch at src/main.txt, so both anchors agreed. The later work has to
#      come first, or this case pins two of its three claims and silently drops the third.
#
#      The base also moves on afterwards, at the same file the branch touched. That is what
#      rules out comparing the branch against the base's tip: it is silent here, and it would
#      go back to blocking the moment anyone touched src/main.txt again.
fixture r make_repo sqarchived 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q main && mkdir -p .specs/_archive \
  && echo later >> src/main.txt && git commit -qam "later work on main, same file" \
  && git mv .specs/12-parked .specs/_archive/12-parked \
  && git commit -qm "archive the shipped spec" \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a swept spec still clears its branch, and a moving base does not un-clear it" ok ;;
                        *) report "a swept spec still clears its branch, and a moving base does not un-clear it" no "$out" ;; esac

# 137. #182 AC4 — evidence absent is not evidence of shipping. The branch's source reached the
#      base, byte for byte, but its spec never did: the slug is in neither location, so the
#      skip must not fire and the branch is gated exactly as it was before this change.
#      Fail closed, and degrade to the status quo rather than to silence.
#
#      RED-CAPABLE under the named mutation "no evidence reads as shipped", which takes BOTH
#      guards: `|| :` in place of the `git cat-file -e` pair's `|| return 1`, and
#      `|| _wanchor="$_wbase"` in place of the anchor's. Measured: either alone leaves this
#      case green, because the other still refuses — the anchor cannot resolve for a slug that
#      is nowhere on the base. Removing both flips exactly this case and nothing else in the
#      suite, since it is the only fixture whose source matches the base with its spec missing.
fixture r make_repo sqspecmissing 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git checkout 12-parked -- src/main.txt \
  && git commit -qm "source only — the spec never reached the base" \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"12-parked"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "source in the base without its spec is not a skip" ok \
  || report "source in the base without its spec is not a skip" no "exit=$c1 names=$c2"

# 138. #182 — what ancestry, and only ancestry, still answers. `archive` moves a shipped spec
#      to .specs/_archive/, but nothing stops a project deleting one outright, and then the
#      slug is in neither location while the branch is plainly merged. The evidence arm refuses
#      (correctly — it has nothing to read) and ancestry carries it.
#
#      This is the case that justifies keeping both arms rather than replacing one with the
#      other, which #182 left open. RED-CAPABLE under the named mutation "drop the ancestry
#      arm" — `false ||` in place of the `git merge-base --is-ancestor` call at either site —
#      which flips this case alone; case 135 stays green under the same mutation, which is how
#      the two arms were shown to overlap everywhere except here.
fixture r make_repo specdeleted 1; park_spec "$r" 12-parked 0
( cd "$r" && git checkout -q main && git merge -q 12-parked \
  && git rm -rq .specs/12-parked && git commit -qm "spec deleted outright, not archived" \
  && git update-ref refs/remotes/origin/main refs/heads/main ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) report "a merged branch whose spec was deleted is carried by ancestry" ok ;;
                        *) report "a merged branch whose spec was deleted is carried by ancestry" no "$out" ;; esac

# 139. #182 AC2 with a footprint of more than ONE file, which is the shape every other fixture
#      in this suite lacks — park_spec touches src/main.txt and nothing else.
#
#      Found in T3, on live data rather than by reading: the first cut passed the footprint to
#      awk with `-v foot="$list"`, and a `-v` assignment cannot carry a newline. BSD awk warns
#      `newline in string` and truncates at the first path; the warning goes to stderr, which a
#      Stop hook hands straight to the user. Truncated, the intersection sees only the first
#      file, so a branch that carried on in any OTHER file reads as shipped and goes silent —
#      a fail-open produced by quoting, one layer down from #1 and invisible to a suite whose
#      footprints are all one element long.
#
#      So the branch here touches two files and carries on in the SECOND. It also asserts the
#      gate's stderr carries no awk diagnostics: a gate that works while complaining is one
#      nobody trusts, and the complaint is what says the list was cut.
fixture r make_repo sqmultifile 1
( cd "$r" && git checkout -q -b 12-parked main && mkdir -p .specs/12-parked \
  && printf '# Spec: parked\n- Slug: 12-parked   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-parked/spec.md \
  && echo a >> src/main.txt && echo b > src/other.txt \
  && git add .specs/12-parked src/main.txt src/other.txt && git commit -qm "two files" ) >/dev/null 2>&1
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && echo carried >> src/other.txt \
  && git commit -qam "carried on, in the second file only" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$err" in *"12-parked"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *awk:*|*"newline in string"*) c3=no ;; *) c3=ok ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a multi-file footprint is not truncated to its first path" ok \
  || report "a multi-file footprint is not truncated to its first path" no "blocks=$c1 names=$c2 clean-stderr=$c3"

# 140. #182 AC4 — a `- Source globs:` value that git REJECTS must not read as shipped.
#
#      Review round 1's BLOCKER. `git diff` exiting 128 prints nothing, and nothing is exactly
#      what a branch with no footprint prints, so emptiness cannot carry both meanings. The
#      value is consumer-authored and nothing validates it — assets/check-steering-anchors.sh
#      says in its own header that it judges only whether a hook can honour a value, which for
#      this line is whether the reader sees it, never whether git accepts it — so
#      `:(globs)` for `:(glob)`, a typo that echoes the key's own name, silenced the gate on
#      both call sites with no diagnostic anywhere. That is the fail-open this whole change
#      exists to close, reintroduced one git call below the one T3 caught.
#
#      The branch here is squash-merged AND carried on, so the only thing that can silence it
#      is the skip firing wrongly. Exit status, not emptiness, is what tells the two apart.
#
#      Pins the FORK diff's guard only, and that is measured: the rejected pathspec makes the
#      first `git diff` fail, so the anchor diff is never reached and dropping ITS guard leaves
#      the suite green. The two are symmetric and the second is unpinned — a fixture would need
#      the anchor commit's tree unreadable while the fork's is not, which no cheap fixture
#      produces. Recorded rather than implied, because an over-claimed mutation record is the
#      thing two earlier rounds of this same spec had to correct.
fixture r make_repo sqbadglobs 1 "':(globs)**/*.txt'"; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && echo carried >> src/main.txt \
  && git commit -qam "work after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a pathspec git rejects does not read as shipped" ok \
  || report "a pathspec git rejects does not read as shipped" no "standing=$c1 scan=$c2 names=$c3"

# 141. #182 AC4's last clause — a shallow clone must not be QUIETER than a full one.
#
#      Round 2 found this argued in prose and pinned nowhere. Measured at depth 1, rather than
#      reasoned: step 1's `cat-file` succeeds and the anchor DOES resolve — to the grafted tip
#      — and it is `git merge-base` that refuses, the branch and the base being two grafted
#      tips with no common ancestor. The full clone of this same fixture is silent (case 132);
#      this one blocks. Louder is allowed and quieter is not, which is the whole of the clause.
#
#      RED-CAPABLE under the named mutation "an unresolvable fork reads as the base" — both
#      `|| return 1` arms on `_wfork` replaced by `|| _wfork="$_wbase"` — which flips this case
#      alone. It takes both arms: three guards defend this refusal and no single-line removal
#      reaches it, which is why round 2's version of this case shipped with no record at all.
fixture r make_repo sqshallow 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
sc="$TMP/sqshallow-clone"
if git clone -q --depth 1 --no-single-branch "file://$r" "$sc" 2>/dev/null \
   && [ "$( cd "$sc" && git rev-parse --is-shallow-repository 2>/dev/null )" = true ]; then
  ( cd "$sc" && git checkout -q -b 12-parked origin/12-parked && git checkout -q main ) >/dev/null 2>&1
  out=$(run_gate "$sc"); err=$(cat "$TMP/err")
  case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
  case "$err" in *"12-parked"*) c2=ok ;; *) c2=no ;; esac
  [ "$c1$c2" = "okok" ] && report "a shallow clone is louder than a full one, never quieter" ok \
    || report "a shallow clone is louder than a full one, never quieter" no "blocks=$c1 names=$c2"
else
  note_skip "a shallow clone is louder than a full one, never quieter" \
            "git clone --depth 1 over file:// did not produce a shallow repository here"
fi

# 142. #182 AC2 — carry-on that REVERTS, which every other carry-on case misses because they
#      all add. Review round 3's HIGH.
#
#      The footprint was a net tree diff, `git diff <fork> <tip>`, so a path the branch changed
#      and then changed back is simply absent from it. Add a file, squash-merge, then `git rm`
#      it on the branch: fork and tip agree at that path because neither has it, the footprint
#      comes back empty, and the empty-footprint return reads that as "nothing to review". The
#      branch's tree now differs from the base at a shipped path that nobody reviewed — a new
#      silence over work the base does not hold, which is the one direction `- Owns:` forbids.
#      Before this change the same branch blocked, so the fix had opened it.
#
#      The footprint is now taken from the branch's own commits rather than its net tree, which
#      keeps the scoping the design needs — what landed on the base between the fork and the
#      squash is still not in the branch's log — while making the empty case mean what its
#      comment claims. RED-CAPABLE under the named mutation "net footprint":
#      `git diff --name-only "$_wfork" "$_wtip"` in place of the `git log` form, which takes
#      this case red on both call sites and leaves the rest of the suite green.
fixture r make_repo sqreverted 1
( cd "$r" && git checkout -q -b 12-parked main && mkdir -p .specs/12-parked \
  && printf '# Spec: parked\n- Slug: 12-parked   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-parked/spec.md \
  && echo new > src/a.txt \
  && git add .specs/12-parked src/a.txt && git commit -qm "add src/a.txt" ) >/dev/null 2>&1
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && git rm -q src/a.txt \
  && git commit -qm "remove the shipped file — nobody reviewed this" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "carry-on that reverts a shipped path is not skipped" ok \
  || report "carry-on that reverts a shipped path is not skipped" no "standing=$c1 scan=$c2 names=$c3"

# 143. #182 AC2 — carry-on inside a MERGE COMMIT. Review round 4's HIGH, and the shape that
#      shows the two readings of "what did this branch touch" are complements, not rivals.
#
#      `git log --name-only` prints no diff for a merge commit, so content that exists only
#      there — a conflict fixup, or a hand edit made between `git merge --no-commit` and the
#      commit — is invisible to a commit-derived footprint. The net tree diff sees it, because
#      it compares trees and does not care how they got that way. And the net diff is blind to
#      case 142's revert, which the log catches. Measured on this fixture: the log footprint is
#      {src/a.txt} and the net footprint is {src/b.txt}, and the unreviewed edit is in b.
#
#      So the footprint is the UNION. It can only ever grow, and a larger footprint intersects
#      more, so the skip fires less — the fail-closed direction, which is why widening is the
#      safe way to be wrong here. RED-CAPABLE under either half alone: drop the `git log` term
#      and case 142 goes red, drop the `git diff` term and this one does.
fixture r make_repo sqmergefixup 1
( cd "$r" && git checkout -q main && echo b0 > src/b.txt \
  && git add src/b.txt && git commit -qm "b exists on main" \
  && git checkout -q -b 12-parked main && mkdir -p .specs/12-parked \
  && printf '# Spec: parked\n- Slug: 12-parked   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-parked/spec.md \
  && echo a > src/a.txt && git add .specs/12-parked src/a.txt && git commit -qm "add src/a.txt" ) >/dev/null 2>&1
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q main && echo b1 >> src/b.txt && git commit -qam "main moves on at src/b.txt" \
  && git update-ref refs/remotes/origin/main refs/heads/main \
  && git checkout -q 12-parked && { git merge --no-commit --no-ff -q main >/dev/null 2>&1 || true; } \
  && echo "fixup nobody reviewed" >> src/b.txt && git add -A \
  && git commit -qm "merge main, with a fixup inside the merge commit" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "an edit made inside a merge commit is not skipped" ok \
  || report "an edit made inside a merge commit is not skipped" no "standing=$c1 scan=$c2 names=$c3"

# 160. #207 — the freshness check's word-split, which no case pinned. gate_spec_review_state
#      leaves `$_globs` unquoted on purpose: `- Source globs:` holds several `:(glob)` patterns
#      and each has to reach git as its own pathspec (#1). shellcheck reports that as SC2086, and
#      the edit it invites — quoting — left this suite at 163/0/0 on 2026-09-27, because every
#      fixture's line held ONE glob, and one glob quoted is still one pathspec. Quoted, a line of
#      several is a single pathspec whose pattern is the rest of the line; git matches nothing,
#      `_changed` is empty, and an empty diff reads as a current receipt. The gate passes, and
#      says nothing, on this repository's own nine-glob line.
#
#      So the line here holds TWO patterns and the file that moves matches only the second. The
#      docs-only commit first is the control: it must stay silent under the same line, which is
#      what proves the line was READ — gate-lib.sh falls back to `*` when the read comes back
#      empty, and under that fallback the blocking half passes for the wrong reason.
#
#      RED-CAPABLE under the named mutation "quote $_globs" — `"$_globs"` at the freshness
#      check's `git diff`. The directive above that line names this case. Measured in the spec's
#      mutation record, one line quoted at a time.
fixture r make_repo multiglobstale 0 ':(glob)docs/*.md :(glob)src/*.txt'
printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(cd "$r" && git rev-parse HEAD)" > "$r/.specs/9-feature/.review-receipt"
( cd "$r" && echo note > NOTES.md && git add NOTES.md && git commit -qm docs ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && echo three >> src/main.txt && git commit -qam more ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"src/main.txt"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "a line of several globs reaches the freshness check one pathspec per glob" ok \
  || report "a line of several globs reaches the freshness check one pathspec per glob" no "docs-silent=$c1 blocks=$c2 names=$c3"

# 161. #207 — the skip's anchor diff, `_wnow`, under the same line. gate_work_reached_base
#      expands `$_wglobs` three times, unquoted for the reason above, and shellcheck reports all
#      three. Quoted at the anchor diff, `_wnow` is empty, the intersection is empty, and the
#      function returns 0 for a branch that carried on after its squash — case 134's fail-open,
#      reopened by a quote. Quoting the footprint PAIR (`_wlog` and `_wnet`) together empties the
#      footprint and reaches the same return one step earlier. Quoting either of the pair alone
#      does NOT go red here, because the two are complements and the other still sees this
#      carry-on; cases 162 and 163 pin each on its own.
#
#      Control first, as in 160: a docs-only carry-on under the same line stays silent.
#
#      RED-CAPABLE under "quote $_wglobs" at the `_wnow` diff, and under quoting `_wlog` and
#      `_wnet` together. Measured in the spec's mutation record.
fixture r make_repo multiglobcarried 1 ':(glob)docs/*.md :(glob)src/*.txt'; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && echo note > NOTES.md && git add NOTES.md \
  && git commit -qm "docs after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c0=ok ;; *) c0=no ;; esac
( cd "$r" && echo carried >> src/main.txt && git commit -qam "work after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a line of several globs reaches the skip's anchor diff one pathspec per glob" ok \
  || report "a line of several globs reaches the skip's anchor diff one pathspec per glob" no "docs-silent=$c0 standing=$c1 scan=$c2 names=$c3"

# 162. #207 — the skip's log footprint, `_wlog`, under the same line: case 142's revert, which
#      only the log sees. Quoted there, `_wlog` is empty; `_wnet` is empty too on this shape,
#      because fork and tip agree at a path neither has; the footprint is empty, and the empty
#      footprint reads as "nothing to review". Case 161 cannot see this quote — its carry-on is
#      in the net diff as well — which is why this shape gets a multi-glob copy of its own.
#
#      RED-CAPABLE under "quote $_wglobs" at the `git log` footprint, alone. Also red under the
#      anchor-diff quote, as every carry-on shape is. Measured in the spec's mutation record.
fixture r make_repo multiglobreverted 1 ':(glob)docs/*.md :(glob)src/*.txt'
( cd "$r" && git checkout -q -b 12-parked main && mkdir -p .specs/12-parked \
  && printf '# Spec: parked\n- Slug: 12-parked   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-parked/spec.md \
  && echo new > src/a.txt \
  && git add .specs/12-parked src/a.txt && git commit -qm "add src/a.txt" ) >/dev/null 2>&1
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && echo note > NOTES.md && git add NOTES.md \
  && git commit -qm "docs after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c0=ok ;; *) c0=no ;; esac
( cd "$r" && git rm -q src/a.txt && git commit -qm "remove the shipped file — nobody reviewed this" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a line of several globs reaches the skip's log footprint one pathspec per glob" ok \
  || report "a line of several globs reaches the skip's log footprint one pathspec per glob" no "docs-silent=$c0 standing=$c1 scan=$c2 names=$c3"

# 163. #207 — the skip's net footprint, `_wnet`, under the same line: case 143's fixup inside a
#      merge commit, which only the tree diff sees. Quoted there, `_wnet` is empty, the footprint
#      is the log's {src/a.txt} alone, the anchor diff is {src/b.txt}, and the two do not meet —
#      the skip fires over an edit nobody reviewed. Case 161 cannot see this quote either.
#
#      RED-CAPABLE under "quote $_wglobs" at the `git diff` footprint, alone. Also red under the
#      anchor-diff quote. Measured in the spec's mutation record.
fixture r make_repo multiglobfixup 1 ':(glob)docs/*.md :(glob)src/*.txt'
( cd "$r" && git checkout -q main && echo b0 > src/b.txt \
  && git add src/b.txt && git commit -qm "b exists on main" \
  && git checkout -q -b 12-parked main && mkdir -p .specs/12-parked \
  && printf '# Spec: parked\n- Slug: 12-parked   Status: approved\n\n## 3. Tasks (TDD-ordered)\n- [x] T1: done\n' > .specs/12-parked/spec.md \
  && echo a > src/a.txt && git add .specs/12-parked src/a.txt && git commit -qm "add src/a.txt" ) >/dev/null 2>&1
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q main && echo b1 >> src/b.txt && git commit -qam "main moves on at src/b.txt" \
  && git update-ref refs/remotes/origin/main refs/heads/main \
  && git checkout -q 12-parked && echo note > NOTES.md && git add NOTES.md \
  && git commit -qm "docs after the merge" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c0=ok ;; *) c0=no ;; esac
( cd "$r" && { git merge --no-commit --no-ff -q main >/dev/null 2>&1 || true; } \
  && echo "fixup nobody reviewed" >> src/b.txt && git add -A \
  && git commit -qm "merge main, with a fixup inside the merge commit" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
( cd "$r" && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"12-parked"*) c3=ok ;; *) c3=no ;; esac
[ "$c0$c1$c2$c3" = "okokokok" ] && report "a line of several globs reaches the skip's net footprint one pathspec per glob" ok \
  || report "a line of several globs reaches the skip's net footprint one pathspec per glob" no "docs-silent=$c0 standing=$c1 scan=$c2 names=$c3"

# 144. The scan's own route to silence for a branch with no spec, which review round 4 found
#      asserted in a comment and pinned by nothing. Case 83 covers the CURRENT-branch route,
#      where check_current_branch returns at the absent spec.md. This is the other one: a
#      branch that is not the current one, not an ancestor of the base, and has no spec of its
#      own, so the scan consults ancestry, gets false, and then gets an empty state back.
#
#      Cases 1-7 were cited for this and do not reach it: make_repo builds no origin/*, so the
#      base falls through to the local main, main is the only other ref, and a branch is its
#      own ancestor — the scan skips it at the ancestry arm before ever asking about its spec.
#
#      RED-CAPABLE under the named mutation "an absent spec reads as unreviewed": in
#      gate_spec_review_state, `[ "$_rc" -eq 1 ] && return 0` returning `no-receipt` instead.
fixture r make_repo scanroute 1
( cd "$r" && git checkout -q -b unrelated 9-feature && echo more >> src/main.txt \
  && git commit -qam "work on a branch with no spec of its own" \
  && git checkout -q main ) >/dev/null 2>&1
out=$(run_gate "$r"); anc=$( cd "$r" && git merge-base --is-ancestor unrelated main 2>/dev/null && echo yes || echo no )
case "$out$anc" in *"exit=0"*no) report "a spec-less branch is silent through the scan, not only the current-branch path" ok ;;
                             *) report "a spec-less branch is silent through the scan, not only the current-branch path" no "$out ancestor=$anc" ;; esac

# 146. #177 AC1 — the gap between the two readers, which is exactly one branch wide. The
#      current-branch path reads the WORKING TREE, deliberately, so an uncommitted spec edit
#      counts; the scan then skips that same ref BY NAME, because the current-branch path is
#      supposed to have answered for it. Take the spec out of the working tree without
#      committing the deletion and neither reader looks at the branch's own tree: the first
#      returns at the absent file, the second was told the branch is spoken for. Every OTHER
#      branch in the same repository is read from its own tree and reported.
#
#      A sparse checkout excluding `.specs/`, or a partial worktree, reaches this with nobody
#      deleting anything. `rm` is the shortest fixture for the same state.
#
#      RED-CAPABLE under the named mutation "an absent working-tree spec is nothing to gate":
#      in check_current_branch, restoring `[ -f "$spec" ] || return 0` in place of the fallback
#      read. That is the code as it shipped before this change, and it exits 0 here.
fixture r make_repo wtgone 0
( cd "$r" && rm .specs/9-feature/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
committed=$( cd "$r" && git cat-file -e "HEAD:.specs/9-feature/spec.md" 2>/dev/null && echo yes || echo no )
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$out" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"9-feature"*) c3=ok ;; *) c3=no ;; esac
# AC7. The remedy names a file the author cannot see, so the message has to say why it is not
# there and which tree the answer came from. Without this the block reads as the gate
# hallucinating a file, and a gate that looks broken is a gate switched off.
case "$err" in *"not in your working tree"*) c4=ok ;; *) c4=no ;; esac
# The fixture only means anything while the spec really is committed on the branch.
[ "$committed" = yes ] && c5=ok || c5=no
# Pinned since #191, by case 197: what the two unreadable states say when the read came from
# the branch's own tree. This note used to say NOT PINNED, because reaching either state there
# needed `git cat-file -e` to succeed and `git show` to fail on the same object, and nothing a
# throwaway repository can do in one line produced that. The existence test no longer asks the
# object, so a tree that names an object nobody wrote reaches both.
#
# AC5. Reported ONCE, and by a path that can speak in the second person. The alternative fix
# — letting the scan stop skipping this ref by name — would report it under a headline saying
# "a branch other than the one this turn is on", which is false about the branch you are
# standing on. The absence of that sentence is what says which path answered.
case "$err" in *"other than the one this turn is on"*) c6=no ;; *) c6=ok ;; esac
[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] \
  && report "a spec committed on the branch and gone from the working tree still blocks" ok \
  || report "a spec committed on the branch and gone from the working tree still blocks" no \
     "exit=$c1 json=$c2 names-branch=$c3 names-the-tree=$c4 committed=$c5 second-person=$c6"

# 147. #177 AC4 — the fallback is a fallback. The working tree is read FIRST and its answer
#      stands, which is #26's deliberate choice and the reason an uncommitted spec edit counts;
#      a fix that reached for the branch's own tree whenever it could would silence exactly the
#      author who is mid-edit. Both directions, because either alone is satisfied by a gate that
#      always reads one tree:
#
#        working tree open   + committed ticked  -> silent  (still implementing)
#        working tree ticked + committed open    -> blocks  (finished, unreviewed)
#
#      RED-CAPABLE under the named mutation "the branch's own tree always wins": setting
#      `tree=HEAD` unconditionally in check_current_branch inverts both halves at once. Run
#      rather than reasoned — the mutation takes both halves red, and seven other cases with
#      them. #185 is that a reviewer cannot check this claim, so the author says which it is.
fixture r make_repo wtopen 0
( cd "$r" && sed 's/^- \[x\] T1/- [ ] T1/' .specs/9-feature/spec.md > "$TMP/s" \
  && cp "$TMP/s" .specs/9-feature/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r")
committed=$( cd "$r" && git show "HEAD:.specs/9-feature/spec.md" | grep -c '^- \[x\] T1' )
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
[ "$committed" = 1 ] && c2=ok || c2=no

fixture r make_repo wtticked 1
( cd "$r" && sed 's/^- \[ \] T1/- [x] T1/' .specs/9-feature/spec.md > "$TMP/s" \
  && cp "$TMP/s" .specs/9-feature/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
committed=$( cd "$r" && git show "HEAD:.specs/9-feature/spec.md" | grep -c '^- \[ \] T1' )
case "$out" in *"exit=2"*) c3=ok ;; *) c3=no ;; esac
[ "$committed" = 1 ] && c4=ok || c4=no
# ...and the message is the one that shipped before #177. The note is appended to all six
# blocks, so a working-tree read that carries it means every existing message changed.
case "$err" in *"working tree"*) c5=no ;; *) c5=ok ;; esac

[ "$c1$c2$c3$c4$c5" = "okokokokok" ] \
  && report "the working tree answers for the current branch, in both directions" ok \
  || report "the working tree answers for the current branch, in both directions" no \
     "open-silent=$c1 committed-ticked=$c2 ticked-blocks=$c3 committed-open=$c4 no-note=$c5"

# 148. #177 AC3 — the fourth cell of {spec in the working tree} x {spec in the branch's own
#      tree}, on the CURRENT branch: neither. Cases 83 and 144 cover the two litter shapes from
#      elsewhere in the repository; this is the one the new fallback reaches first, and a
#      gate that answered it wrong would fire on every ordinary branch in every project.
#
#      NOT RED-CAPABLE under any single mutation of the code as it stands, and that is worth
#      writing down rather than dressing up: the silence here is over-determined. Drop the
#      `|| return 0` from the existence test, widen it from the file to the directory, or set
#      `tree=HEAD` unconditionally, and the case still passes — gate_spec_review_state reads an
#      absent spec from HEAD and returns the empty state, which is silence by the other route.
#      This file's own precedent — the comment following case 90's second fixture — says a case
#      that cannot fail asserts a property nobody pinned, so this one states what it DOES
#      constrain: the next change to this
#      function is #176, a default `*)` arm that blocks on any state the `case` does not
#      recognise, and the first refactor to route both readers through one helper will want to
#      give "no spec at all" a state name. On that day this case is the difference between a
#      name that means silence and one that reaches the new arm.
#
#      #191 was that helper, and the case is red-capable now. The mutations above were of the
#      line `gate_tree_names` replaced. Under "a path the tree does not name is a 2" — the
#      reader ending `[ -n "$_tn" ] || return 2` — both halves go red, with case 196's.
fixture r make_repo nospecbranch 1
( cd "$r" && git checkout -q -b 12-nospec 9-feature && echo more >> src/main.txt \
  && git commit -qam "work with no spec of its own" ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
# The same branch with the directory present and empty — `archive` leaves this shape behind,
# and `[ -f ]` and the tree reader must both decline on it.
( cd "$r" && mkdir -p .specs/12-nospec ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = "okok" ] && report "a current branch with no spec in either tree is silent" ok \
  || report "a current branch with no spec in either tree is silent" no "no-dir=$c1 empty-dir=$c2"

# 149. #177 AC6 — the merged-work skip still reaches the branch through the fallback. Case 133
#      is this case with the spec in the working tree; take it out and the question has to
#      survive the new route, or every shipped-but-undeleted branch blocks every turn for
#      anyone whose checkout does not carry `.specs/`. The skip runs BEFORE any state is read
#      and asks git objects rather than the working tree, so the order inside the function is
#      what this pins.
#
#      RED-CAPABLE under the named mutation "the merged-work skip stops guarding": replacing
#      its `return 0` with `:`, so the fallback answers for a branch that shipped. Run rather
#      than reasoned — it takes this case red, and two others with it.
fixture r make_repo sqwtgone 1; park_spec "$r" 12-parked 0
squash_merge "$r" 12-parked
( cd "$r" && git checkout -q 12-parked && rm .specs/12-parked/spec.md ) >/dev/null 2>&1
out=$(run_gate "$r")
committed=$( cd "$r" && git cat-file -e "HEAD:.specs/12-parked/spec.md" 2>/dev/null && echo yes || echo no )
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
[ "$committed" = yes ] && c2=ok || c2=no
[ "$c1$c2" = "okok" ] \
  && report "a squash-merged branch whose working tree lacks the spec stays silent" ok \
  || report "a squash-merged branch whose working tree lacks the spec stays silent" no \
     "exit=$c1 committed=$c2"

# 150. #177 AC8 — the receipt comes from the tree the spec came from. Reading the two halves
#      of one question from two different trees is the shape of the defect this change closes,
#      so the fallback moves both or neither. The consequence is stated rather than discovered:
#      with `.specs/` absent from the working tree, a receipt written there alone does not
#      clear the block until it is committed, and the message says so. That fails closed, which
#      is the direction this project's anchor names.
#
#      RED-CAPABLE under the named mutation "the receipt is read from the working tree": in
#      gate_spec_review_state, `_gate_read "" "$_dir/.review-receipt"` in place of
#      `_gate_read "$_ref" ...`. It inverts both halves — the committed receipt stops being
#      found, and the uncommitted one starts being honoured. Run, not reasoned.
fixture r make_repo rcptcommitted 0
( cd "$r" && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(git rev-parse HEAD)" \
     > .specs/9-feature/.review-receipt \
  && git add .specs/9-feature/.review-receipt && git commit -qm receipt \
  && rm .specs/9-feature/spec.md .specs/9-feature/.review-receipt ) >/dev/null 2>&1
out=$(run_gate "$r")
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac

fixture r make_repo rcptworktree 0
( cd "$r" && rm .specs/9-feature/spec.md \
  && printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(git rev-parse HEAD)" \
     > .specs/9-feature/.review-receipt ) >/dev/null 2>&1
out=$(run_gate "$r"); err=$(cat "$TMP/err")
case "$out" in *"exit=2"*) c2=ok ;; *) c2=no ;; esac
# And it has to say WHY a receipt that is right there did not count.
case "$err" in *"until it is committed"*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] \
  && report "the receipt is read from the tree the spec was read from" ok \
  || report "the receipt is read from the tree the spec was read from" no \
     "committed-clears=$c1 worktree-only-blocks=$c2 says-why=$c3"

suite_file_ran review-gate-repository-wide
