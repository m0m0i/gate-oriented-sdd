# --- guards: assets/check-document-set.py -------------------------------------------
#
# #110. `init` chose between a minimum and a full document set and recorded nothing, so the
# harness could not tell "minimum, deliberately" from "full, half-abandoned". The mode is now
# DECLARED in .steering/tech.md and VERIFIED against the filesystem here. The declaration is
# the point: derivation from which files exist cannot distinguish deliberate omission from
# abandonment, which is the whole feature.
#
# The checker is a guard a project OWNS — copied into its scripts/ and named on its
# `- Validators:` line, like check-steering-anchors.sh and check-locks.py — so no hook
# branches on the mode. A gate that branched on mode would be a switch that turns enforcement
# down, which is why AC5 forbids it and why nothing below drives a hook.

# $1 = name, $2 = the `- Mode:` value (empty writes no line at all), $3 = Docs value (optional)
docset_repo() {
  # $2 is read with ${2-} rather than $2: the suite runs under `set -u`, and an unbound $2
  # aborts the subshell, which returns an EMPTY path. Every later `rm "$r/..."` then operates
  # on "/..." and the assertions read whatever the previous case left behind. That is a
  # fixture failure wearing a guard failure's clothes — it cost one red run here, and one of
  # the assertions passed SPURIOUSLY while it lasted, on an error file that was empty because
  # nothing had run at all.
  m=${2-}
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/.steering" "$r/.github/ISSUE_TEMPLATE" "$r/.specs" "$r/.work_logs"
  cp "$ROOT/assets/check-document-set.py" "$r/scripts/"
  chmod +x "$r/scripts/check-document-set.py"
  d=${3:-docs/}
  # A URL is not a path. Seeding it would build a real tree at `$r/https:/example.invalid/docs`,
  # and case 58 would then survive only because add_full_docs is not called for it — red for
  # the right verdict and the wrong reason, one "for symmetry" edit away from going green on a
  # checker that reads a URL as a directory. G-4: a fixture must be able to fail for the reason
  # it claims to test.
  case "$d" in
    *://*) : ;;
    *) mkdir -p "$r/$d" 2>/dev/null || true
       for f in PRD DESIGN BACKLOG; do printf 'x\n' > "$r/$d/$f.md"; done ;;
  esac
  {
    printf '# Tech\n\n'
    printf -- '- Validators: ./scripts/check-document-set.py\n'
    printf -- '- Reviewer: some-reviewer\n'
    printf -- '- Docs: %s\n' "$d"
    [ -n "$m" ] && printf -- '- Mode: %s\n' "$m"
  } > "$r/.steering/tech.md"
  for t in feature bug chore; do printf 'x\n' > "$r/.github/ISSUE_TEMPLATE/$t.md"; done
  echo "$r"
}
add_full_docs() { for f in NORTH_STAR ROADMAP CONTRACT; do printf 'x\n' > "$1/docs/$f.md"; done; }
run_docset() { ( cd "$1" && python3 scripts/check-document-set.py >/dev/null 2>"$TMP/derr"; printf '%s' "$?" ) }

# 56. Both modes verified in both directions, and the mandatory set checked under BOTH.
#
# The control runs first and in both modes: a checker that failed on every input would satisfy
# the accusing halves on its own. The minimum-mode control is the one with no dogfooding in
# this repository — every document the full set names exists here — so it is the half most
# likely to be wrong and is asserted explicitly rather than inferred from the full-mode pass.
fixture r docset_repo ds-full-ok full; add_full_docs "$r"
out=$(run_docset "$r"); [ "$out" = "0" ] && c0=ok || c0=no

fixture r docset_repo ds-min-ok minimum                       # the three optional documents absent
out=$(run_docset "$r"); [ "$out" = "0" ] && c1=ok || c1=no

# full mode, one required document missing: must fail AND name it.
fixture r docset_repo ds-full-gap full; add_full_docs "$r"; rm "$r/docs/CONTRACT.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c2=ok || c2=no
case "$err" in *CONTRACT.md*) c3=ok ;; *) c3=no ;; esac

# minimum mode must NOT report the optional three as missing...
fixture r docset_repo ds-min-quiet minimum
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *CONTRACT.md*|*ROADMAP.md*|*NORTH_STAR.md*) c4=no ;; *) c4=ok ;; esac

# ...but it must still verify the MANDATORY set. A mode that checks nothing is not a mode.
fixture r docset_repo ds-min-gap minimum; rm "$r/docs/BACKLOG.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *BACKLOG.md*) c6=ok ;; *) c6=no ;; esac

# An optional document PRESENT under minimum is not an error: clarify settled that a
# minimum-mode project may run `contract` at any point without changing mode.
fixture r docset_repo ds-min-extra minimum; printf 'x\n' > "$r/docs/CONTRACT.md"
out=$(run_docset "$r"); [ "$out" = "0" ] && c7=ok || c7=no

# The issue templates are part of the set in both modes.
fixture r docset_repo ds-tpl-gap full; add_full_docs "$r"; rm "$r/.github/ISSUE_TEMPLATE/bug.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c8=ok || c8=no
case "$err" in *bug.md*) c9=ok ;; *) c9=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9" = "okokokokokokokokokok" ] \
  && report "both modes verify their own set, in both directions" ok \
  || report "both modes verify their own set, in both directions" no \
     "full-ok=$c0 min-ok=$c1 full-gap-exit=$c2 names-doc=$c3 min-quiet=$c4 min-gap-exit=$c5 names-doc=$c6 min-extra-ok=$c7 tpl-exit=$c8 tpl-names=$c9"

# 57. No mode, an unknown mode, and an unreadable tech.md are a THIRD outcome, never a default.
#
# This is #16 at the newest layer. A checker that reads "no `- Mode:` line" as "minimum"
# reports success having verified the smaller set — indistinguishable from a project that
# chose minimum — and the declaration it exists to enforce is then optional in practice.
# Reachable with no adversarial input at all: any project installed before this feature has
# no line.
fixture r docset_repo ds-nomode ""                    # no `- Mode:` line written
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *Mode*) c2=ok ;; *) c2=no ;; esac

fixture r docset_repo ds-badmode velocity             # a value that is neither minimum nor full
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *velocity*) c4=ok ;; *) c4=no ;; esac

fixture r docset_repo ds-notech full; rm "$r/.steering/tech.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c5=ok || c5=no

fixture r docset_repo ds-unreadable full; add_full_docs "$r"
chmod 000 "$r/.steering/tech.md" 2>/dev/null
if cat "$r/.steering/tech.md" >/dev/null 2>&1; then
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  c6=ok; c7=ok
  note_skip "docset/unreadable-tech-md" "permissions not enforced here (running as root?)"
else
  out=$(run_docset "$r"); err=$(cat "$TMP/derr")
  chmod 644 "$r/.steering/tech.md" 2>/dev/null
  [ "$out" = "1" ] && c6=ok || c6=no
  case "$err" in *"cannot be read"*) c7=ok ;; *) c7=no ;; esac
fi

# A `- Mode:` line the reader cannot parse is the #34 shape: bolded, it yields nothing and
# the file looks right. It must fail as "no mode", not pass on a default.
fixture r docset_repo ds-bolded ""
printf -- '- **Mode: full**\n' >> "$r/.steering/tech.md"
out=$(run_docset "$r"); [ "$out" = "1" ] && c8=ok || c8=no

[ "$c1$c2$c3$c4$c5$c6$c7$c8" = "okokokokokokokok" ] \
  && report "an absent, unknown or unreadable mode fails rather than defaulting" ok \
  || report "an absent, unknown or unreadable mode fails rather than defaulting" no \
     "nomode-exit=$c1 nomode-msg=$c2 bad-exit=$c3 bad-names=$c4 notech=$c5 unreadable-exit=$c6 unreadable-msg=$c7 bolded=$c8"

# 58. Documents in another repository cannot be verified here, and must say so rather than pass.
#
# `- Docs:` may hold "the path/URL of a shared documentation repo in a multi-repo product",
# per init. A URL is not a directory, so every document would read as absent — which would be
# a false RED — and treating it as "nothing to check" would be a false GREEN. Neither is
# acceptable, so it is a named outcome and init does not put this checker on the Validators
# line of a project configured that way.
fixture r docset_repo ds-remote full "https://example.invalid/docs"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"cannot be verified"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"not found"*) c3=no ;; *) c3=ok ;; esac     # must NOT read as absent documents

[ "$c1$c2$c3" = "okokok" ] && report "a remote Docs value is named, not read as absent documents" ok \
  || report "a remote Docs value is named, not read as absent documents" no \
     "exit=$c1 says-unverifiable=$c2 not-reported-as-missing=$c3"


# 60. Trailing whitespace: strict on `Mode`, tolerant on `Docs`, and each says why.
#
# This case exists because the parity fix that produced it was, for one round, an INTENTION.
# `steering_value` dropped `.strip()` so it would return exactly what `sed -n "s/^ *- *KEY: *//p"`
# returns — the Python had been the more PERMISSIVE of the two, accepting a value the hooks
# would not match, which is #34 inverted and the direction that passes silently. Nothing
# asserted it. Restoring `.strip()` reintroduced the divergence with all 71 cases green, so a
# later "tidy up this odd return" commit would have undone it unopposed. G-4: no case, not
# shipped.
#
# The two halves are deliberately asymmetric, and the asymmetry is the thing under test.
# `Mode` is read by a shell consumer, so parity is the stricter behaviour and wins. `Docs` is
# not — gate_steering_value is called for Validators, Source globs, Owns and Reviewer, and the
# anchors guard reads Docs only to test it non-empty — so there is no reader to be stricter
# than, and `Path("docs/ ")` would fail on a directory named " " with the cause invisible in
# rendered Markdown. A single rule applied to both would be wrong at one end or the other.
fixture r docset_repo ds-ws-mode ""; add_full_docs "$r"
printf -- '- Mode: full \n' >> "$r/.steering/tech.md"      # one trailing space
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *whitespace*) c2=ok ;; *) c2=no ;; esac
# exit 1 alone cannot tell the parity fix from the pre-existing "not a mode" branch, so the
# message is asserted too — and asserted NOT to be the unactionable one.
case "$err" in *"is not a mode"*) c3=no ;; *) c3=ok ;; esac

# The mirror: `Docs` with a trailing space must still PASS. Strict here would fire on an
# ordinary steering file and is how a gate gets switched off.
fixture r docset_repo ds-ws-docs full; add_full_docs "$r"
# The assertion below expects a PASS, so a no-op mutation would satisfy it by leaving an
# ordinary repo — silent green. The needle matches byte-for-byte only because docset_repo
# writes `- Docs: %s\n`, so the edit reports whether it applied AND the shell checks it: a
# `raise` alone is not enough, because the shell does not inspect a heredoc python's exit
# status. Found by mutating docset_repo's format string and watching this case stay green.
#
# Not an `assert`: this suite's own guard forbids expressing a safety check that way, since
# `python -O` strips them — #28, found in a guard protecting the receipt schema.
if python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], ".steering", "tech.md")
src = p.read_text()
out = src.replace("- Docs: docs/\n", "- Docs: docs/ \n")
if out == src:
    raise SystemExit("fixture no-op: the `- Docs:` needle no longer matches docset_repo's format")
p.write_text(out)
PYEOF
then cf1=ok; else cf1=no; fi
out=$(run_docset "$r")
{ [ "$out" = "0" ] && [ "$cf1" = ok ]; } && c4=ok || c4=no

# A whitespace-ONLY `- Docs:` is the third state, and it was a fail-open for one round. With
# the strip outside the `or`, a tab is truthy, survives the default, and is then emptied —
# and `pathlib.Path("")` is `.`, a directory that always exists. The guard then verified the
# set at the repository ROOT and, on a project keeping its documents there, exited 0 with a
# success line naming no directory. The anchors guard cannot catch it either: a tab is not
# empty, so it reports `Docs` resolved about the same line.
#
# The fixture puts the documents where a real project puts them, so a run against `.` finds
# nothing and the exit code separates the two behaviours.
fixture r docset_repo ds-docs-blank full; add_full_docs "$r"
if python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], ".steering", "tech.md")
src = p.read_text()
out = src.replace("- Docs: docs/\n", "- Docs: \t\n")
if out == src:
    raise SystemExit("fixture no-op: the `- Docs:` needle no longer matches docset_repo's format")
p.write_text(out)
PYEOF
then cf2=ok; else cf2=no; fi
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
# Must fall back to docs/ exactly as an absent line does, and therefore PASS on this tree —
# never verify `.` and never report the documents missing from a directory nobody configured.
{ [ "$out" = "0" ] && [ "$cf2" = ok ]; } && c5=ok || c5=no
case "$err" in *PRD.md*) c6=no ;; *) c6=ok ;; esac

[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] && report "trailing whitespace is strict on Mode, tolerant on Docs, and blank Docs never means the repo root" ok \
  || report "trailing whitespace is strict on Mode, tolerant on Docs, and blank Docs never means the repo root" no \
     "mode-exit=$c1 mode-names-whitespace=$c2 mode-not-generic=$c3 docs-tolerant=$c4 blank-falls-back=$c5 not-root-scanned=$c6"

# 68. The tree `init` step 3 actually produces must pass the document-set checker step 3 arms.
#
# #127. `init` writes `- Mode:` and `- Docs: docs/`, copies this checker into the project and
# adds it to `- Validators:` — and creates no `docs/` and none of PRD/DESIGN/BACKLOG, which the
# checker required in BOTH modes. So every first install armed its own gate red. CAP-4's
# falsifier stated literally, and DORMANT: quality-gate.sh then ran the Validators line only when
# a `- Source globs:` path had changed, and a document is never source, so it fired on the user's
# first real edit with the cause a day behind them. Since #297 a first turn end with no recorded
# pass runs the line, so the same install would block at once.
#
# The fixture is built from what step 3 writes rather than by deleting from docset_repo, and
# that is the point of it: it is a model of the installer's output, so it goes red again the
# next time THIS checker's requirements outgrow what step 3 creates. Deriving it by `rm` would
# make it a model of the OTHER fixture instead.
#
# Scoped to one validator, and the scope is stated because the claim is otherwise larger than
# the case: step 3 also arms check-steering-anchors.sh, which this fixture neither installs nor
# runs. Extending it to the whole armed set is worth doing and is not done here.
init_tree() {
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/.steering" "$r/.github/ISSUE_TEMPLATE" "$r/.specs" "$r/.work_logs"
  cp "$ROOT/assets/check-document-set.py" "$r/scripts/"
  chmod +x "$r/scripts/check-document-set.py"
  {
    printf '# Tech\n\n'
    printf -- '- Validators: ./scripts/check-document-set.py\n'
    printf -- '- Reviewer: some-reviewer\n'
    printf -- '- Docs: docs/\n'
    printf -- '- Mode: %s\n' "${2-}"
  } > "$r/.steering/tech.md"
  for t in feature bug chore; do printf 'x\n' > "$r/.github/ISSUE_TEMPLATE/$t.md"; done
  # Deliberately NOT created: docs/, PRD.md, DESIGN.md, BACKLOG.md. Step 3 writes none of them.
  echo "$r"
}

fixture r init_tree ds-boot-install bootstrap
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "0" ] && c1=ok || c1=no

# The same tree under the two modes that CLAIM the documents must still fail — this is the
# half that keeps the fix a narrowing rather than a hole. Without it, "bootstrap passes" is
# satisfiable by a checker that stopped looking at documents altogether.
fixture r init_tree ds-boot-min-red minimum
out=$(run_docset "$r"); [ "$out" = "1" ] && c2=ok || c2=no
fixture r init_tree ds-boot-full-red full
out=$(run_docset "$r"); [ "$out" = "1" ] && c3=ok || c3=no

# bootstrap asserts the INSTALL-time invariant and must still fail on it. A missing issue
# template is step 3's own output going absent, which is a different fact from an unwritten
# PRD and must not be waved through with it.
fixture r init_tree ds-boot-tpl bootstrap; rm "$r/.github/ISSUE_TEMPLATE/chore.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *chore.md*) c5=ok ;; *) c5=no ;; esac

fixture r init_tree ds-boot-dirs bootstrap; rmdir "$r/.work_logs"
out=$(run_docset "$r"); [ "$out" = "1" ] && c6=ok || c6=no

# Its success line must not be the other modes' success line. G-1: "the documents are present"
# and "the documents were not looked at" cannot share an outcome, and exit 0 is already shared,
# so the words are the only place the difference can live.
fixture r init_tree ds-boot-says bootstrap
sout=$( cd "$r" && python3 scripts/check-document-set.py 2>/dev/null )
case "$sout" in *bootstrap*) c7=ok ;; *) c7=no ;; esac
case "$sout" in *PRD.md*) c8=ok ;; *) c8=no ;; esac
# ...and it must not claim a count of documents it never checked.
case "$sout" in *"document(s), "*) c9=no ;; *) c9=ok ;; esac

# A remote `- Docs:` is still its own outcome under bootstrap. The URL branch sits ahead of the
# document set in all three modes: a value that is not a path is a misconfiguration whatever
# the mode, and reading it as "nothing to check yet" would be the false GREEN case 58 exists
# to forbid, reachable again through the new value.
fixture r init_tree ds-boot-remote bootstrap
if python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], ".steering", "tech.md")
src = p.read_text()
out = src.replace("- Docs: docs/\n", "- Docs: https://example.invalid/docs\n")
if out == src:
    raise SystemExit("fixture no-op: the `- Docs:` needle no longer matches init_tree's format")
p.write_text(out)
PYEOF
then cf1=ok; else cf1=no; fi
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
{ [ "$out" = "1" ] && [ "$cf1" = ok ]; } && c10=ok || c10=no
case "$err" in *"cannot be verified"*) c11=ok ;; *) c11=no ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11" = "okokokokokokokokokokok" ] \
  && report "the tree init step 3 produces passes check-document-set, and bootstrap narrows nothing else" ok \
  || report "the tree init step 3 produces passes check-document-set, and bootstrap narrows nothing else" no \
     "install-green=$c1 min-still-red=$c2 full-still-red=$c3 tpl-red=$c4 names-tpl=$c5 dirs-red=$c6 says-bootstrap=$c7 names-owed=$c8 no-false-count=$c9 remote-red=$c10 remote-msg=$c11"

# 69. `bootstrap` stops passing once the project starts building against documents it never
#     wrote — otherwise it is a gate switched off with a note attached.
#
# #127's AC4. The grace period ends at the FIRST SPEC, because a spec is where a capability id
# gets cited and a spec is the first moment the harness is genuinely in use. That puts the
# failure inside the flow, with the cause one command behind the user, rather than on their
# first turn, which is the distinction CAP-4 actually draws — it is not "never block", it is
# "never block on a failure that predates them". A project that adopted the harness with specs
# already on disk moves where its window starts, never whether it ends: the first spec its
# `- Specs before bootstrap:` line does not name ends it the same way (#309, case 407).
spec_in() { mkdir -p "$1"; printf '# Spec\n' > "$1/spec.md"; }

# Control FIRST: the directories init creates, empty, plus the README it will hold. A checker
# that failed on any `.specs/` at all would satisfy every accusing half below on its own.
fixture r init_tree ds-boot-nospec bootstrap; printf 'x\n' > "$r/.specs/README.md"; mkdir -p "$r/.specs/_archive"
out=$(run_docset "$r"); [ "$out" = "0" ] && c1=ok || c1=no

fixture r init_tree ds-boot-spec bootstrap; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c2=ok || c2=no
case "$err" in *7-a-thing*) c3=ok ;; *) c3=no ;; esac
# The message has to carry the way OUT, not just the verdict. A user who reaches this has a
# spec in hand and three unwritten documents; "bootstrap is no longer valid" tells them
# nothing they can act on.
case "$err" in *minimum*) c4=ok ;; *) c4=no ;; esac

# An archived spec counts. A project that shipped work and then swept it has still been built
# against documents that do not exist, and reading only the live directory would hand it a
# fresh grace period for tidying up.
fixture r init_tree ds-boot-arch bootstrap; spec_in "$r/.specs/_archive/7-a-thing"
out=$(run_docset "$r"); [ "$out" = "1" ] && c5=ok || c5=no

# A directory under `.specs/` with no spec.md is not a spec. `_archive/` itself is one of
# these, and so is anything a session left behind.
fixture r init_tree ds-boot-bare bootstrap; mkdir -p "$r/.specs/7-a-thing"
out=$(run_docset "$r"); [ "$out" = "0" ] && c6=ok || c6=no

# THIRD OUTCOME. An unreadable `.specs/` is neither "no spec" nor "a spec", and the difference
# is invisible in the exit code unless it is made visible: `Path.glob` swallows OSError and
# would report an unreadable directory as an empty one — reporting the grace period intact
# because it could not look. G-1, and the #115 lesson in the same shape.
fixture r init_tree ds-boot-unreadable bootstrap; spec_in "$r/.specs/7-a-thing"
chmod 000 "$r/.specs" 2>/dev/null
if ( cd "$r" && ls .specs >/dev/null 2>&1 ); then
  chmod 755 "$r/.specs" 2>/dev/null
  c7=ok; c8=ok
  note_skip "bootstrap/unreadable-.specs" "permissions not enforced here (running as root?)"
else
  out=$(run_docset "$r"); err=$(cat "$TMP/derr")
  chmod 755 "$r/.specs" 2>/dev/null
  [ "$out" = "1" ] && c7=ok || c7=no
  case "$err" in *"cannot be read"*) c8=ok ;; *) c8=no ;; esac
fi

# The SAME third outcome one level in. `Path.is_file()` delegates to `os.path.isfile`, which
# swallows every OSError including PermissionError — so a slug directory the process cannot
# traverse reads as "no spec.md here", and the grace period is reported intact because the
# checker could not look. The outer scandir being guarded does not cover this: found in review,
# and it is the file's own docstring promise delivered for the outer directory only. It was
# also interpreter-dependent, which means it was not a verdict.
fixture r init_tree ds-boot-slug-unreadable bootstrap; spec_in "$r/.specs/7-a-thing"
chmod 000 "$r/.specs/7-a-thing" 2>/dev/null
if ( cd "$r" && cat .specs/7-a-thing/spec.md >/dev/null 2>&1 ); then
  chmod 755 "$r/.specs/7-a-thing" 2>/dev/null
  c10=ok; c11=ok
  note_skip "bootstrap/unreadable-slug" "permissions not enforced here (running as root?)"
else
  out=$(run_docset "$r"); err=$(cat "$TMP/derr")
  chmod 755 "$r/.specs/7-a-thing" 2>/dev/null
  [ "$out" = "1" ] && c10=ok || c10=no
  case "$err" in *7-a-thing*) c11=ok ;; *) c11=no ;; esac
fi

# A FOURTH outcome the function admitted to having three of: a symlinked slug directory was
# neither found nor unreadable, because `follow_symlinks=False` skipped it before the stat.
# The entry landed in no list, the caller saw no specs, and the grace period was reported
# intact with a spec on disk — the fail-open direction, reached by a definition of "spec
# directory" narrower than the design's. Found in review of the fix for the permission case.
fixture r init_tree ds-boot-symlink bootstrap; spec_in "$TMP/ds-boot-symlink-elsewhere/7-a-thing"
ln -s "$TMP/ds-boot-symlink-elsewhere/7-a-thing" "$r/.specs/7-a-thing" 2>/dev/null
if [ -L "$r/.specs/7-a-thing" ]; then
  out=$(run_docset "$r"); err=$(cat "$TMP/derr")
  [ "$out" = "1" ] && c12=ok || c12=no
  # The MESSAGE, not just the exit code. `*7-a-thing*` alone is satisfied by the unreadable
  # branch as well, which would pin "not green" rather than the outcome following symlinks
  # exists to produce — the link was resolved and the spec behind it counted.
  case "$err" in *"already exist"*7-a-thing*) c13=ok ;; *) c13=no ;; esac
else
  c12=ok; c13=ok
  note_skip "bootstrap/symlinked-slug" "symlink creation unavailable on this filesystem"
fi

# The green control for that widening. G-6: a condition that widens when a gate fires needs a
# case proving it does not fire on a correct repo. A dangling link holds no spec, and `is_dir()`
# answers a definite ENOENT rather than an unknown — so it must stay silent, not join the
# `unreadable` list that a loop or a permission wall belongs in.
fixture r init_tree ds-boot-dangling bootstrap
ln -s "$TMP/ds-boot-dangling-nowhere" "$r/.specs/7-dangling" 2>/dev/null
# `-L` alone is true of ANY symlink, so a future fixture creating that target would turn this
# into "a symlinked directory holding no spec.md" — still green, for a different reason, and
# nothing would say so. The target's absence is the precondition, so it is asserted.
if [ -L "$r/.specs/7-dangling" ] && [ ! -e "$r/.specs/7-dangling" ]; then
  out=$(run_docset "$r"); [ "$out" = "0" ] && c14=ok || c14=no
else
  c14=ok
  note_skip "bootstrap/dangling-symlink" "symlink creation unavailable on this filesystem"
fi

# ...and the scan is `bootstrap`-only. In minimum and full a spec is the ordinary state of a
# working project, and failing on one would fire on every repository that uses this harness.
fixture r docset_repo ds-min-spec minimum; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); [ "$out" = "0" ] && c9=ok || c9=no

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14" = "okokokokokokokokokokokokokok" ] \
  && report "bootstrap expires at the first spec, and cannot expire quietly" ok \
  || report "bootstrap expires at the first spec, and cannot expire quietly" no \
     "empty-ok=$c1 spec-red=$c2 names-spec=$c3 says-way-out=$c4 archived-red=$c5 bare-dir-ok=$c6 unreadable-red=$c7 unreadable-msg=$c8 minimum-unaffected=$c9 slug-unreadable-red=$c10 names-slug=$c11 symlink-red=$c12 names-symlink=$c13 dangling-stays-green=$c14"

# 71. `- Target:` names what the chosen document set owes, in the bootstrap window only.
#
# #141. `- Mode:` records what is TRUE now; it cannot record what the operator signed up for,
# because `- Mode: full` on day one is a claim about documents that do not exist — the claim
# the checker exists to refuse. So the bootstrap block named three documents to an operator
# who may have chosen six, and the set they owed first became visible at the moment it blocked
# them. `- Target:` carries the choice through that window.
#
# It changes MESSAGES ONLY. `wanted` is still built from `- Mode:` alone, which is what keeps a
# mistyped target unable to let a document go unchecked — a target on the pass/fail path would
# be a second mode, and a wrong one would fail open.
target_in() { printf -- '- Target: %s\n' "$2" >> "$1/.steering/tech.md"; }

# Control FIRST, and it is the whole no-regression half: with no `- Target:` line the message
# must name no opt-in document, as before #141. (#309 reworded how it offers `full` — after the
# opt-in three, named as a group — and this control is why they stay unnamed.) Every accusing
# half below is satisfiable by a
# checker that simply prints all six documents always.
fixture r init_tree ds-tgt-absent bootstrap; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); base_err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$base_err" in *NORTH_STAR.md*) c2=no ;; *) c2=ok ;; esac
case "$base_err" in *PRD.md*) c3=ok ;; *) c3=no ;; esac

# `- Target: full` and a spec: the block must now name the three the full set adds, and still
# name the three it never stopped owing.
fixture r init_tree ds-tgt-full bootstrap; target_in "$r" full; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c4=ok || c4=no
case "$err" in *NORTH_STAR.md*) c5=ok ;; *) c5=no ;; esac
case "$err" in *ROADMAP.md*) c6=ok ;; *) c6=no ;; esac
case "$err" in *CONTRACT.md*) c7=ok ;; *) c7=no ;; esac
case "$err" in *PRD.md*) c8=ok ;; *) c8=no ;; esac

# `- Target: minimum` is not the same message as no target at all — it is a choice that was
# made, and it must not silently produce the "you have not chosen" wording. It owes three
# documents, and must NOT name the opt-in three.
fixture r init_tree ds-tgt-min bootstrap; target_in "$r" minimum; spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *NORTH_STAR.md*|*ROADMAP.md*) c10=no ;; *) c10=ok ;; esac
case "$err" in *PRD.md*) c11=ok ;; *) c11=no ;; esac

# The target must not rescue a bootstrap project that has NOT started: no spec, still green.
# Without this, "names six documents" is satisfiable by a checker that blocks on the target.
fixture r init_tree ds-tgt-nospec bootstrap; target_in "$r" full
out=$(run_docset "$r"); [ "$out" = "0" ] && c12=ok || c12=no

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12" = "okokokokokokokokokokokok" ] \
  && report "a bootstrap block names the target's documents, and no target keeps today's wording" ok \
  || report "a bootstrap block names the target's documents, and no target keeps today's wording" no \
     "absent-red=$c1 absent-quiet-on-optional=$c2 absent-names-mandatory=$c3 full-red=$c4 names-northstar=$c5 names-roadmap=$c6 names-contract=$c7 full-names-mandatory=$c8 min-red=$c9 min-quiet-on-optional=$c10 min-names-mandatory=$c11 no-spec-stays-green=$c12"

# 72. A `- Target:` that cannot be honoured is loud; an absent one is not; a spent one is unread.
#
# #141 AC4/AC5/AC9. Three states that all look like "no usable target" from inside the code and
# must not share an outcome. ABSENT is a supported configuration — every project installed
# before the line existed is in it — so it falls back to today's wording. PRESENT-BUT-WRONG is
# a declaration that cannot be honoured, and swallowing it would hide the typo for the whole
# and only window the line is read in. SPENT (mode no longer `bootstrap`) must not be read at
# all, or an upgraded project carrying a stale target goes red for a line nothing should be
# consulting.

# Wrong value, and the value itself must appear — "not a target" without the offending text is
# a diagnosis on a one-line file the reader has to go hunting through anyway.
fixture r init_tree ds-tgt-bogus bootstrap; target_in "$r" ful
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *ful*) c2=ok ;; *) c2=no ;; esac

# Trailing whitespace is TOLERATED here, and the asymmetry with `- Mode:` is the point: Mode is
# byte-compared against what gate_steering_value hands the shell, and Target has no shell
# reader to be stricter than. Strict here would reject a line that reads correctly to a human.
fixture r init_tree ds-tgt-ws bootstrap
printf -- '- Target: full \n' >> "$r/.steering/tech.md"
out=$(run_docset "$r"); [ "$out" = "0" ] && c3=ok || c3=no
# ...and it must be honoured, not merely not-rejected. Without this the strip could be a
# silent discard and the case would still pass.
spec_in "$r/.specs/7-a-thing"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
case "$err" in *NORTH_STAR.md*) c4=ok ;; *) c4=no ;; esac

# An EMPTY value is the absent case, not the wrong-value case. `- Target:` with nothing after
# it is a line someone started and did not finish; failing on it would block an install over
# punctuation, and CAP-4 is the falsifier.
fixture r init_tree ds-tgt-empty bootstrap; spec_in "$r/.specs/7-a-thing"
printf -- '- Target: \n' >> "$r/.steering/tech.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *NORTH_STAR.md*) c6=no ;; *) c6=ok ;; esac
case "$err" in *"minimum"*) c7=ok ;; *) c7=no ;; esac

# SPENT. A settled mode makes the target history, and a project that declared `minimum` after
# targeting `full` changed its mind — a decision, not a disagreement to police.
fixture r docset_repo ds-tgt-spent minimum; target_in "$r" full
out=$(run_docset "$r"); [ "$out" = "0" ] && c8=ok || c8=no

# The strongest half: even an UNPARSEABLE target is unread once the mode is settled. If the
# validation ran before the mode check, this would be red — and every project that upgraded
# past bootstrap with a typo in a line nothing reads would be blocked by it.
fixture r docset_repo ds-tgt-spent-bogus full; add_full_docs "$r"; target_in "$r" nonsense
out=$(run_docset "$r"); [ "$out" = "0" ] && c9=ok || c9=no

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9" = "okokokokokokokokok" ] \
  && report "an unhonourable target is named, an absent one falls back, and a spent one is never read" ok \
  || report "an unhonourable target is named, an absent one falls back, and a spent one is never read" no \
     "bogus-red=$c1 names-value=$c2 ws-green=$c3 ws-honoured=$c4 empty-red=$c5 empty-quiet-on-optional=$c6 empty-offers-both=$c7 spent-unread=$c8 spent-bogus-unread=$c9"

# 73. The bootstrap ADVISORY line names the target's set too, not just the failure.
#
# #141 AC8. The failure at the first spec was only half the ambush. The advisory line is what
# an operator sees on every green turn between install and that spec — so a `full` project
# being told "3 document(s) not yet authored" for a week is the surprise arriving later rather
# than never. The two outputs must agree about what is owed.
#
# G-1 still binds: the counts of templates and directories are in THEIR OWN units and must not
# absorb the document count, which is the conflation #109 introduced and the checker's own
# comment warns against reintroducing one layer down.
sout_docset() { ( cd "$1" && python3 scripts/check-document-set.py 2>/dev/null ) }

# Control: no target, and the line is what it is today.
fixture r init_tree ds-adv-absent bootstrap
s=$(sout_docset "$r")
case "$s" in *"3 document(s)"*) c1=ok ;; *) c1=no ;; esac
case "$s" in *NORTH_STAR.md*) c2=no ;; *) c2=ok ;; esac

# `- Target: full`: six owed, each named with the skill that writes it.
fixture r init_tree ds-adv-full bootstrap; target_in "$r" full
s=$(sout_docset "$r")
case "$s" in *"6 document(s)"*) c3=ok ;; *) c3=no ;; esac
case "$s" in *"NORTH_STAR.md (via northstar)"*) c4=ok ;; *) c4=no ;; esac
case "$s" in *"ROADMAP.md (via roadmap)"*) c5=ok ;; *) c5=no ;; esac
case "$s" in *"CONTRACT.md (via contract)"*) c6=ok ;; *) c6=no ;; esac
case "$s" in *"PRD.md (via prd)"*) c7=ok ;; *) c7=no ;; esac
# The counts that are not documents must survive the change unconflated.
case "$s" in *"3 issue template(s)"*) c8=ok ;; *) c8=no ;; esac
case "$s" in *"2 directory(ies)"*) c9=ok ;; *) c9=no ;; esac
# A choice already made is not offered back.
# Single-quoted inside the pattern: a bare backtick in an unquoted `case` glob is command
# substitution, which ran and left the assertion comparing against a mangled string. That is a
# fixture failure wearing a guard failure's clothes — #124's genre, caught here by the stray
# `-: command not found` on stderr rather than by the red itself.
case "$s" in *'`- Mode: full`'*) c10=ok ;; *) c10=no ;; esac

# `- Target: minimum` owes three and must not list the opt-in three.
fixture r init_tree ds-adv-min bootstrap; target_in "$r" minimum
s=$(sout_docset "$r")
case "$s" in *"3 document(s)"*) c11=ok ;; *) c11=no ;; esac
case "$s" in *NORTH_STAR.md*|*ROADMAP.md*) c12=no ;; *) c12=ok ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12" = "okokokokokokokokokokokok" ] \
  && report "the bootstrap advisory line names the target's set, in units that stay separate" ok \
  || report "the bootstrap advisory line names the target's set, in units that stay separate" no \
     "absent-three=$c1 absent-quiet=$c2 full-six=$c3 names-northstar=$c4 names-roadmap=$c5 names-contract=$c6 names-prd=$c7 templates-own-unit=$c8 dirs-own-unit=$c9 names-one-mode=$c10 min-three=$c11 min-quiet=$c12"

# 70. A project that already had a bug template under its own name must pass after init.
#
# #130. Two bullets of step 3 disagreed: the merge rule said "add only the missing types", so a
# project with `bug_report.md` never got `bug.md` — and the checker requires that literal name.
# Following the instruction correctly produced a red gate. #127 masked it entirely, because the
# `- Docs:` check failed before the template check was reached.
#
# The fix is on init's side: absorb the project's template into the canonical filename. So what
# this case pins is that the CHECKER is indifferent to everything except the name — the body and
# labels below are the project's own, not the plugin's, and they must not matter.
docset_repo_tpl() {
  fixture r docset_repo "$1" "${2:-minimum}"
  rm -f "$r/.github/ISSUE_TEMPLATE/bug.md"
  echo "$r"
}

# Absorbed: the team's wording and labels, at the canonical name. Green.
fixture r docset_repo_tpl ds-tpl-absorbed
printf -- '---\nname: Bug Report\nabout: Something is broken\nlabels: defect, needs-triage\n---\n\n## What happened\n' \
  > "$r/.github/ISSUE_TEMPLATE/bug.md"
out=$(run_docset "$r"); [ "$out" = "0" ] && c1=ok || c1=no

# Not absorbed: the shape the old instruction produced. Red, and it must still NAME the path —
# the fix narrows nothing about the verdict.
fixture r docset_repo_tpl ds-tpl-kept
printf 'x\n' > "$r/.github/ISSUE_TEMPLATE/bug_report.md"
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c2=ok || c2=no
case "$err" in *"ISSUE_TEMPLATE/bug.md"*) c3=ok ;; *) c3=no ;; esac
# ...and it must say what to DO. A project in this state believes it HAS a bug template, so a
# message naming only the absent path reads as a false accusation and gets the guard switched
# off. The remediation text is part of the guard — #127's round-2 lesson, one file over.
case "$err" in *"renames an existing template"*) c4=ok ;; *) c4=no ;; esac

# A type with no template at all is the control for that message: still red, still named, and
# the remedy is as true for it as for the renamed case (AC3).
fixture r docset_repo_tpl ds-tpl-absent
out=$(run_docset "$r"); err=$(cat "$TMP/derr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *"ISSUE_TEMPLATE/bug.md"*) c6=ok ;; *) c6=no ;; esac

# The control that keeps the above honest: the unmodified fixture, all three canonical names,
# must stay green. Without it a checker that failed on every template set would satisfy c2-c6.
fixture r docset_repo ds-tpl-control minimum
out=$(run_docset "$r"); [ "$out" = "0" ] && c7=ok || c7=no

[ "$c1$c2$c3$c4$c5$c6$c7" = "okokokokokokok" ] \
  && report "an absorbed template passes, a kept one fails and says what to do" ok \
  || report "an absorbed template passes, a kept one fails and says what to do" no \
     "absorbed-green=$c1 kept-red=$c2 names-path=$c3 says-remedy=$c4 absent-red=$c5 absent-names=$c6 control-green=$c7"

# 59. init stripped of the document-set wiring must fail.
#
# Out of numeric order on purpose: 60 is grouped with the other docset cases above,
# because it shares their fixture family, while this one uses contracts_repo. The suite's
# source comments and its output order have already diverged (G-9); this is the third
# instance and it is deliberate rather than drift.
#
# Two entries. Until #340 the second was the sentence that copied the checker onto the
# `- Validators:` line, the only route by which the mode reached a gate. Since #340 the gate
# runs the checker itself, and the load-bearing sentence is the one that keeps `init` from
# copying it back: a copy on the line is where a plugin fix stops, and its return reads as the
# thorough install in review. That is the argument check-skill-contracts.py's own docstring
# demands of an entry.
#
# The control runs first: a guard that failed on every input would satisfy the accusing half
# on its own. Both mutations are no-ops if their target is already absent, deliberately — a
# fixture that aborted would report a setup error as a guard failure.
fixture r contracts_repo contracts-mode-control
out=$(run_contracts "$r")
[ "$out" = "0" ] && c0=ok || c0=no

fixture r contracts_repo contracts-nomode
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "references", "document-modes.md")
needle = "`- Mode: bootstrap`, `- Mode: minimum` or `- Mode: full` on one physical line"
p.write_text(p.read_text().replace(needle, "a mode line somewhere"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"skills/init/references/document-modes.md"*) c2=ok ;; *) c2=no ;; esac

fixture r contracts_repo contracts-nowiring
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "references", "ci-and-checks.md")
needle = "On Claude Code, copy none of them into the project and put none on the `- Validators:` line"
p.write_text(p.read_text().replace(needle, "install the harness checks"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c3=ok || c3=no
case "$err" in *"Validators"*) c4=ok ;; *) c4=no ;; esac

# The third clause of #110's T2, which had prose and no pin until review found it. The
# upgrade bullet is what stops a re-run from recreating documents the author deliberately
# declined — the feature undoing itself — and it read as ordinary advice, so its deletion
# would have looked like trimming.
fixture r contracts_repo contracts-noupgrade
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "SKILL.md")
needle = "A project that already carries a `- Mode:` line is an upgrade, never a fresh install"
p.write_text(p.read_text().replace(needle, "Re-running init is fine"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *upgrade*) c6=ok ;; *) c6=no ;; esac

# #82's half: the contract-path guard checks that init NAMES the canonical path, and cannot
# check that init says WHERE to put it. That sentence is the only statement of the destination,
# and its absence is what produced four placements for one file.
fixture r contracts_repo contracts-nodest
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "references", "reviewer-and-templates.md")
needle = "inside the agents directory you are installing into"
p.write_text(p.read_text().replace(needle, "next to it"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c7=ok || c7=no
case "$err" in *"agents directory"*) c8=ok ;; *) c8=no ;; esac

# #127's pin, the seventeenth. `spec` step 1 branches on `full` versus not-`full` and has an
# explicit rule for the line being ABSENT; a value it does not recognise falls through both,
# silently, so the model picks a reading and the user never learns a choice was made. Deleting
# the clause reads as removing a redundant case — `bootstrap` is "obviously" minimum-like — and
# what it removes is the only sentence that makes that obviousness written down.
fixture r contracts_repo contracts-nobootstrap
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "spec", "SKILL.md")
needle = "A project still in `bootstrap` has neither, so read it as `minimum` here"
p.write_text(p.read_text().replace(needle, "Read the mode and use your judgement"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c9=ok || c9=no
case "$err" in *"skills/spec/SKILL.md"*) c10=ok ;; *) c10=no ;; esac
# The needle too: that file carries two pins now, and the file name alone is satisfied by the
# OTHER one firing. check-skill-contracts.py's own docstring records this ambiguity as a
# shipped defect, and case 54 asserts both halves for the same reason.
case "$err" in *"has neither, so read it as"*) c11=ok ;; *) c11=no ;; esac

# #130's pin, the eighteenth. The sentence it replaced read as considerate — keep what the team
# wrote, add only what is missing — and this one reads as destructive, because it renames their
# file. Restoring the kinder wording undoes the fix while looking like a softened overreach, and
# every check here stays green: the damage lands only in installs that had templates of their
# own, which is to say never in this repository.
fixture r contracts_repo contracts-nomerge
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "references", "reviewer-and-templates.md")
needle = "and do it first: for each of the three types the project already has a template for, `git mv` each existing template to the canonical filename for its type"
src = p.read_text()
if needle not in src:
    raise SystemExit("fixture no-op: the absorb instruction is not where this expects it")
p.write_text(src.replace(needle, "keep their wording and add only the missing types"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c12=ok || c12=no
case "$err" in *"skills/init/references/reviewer-and-templates.md"*) c13=ok ;; *) c13=no ;; esac
case "$err" in *"canonical filename for its type"*) c14=ok ;; *) c14=no ;; esac

[ "$c0$c1$c2$c3$c4$c5$c6$c7$c8$c9$c10$c11$c12$c13$c14" = "okokokokokokokokokokokokokokok" ] && report "init stripped of the mode line, its wiring, its upgrade path or its destination — or spec of its bootstrap reading — fails" ok \
  || report "init stripped of the mode line, its wiring, its upgrade path or its destination — or spec of its bootstrap reading — fails" no \
     "control=$c0 nomode-exit=$c1 names-file=$c2 nowiring-exit=$c3 names-validators=$c4 noupgrade-exit=$c5 names-upgrade=$c6 nodest-exit=$c7 names-dest=$c8 nobootstrap-exit=$c9 names-spec-skill=$c10 names-needle=$c11 nomerge-exit=$c12 names-init=$c13 names-merge-needle=$c14"


# 74. init stripped of the TARGET question or its destination must fail. #141's pins, the
#     nineteenth and twentieth.
#
# #141 AC7. The question is the whole feature: the checker can read `- Target:` perfectly and
# still never see one, because nothing but this sentence causes the line to be written. Its
# deletion is the deletion that review cannot defend — asking one fewer question reads as
# respecting the operator's attention, and step 2's own five-question budget argues for it,
# while what it removes is the only producer of a value three guards now consume.
fixture r contracts_repo contracts-notarget
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "references", "document-modes.md")
needle = "ask which document set the project is signing up for and record the answer as `- Target: minimum` or `- Target: full`"
src = p.read_text()
if needle not in src:
    raise SystemExit("fixture no-op: the target question is not where this expects it")
p.write_text(src.replace(needle, "record the mode"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"skills/init/references/document-modes.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *Target*) c3=ok ;; *) c3=no ;; esac

# The control, again first: unmutated init must pass, or the accusing half above is satisfied
# by a guard that fails on everything.
fixture r contracts_repo contracts-target-control
out=$(run_contracts "$r"); [ "$out" = "0" ] && c4=ok || c4=no

# AC7 is a conjunction — question, DESTINATION, wiring — and the needle above pins only the
# first. Delete the fenced-block line and every validator stays green while `init` is left to
# infer where the answer goes; a `- Target:` written into the wrong file resolves to nothing
# and is discarded in silence, which is the failure the line was added to close. Found in
# review, in the same shape the `- Mode:` entry still carries.
fixture r contracts_repo contracts-notarget-dest
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "SKILL.md")
needle = "- Target: <minimum|full — the set the operator chose, read only while Mode is bootstrap"
src = p.read_text()
if needle not in src:
    raise SystemExit("fixture no-op: the Target line is not in the machine-read block")
p.write_text(src.replace(needle, "- Target: <the chosen set"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c5=ok || c5=no
# The NEEDLE, not the word "Target": this file carries two Target pins now, and the looser cue
# is satisfied by the other one firing. Same reason case 54 asserts both halves.
case "$err" in *"read only while Mode is bootstrap"*) c6=ok ;; *) c6=no ;; esac

[ "$c1$c2$c3$c4$c5$c6" = "okokokokokok" ] \
  && report "init stripped of the target question or its destination fails, naming the file and the key" ok \
  || report "init stripped of the target question or its destination fails, naming the file and the key" no \
     "notarget-exit=$c1 names-file=$c2 names-key=$c3 control=$c4 nodest-exit=$c5 nodest-names-key=$c6"

# 75. init stripped of the harness question or pointer instructions fails.
#     #146's pins, the twenty-second and twenty-third.
#
# When harness detection is ambiguous or neither is detected, init must interview the operator
# rather than silently defaulting to Claude Code. Furthermore, init must configure pointers
# (CLAUDE.md for Claude Code, GEMINI.md for Antigravity, or both) so canonical AGENTS.md is reachable.
fixture r contracts_repo contracts-noharness
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "SKILL.md")
needle = "Which harness(es) should this project configure? [1] Claude Code, [2] Antigravity, [3] Both"
src = p.read_text()
if needle not in src:
    raise SystemExit("fixture no-op: the harness question is not where this expects it")
p.write_text(src.replace(needle, "configure your harness"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *"skills/init/SKILL.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"Which harness(es) should this project configure?"*) c3=ok ;; *) c3=no ;; esac

fixture r contracts_repo contracts-harness-control
out=$(run_contracts "$r"); [ "$out" = "0" ] && c4=ok || c4=no

fixture r contracts_repo contracts-nopointers
python3 - "$r" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1], "skills", "init", "SKILL.md")
needle = "CLAUDE.md for Claude Code, GEMINI.md for Antigravity, or both"
src = p.read_text()
if needle not in src:
    raise SystemExit("fixture no-op: pointer instruction needle not found")
p.write_text(src.replace(needle, "CLAUDE.md for Claude Code"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] && c5=ok || c5=no
case "$err" in *"skills/init/SKILL.md"*) c6=ok ;; *) c6=no ;; esac
case "$err" in *"GEMINI.md for Antigravity"*) c7=ok ;; *) c7=no ;; esac

[ "$c1$c2$c3$c4$c5$c6$c7" = "okokokokokokok" ] \
  && report "init stripped of the harness question or pointer instructions fails" ok \
  || report "init stripped of the harness question or pointer instructions fails" no \
     "noharness-exit=$c1 names-file=$c2 names-needle=$c3 control=$c4 nopointers-exit=$c5 names-file2=$c6 names-needle2=$c7"


suite_file_ran document-set
