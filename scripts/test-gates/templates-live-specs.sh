# --- guards: check-templates.py's live-spec scan -----------------------------------
#
# #113. review-gate.sh arms on zero open tasks, which stands in for "implementation is
# finished". A task deliberately sequenced after the review holds one box unticked for the
# whole review window, so the gate stays silent during exactly the stretch it exists to
# cover — and .steering/tech.md used to tell authors to write one. The fix is definitional:
# no task is sequenced after the review. This is the half that checks a live spec obeys it.
#
# The hard part is not catching #105's T5. It is catching it WITHOUT flagging the spec that
# introduces the guard, whose own tasks necessarily describe deferral while not being
# deferred. The distinction is positional: a task announces its schedule in its DIRECTIVE,
# the text before its first clause break. What follows describes the work, not its timing.

specs_repo() {
  r="$TMP/$1"; mkdir -p "$r/scripts" "$r/skills/spec" "$r/.specs" "$r/hooks"
  cp "$ROOT/scripts/check-templates.py" "$r/scripts/"
  # The scan reads a spec's task lines through the gates' reader (#299).
  cp "$ROOT/hooks/gate-lib.sh" "$r/hooks/"
  chmod +x "$r/scripts/check-templates.py"
  # A valid templates.md, so any failure below comes from the spec scan and not from the
  # check this guard already performed.
  write_templates "$r" "- [ ] T1: failing test for <behavior> — then the implementation that makes it pass"
  echo "$r"
}

# $1 = repo, $2 = directory under .specs (may be nested, e.g. _archive/105-x), $3 = a task
# line, $4 = a second task line (optional).
write_spec() {
  d="$1/.specs/$2"; mkdir -p "$d"
  { printf '# Spec: x\n- Slug: %s   Status: approved\n\n## 1. Requirements\n' "$2"
    printf -- '- [ ] **AC1:** an acceptance criterion, deliberately left unticked.\n\n'
    printf '## 3. Tasks (TDD-ordered)\n%s\n' "$3"
    [ $# -lt 4 ] || printf '%s\n' "$4"
  } > "$d/spec.md"
}

# 51. A deferred task fails in every phrasing this project writes; a task that merely
# DESCRIBES deferral passes.
#
# The control runs first, as in case 36: "flags the thing we broke" is not evidence unless
# "passes the thing we did not" stands beside it.
#
# The pre-fix red, argued rather than assumed: before check-templates.py grew a second
# subject it read only skills/spec/templates.md, so every fixture below exited 0 with the
# deferred task sitting in .specs/ unexamined. The accusing halves of this case therefore
# failed for the stated reason and not for a setup error.
#
# Four accusing fixtures, not one, because the SEPARATOR and the POSITION both varied in
# review and each variation escaped:
#   T5: **after ...** — bump      the id ends in a colon, deferral in the directive
#   T5 — after ..., bump          the id ends in a DASH, which the prefix used to leave
#                                 behind, collapsing the directive to the bare id "T5"
#   **T5** — after ..., bump      the same, with the id bolded
#   T5: bump ... — after ...      the mirror: deferral in the TAIL, not the directive
# The last two are not contrived. #105's real T5 is the first form, and the mirror is a coin
# flip away from it in phrasing.
#
# The third fixture is this spec's own T1 and T3, verbatim. They are the adversarial case
# and no invented line is a substitute — both contain a deferral phrase, both are ordinary
# pre-review tasks, and a guard that flags them would have been tuned until its own spec
# passed, which is the failure this case exists to make impossible.
fixture r specs_repo spec-clean
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
out=$(run_templates "$r")
[ "$out" = "0" ] && c0=ok || c0=no

# $1 = fixture name, $2 = the offending task line. Echoes ok when the guard failed.
deferred_fails() {
  fixture rr specs_repo "$1"
  write_spec "$rr" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it" "$2"
  [ "$(run_templates "$rr")" = "1" ] && echo ok || echo no
}

fixture r specs_repo spec-deferred
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it" \
  "- [x] T5: **after the reviewer gate is CLEAN** — bump both manifests to 0.4.4."
out=$(run_templates "$r"); err=$(cat "$TMP/terr")
[ "$out" = "1" ] && c1=ok || c1=no
case "$err" in *".specs/9-feature/spec.md"*) c2=ok ;; *) c2=no ;; esac
case "$err" in *"after the reviewer gate is CLEAN"*) c3=ok ;; *) c3=no ;; esac

c5=$(deferred_fails spec-dash-id "- [ ] T5 — after the reviewer gate is CLEAN, bump both manifests.")
c6=$(deferred_fails spec-bold-id "- [ ] **T5** — after the review, bump both manifests.")
c7=$(deferred_fails spec-mirror "- [x] T5: bump both manifests to 0.4.4 — after the reviewer gate is CLEAN")

fixture r specs_repo spec-describes
write_spec "$r" "113-post-review-task-disarms-the-gate" \
  "- [ ] T1: cases in \`scripts/test-gates.sh\` — a live spec whose Tasks section names post-review work fails \`check-templates.py\` with the spec named; a clean spec passes. (AC4, AC5)" \
  "- [ ] T3: the definition — \`skills/spec/templates.md\` states that no task is sequenced after the review. (AC1)"
out=$(run_templates "$r"); derr=$(cat "$TMP/terr")
[ "$out" = "0" ] && c4=ok || c4=no

[ "$c0$c1$c2$c3$c4$c5$c6$c7" = "okokokokokokokok" ] && report "a deferred task fails in every phrasing, a task describing deferral passes" ok \
  || report "a deferred task fails in every phrasing, a task describing deferral passes" no \
     "clean-passes=$c0 deferred-fails=$c1 names-spec=$c2 names-line=$c3 describing-passes=$c4 dash-id=$c5 bold-id=$c6 mirror=$c7 [$derr]"

# 52. The scan's boundaries: archived specs are records, and an absent or unwritten spec is
# not a defect.
#
# .specs/_archive/ holds #105 itself, whose T5 is precisely the forbidden shape. Rewriting a
# record to satisfy a guard added afterwards destroys its value as evidence — the #102
# precedent. A repository with no .specs/ at all, and a spec whose Tasks section has not been
# written yet, are both states `spec` tells an author to create: flagging them is #8.
fixture r specs_repo spec-archive
write_spec "$r" "_archive/105-a-clock" "- [x] T5: **after the reviewer gate is CLEAN** — bump both manifests to 0.4.4."
out=$(run_templates "$r")
[ "$out" = "0" ] && c1=ok || c1=no

# ...and one directly at .specs/_archive/spec.md, which the enumeration DOES reach. The case
# above alone cannot fail if the `_archive` name check is deleted — its fixture sits a level
# below what iterdir() inspects, so the exemption would still look tested while being gone.
# An exemption nothing can mutation-test is an exemption that is not really pinned (G-8).
fixture r specs_repo spec-archive-direct
write_spec "$r" "_archive" "- [x] T5: **after the reviewer gate is CLEAN** — bump both manifests to 0.4.4."
out=$(run_templates "$r")
[ "$out" = "0" ] && c1b=ok || c1b=no

fixture r specs_repo spec-none
rmdir "$r/.specs"                  # ABSENT, not merely empty — specs_repo creates it, and a
                                   # fixture that leaves it in place never reaches the branch
                                   # this case claims to cover. The two states happen to agree
                                   # today, which is exactly why the case must build the right
                                   # one rather than the one that passes.
out=$(run_templates "$r")
[ "$out" = "0" ] && c2=ok || c2=no

fixture r specs_repo spec-empty
mkdir -p "$r/.specs/9-feature"
printf '# Spec: x\n\n## 1. Requirements\n- [ ] **AC1:** x.\n\n## 3. Tasks (TDD-ordered)\n' > "$r/.specs/9-feature/spec.md"
out=$(run_templates "$r")
[ "$out" = "0" ] && c3=ok || c3=no

[ "$c1$c1b$c2$c3" = "okokokok" ] && report "archived specs, a missing .specs and an unwritten Tasks section are not failures" ok \
  || report "archived specs, a missing .specs and an unwritten Tasks section are not failures" no \
     "archive-skipped=$c1 archive-direct=$c1b no-specs=$c2 no-tasks=$c3"

# 53. A spec that exists and cannot be read must fail, not pass.
#
# The same third state as cases 32 and 37. A spec the guard never opened contributes no task
# lines, and an empty contribution is indistinguishable from a compliant one — so silence
# here would be the guard reporting success about a file it could not read.
fixture r specs_repo spec-unreadable
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
chmod 000 "$r/.specs/9-feature/spec.md" 2>/dev/null
if cat "$r/.specs/9-feature/spec.md" >/dev/null 2>&1; then
  chmod 644 "$r/.specs/9-feature/spec.md" 2>/dev/null
  c1=ok; c2=ok
  note_skip "templates/unreadable-spec-file" "chmod does not deny access here (running as root?)"
else
  out=$(run_templates "$r"); err=$(cat "$TMP/terr")
  chmod 644 "$r/.specs/9-feature/spec.md" 2>/dev/null
  [ "$out" = "1" ] && c1=ok || c1=no
  case "$err" in *"cannot be read"*) c2=ok ;; *) c2=no ;; esac
fi
[ "$c1$c2" = "okok" ] && report "a spec that cannot be read fails rather than passing" ok \
  || report "a spec that cannot be read fails rather than passing" no "exit=$c1 msg=$c2"


# 471. #299 AC7 — the scan takes a spec's task lines from the reader the gates use, so a task
#      deferred until after the review is found in every shape the gate counts: `*` under a
#      sub-heading, a numbered item, a tab-indented one, and under `## Tasks` with no number.
#      Each exited 0 with the deferred task unexamined, while the gate it keeps silent counts it.
#      The control is the first shape with a task that defers nothing.
#      RED-CAPABLE under "the scan parses `- [ ]` under `## 3. Tasks` itself".
shaped_deferral() {  # <fixture name> <the spec's Tasks section> — echoes the guard's exit code
  fixture rr specs_repo "$1"; mkdir -p "$rr/.specs/9-feature"
  printf '# Spec: x\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion.\n\n%s\n' "$2" > "$rr/.specs/9-feature/spec.md"
  run_templates "$rr"
}
c1=$(shaped_deferral shape-def-star "$(printf '## 3. Tasks\n### Phase 2\n* [ ] T5 — after the review, bump both manifests.')")
case "$(cat "$TMP/terr")" in *".specs/9-feature/spec.md:9"*) c2=ok ;; *) c2=no ;; esac
c3=$(shaped_deferral shape-def-dot "$(printf '## 3. Tasks\n1. [ ] T5 — after the review, bump both manifests.')")
c4=$(shaped_deferral shape-def-tab "$(printf '## 3. Tasks\n\t- [ ] T5 — after the review, bump both manifests.')")
c5=$(shaped_deferral shape-def-named "$(printf '## Tasks\n- [ ] T5 — after the review, bump both manifests.')")
c0=$(shaped_deferral shape-def-control "$(printf '## 3. Tasks\n### Phase 2\n* [ ] T5 — test the thing, then make it pass.')")
[ "$c0$c1$c2$c3$c4$c5" = "01ok111" ] && report "a deferred task fails the scan in every shape the gate counts" ok \
  || report "a deferred task fails the scan in every shape the gate counts" no "control=$c0 (want 0) star=$c1 names-line-9=$c2 numbered=$c3 tab=$c4 named-heading=$c5 (want 1 each)"

# 472. #299 AC7 — a scan that cannot run the reader fails. No task lines is what a compliant spec
#      looks like, so it must not be what a reader that never ran yields: the library gone, and
#      a library that exits before it defines anything.
#      RED-CAPABLE under "a reader that fails yields no task lines".
fixture r specs_repo spec-reader-gone
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
mv "$r/hooks/gate-lib.sh" "$r/hooks/gate-lib.sh.gone"
gone=$(run_templates "$r"); gone_err=$(cat "$TMP/terr")
fixture r specs_repo spec-reader-broken
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
printf 'exit 3\n' > "$r/hooks/gate-lib.sh"
broken=$(run_templates "$r"); broken_err=$(cat "$TMP/terr")
case "$gone_err$broken_err" in *Traceback*) c3=no ;; *) c3=ok ;; esac
case "$gone_err" in *"hooks/gate-lib.sh"*) c4=ok ;; *) c4=no ;; esac
case "$broken_err" in *"hooks/gate-lib.sh"*) c5=ok ;; *) c5=no ;; esac
[ "$gone$broken$c3$c4$c5" = "11okokok" ] && report "the scan fails when it cannot run the gates' reader" ok \
  || report "the scan fails when it cannot run the gates' reader" no "library-gone=$gone library-broken=$broken (want 1 each) no-traceback=$c3 names-library=$c4,$c5"

# 477. #299 AC7 — the scan numbers lines as the reader does. Text mode turns a lone carriage
#      return into a line break, so every line after one was numbered one too high, the scan
#      examined the line before each task the reader named, and the deferred task on line 9
#      went unread while the scan reported success.
#      RED-CAPABLE under "the scan reads the spec in text mode".
fixture r specs_repo spec-lone-cr; mkdir -p "$r/.specs/9-feature"
printf '# Spec: x\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion.\n\n## 3. Tasks\n- [ ] T1: test the\rthing — then make it pass\n- [ ] T5 — after the review, bump both manifests.\n' > "$r/.specs/9-feature/spec.md"
out=$(run_templates "$r"); err=$(cat "$TMP/terr")
case "$err" in *".specs/9-feature/spec.md:9"*) c2=ok ;; *) c2=no ;; esac
# And a disagreement it cannot rule out by construction is a failure, not a line to judge: a
# reader naming line 4, the Requirements heading, as a task. Red under "a line the reader
# names is judged whatever it holds".
fixture r specs_repo spec-reader-misnumbers
write_spec "$r" "9-feature" "- [ ] T1: failing test for the thing — then the implementation that passes it"
printf 'gate_tasks_text() { echo "4 open"; }\n' > "$r/hooks/gate-lib.sh"
mis=$(run_templates "$r"); mis_err=$(cat "$TMP/terr")
case "$mis_err" in *"names line 4 as a task"*) c3=ok ;; *) c3=no ;; esac
[ "$out$c2$mis$c3" = "1ok1ok" ] && report "the scan numbers a spec's lines as the gates' reader does" ok \
  || report "the scan numbers a spec's lines as the gates' reader does" no "exit=$out (want 1) names-line-9=$c2 misnumbering-reader=$mis (want 1) says-so=$c3"

suite_file_ran templates-live-specs
