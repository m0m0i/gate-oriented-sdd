# --- the task reader, in all three readers of the review state (#299) -------------
#
# One spec per Tasks shape, asked of the branch it is on, of the scan from `main`, and of
# check-unreviewed-work.sh. "2 2 1" is a block in each; "0 0 0" is silence in each.

# A 9-feature repository whose spec ends in the given text, committed, with the CI check copied in.
shaped_repo() {  # <name> <the spec below its Requirements section>
  fixture _r uw_repo "$1" 0
  printf '# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** an acceptance criterion, deliberately left unticked.\n\n%s\n' "$2" > "$_r/.specs/9-feature/spec.md"
  ( cd "$_r" && git add .specs && git commit -qm "spec: reshaped" ) >/dev/null 2>&1
  echo "$_r"
}

# Prints "<branch exit> <scan exit> <ci exit>" and leaves each reader's message in $TMP/tr.*, the
# branch's stdout, where the JSON channel is, in $TMP/tr.branch.out.
three_readers() {  # <repo>
  _tip=$( cd "$1" && git rev-parse 9-feature )
  _b=$(run_gate "$1"); cp "$TMP/err" "$TMP/tr.branch"; printf '%s\n' "$_b" > "$TMP/tr.branch.out"
  _c=$(run_uw "$1" 9-feature "$_tip"); cp "$TMP/uwerr" "$TMP/tr.ci"
  ( cd "$1" && git checkout -q main ) >/dev/null 2>&1
  _s=$(run_gate "$1"); cp "$TMP/err" "$TMP/tr.scan"
  ( cd "$1" && git checkout -q 9-feature ) >/dev/null 2>&1
  printf '%s %s %s' "${_b##*exit=}" "${_s##*exit=}" "${_c##*exit=}"
}

# A Tasks section in one of #299's shapes: T1 ticked, and T2 carrying the box given.
shape_text() {  # <shape> <x or a space>
  case "$1" in
    subheadings) printf '## 3. Tasks\n### Phase 1\n- [x] T1\n### Phase 2\n- [%s] T2' "$2" ;;
    star)        printf '## 3. Tasks\n* [x] T1\n* [%s] T2' "$2" ;;
    plus)        printf '## 3. Tasks\n+ [x] T1\n+ [%s] T2' "$2" ;;
    dot)         printf '## 3. Tasks\n1. [x] T1\n2. [%s] T2' "$2" ;;
    paren)       printf '## 3. Tasks\n1) [x] T1\n2) [%s] T2' "$2" ;;
    tab)         printf '## 3. Tasks\n\t- [x] T1\n\t- [%s] T2' "$2" ;;
    named)       printf '## Tasks\n- [x] T1\n- [%s] T2' "$2" ;;
    renumbered)  printf '## 4. Tasks (TDD-ordered)\n- [x] T1\n- [%s] T2' "$2" ;;
  esac
}

# 464. #299 AC1 — a finished spec with no receipt blocks in every reader, whichever list marker,
#      indentation, sub-heading or Tasks heading its author used. Each shape counted no task, and
#      no task read as "nothing authored": `{}` and exit 0 at turn end and in the scan, and
#      "holds no finished, unreviewed work" from the CI check.
#      RED-CAPABLE under "a task is a hyphen after spaces" (star, plus, dot, paren, tab), "the
#      section closes at any heading" (subheadings) and "the section opens at `3.` only" (named,
#      renumbered).
# 465. #299 AC2 — the same shapes with one task unticked stay silent in every reader: the open
#      count reads the shapes the total does.
#      RED-CAPABLE under "an unticked task is a hyphen after spaces".
for shape in subheadings star plus dot paren tab named renumbered; do
  fixture r shaped_repo "shape-$shape-done" "$(shape_text "$shape" x)"
  got=$(three_readers "$r")
  case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
  case "$(cat "$TMP/tr.branch.out")" in *'"decision":"continue"'*) json=ok ;; *) json=no ;; esac
  [ "$got $said $json" = "2 2 1 ok ok" ] && report "finished tasks block in every reader: $shape" ok \
    || report "finished tasks block in every reader: $shape" no "branch scan ci = $got, want 2 2 1; says-no-receipt=$said json=$json"
  fixture r shaped_repo "shape-$shape-open" "$(shape_text "$shape" ' ')"
  got=$(three_readers "$r")
  [ "$got" = "0 0 0" ] && report "an open task stays silent in every reader: $shape" ok \
    || report "an open task stays silent in every reader: $shape" no "branch scan ci = $got, want 0 0 0"
done

# 466. #299 AC6 — a heading named Tasks is the Tasks section, and a different heading numbered
#      `3.` is not. With `## 3. Design` holding an unticked checkbox and `## 4. Tasks` ticked, the
#      spec is finished; with the Design checkbox ticked and a task open, it is not.
#      RED-CAPABLE under "the heading numbered `3.` is read beside one named Tasks".
fixture r shaped_repo named-wins-done "$(printf '## 3. Design\n- [ ] decide the shape\n\n## 4. Tasks\n- [x] T1')"
done_got=$(three_readers "$r")
fixture r shaped_repo named-wins-open "$(printf '## 3. Design\n- [x] decide the shape\n\n## 4. Tasks\n- [ ] T1')"
open_got=$(three_readers "$r")
[ "$done_got | $open_got" = "2 2 1 | 0 0 0" ] && report "a heading named Tasks is read, not the section numbered 3" ok \
  || report "a heading named Tasks is read, not the section numbered 3" no "finished = $done_got, want 2 2 1; open = $open_got, want 0 0 0"

# 467. #299 AC3 — a fenced code block in the Tasks section holds neither headings nor tasks. A
#      `# comment` line inside a fence closed the section, so the tasks after it counted zero; a
#      fenced `- [ ]` example was a task nobody would tick, and the spec stayed open for good.
#      The fence is built from a variable so that no backtick sits inside a substitution.
#      RED-CAPABLE under "a line inside a fence is read as any other line".
fence='```'
fixture r shaped_repo fence-comment "$(printf '## 3. Tasks\n%ssh\n# run the suite\n%s\n- [x] T1' "$fence" "$fence")"
after_got=$(three_readers "$r")
# The message as well as the exits: with the fence unread, the task after it is unplaced, and
# case 468's block would stand in for the one this case is about.
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
fixture r shaped_repo fence-example "$(printf '## 3. Tasks\n- [x] T1\n  ~~~markdown\n  - [ ] an example, not a task\n  ~~~')"
example_got=$(three_readers "$r")
[ "$after_got $said | $example_got" = "2 2 1 ok | 2 2 1" ] && report "a fenced block holds neither headings nor tasks" ok \
  || report "a fenced block holds neither headings nor tasks" no "tasks after a fenced comment = $after_got says-no-receipt=$said, a fenced example = $example_got, want 2 2 1 for both"

# 468. #299 AC4 — where the reader counts no task, a checkbox it could not place is not "nothing
#      written". Three shapes, each on line 8 of the fixture: a task under a heading neither
#      named Tasks nor numbered `3.`, a checkbox with no list marker, and a code fence that is
#      never closed. Every reader blocks and names the line.
#      RED-CAPABLE under "a spec with no task counted is a draft", and the message halves under
#      "delete the `unplaced-task=*` arm" in check_spec_here and in gate_review_state_sentence.
for shape in heading marker fence; do
  case "$shape" in
    heading) text=$(printf '## Plan\n- [x] T1') ;;
    marker)  text=$(printf '## 3. Tasks\n[x] T1') ;;
    fence)   text=$(printf '## 3. Tasks\n%ssh\n- [x] T1' "$fence") ;;
  esac
  fixture r shaped_repo "unplaced-$shape" "$text"
  got=$(three_readers "$r")
  said=''
  for m in branch scan ci; do
    case "$(cat "$TMP/tr.$m")" in *"no task the gate can read, but line 8 looks like"*) said="$said ok" ;; *) said="$said no" ;; esac
  done
  [ "$got$said" = "2 2 1 ok ok ok" ] && report "a checkbox the reader cannot place blocks in every reader: $shape" ok \
    || report "a checkbox the reader cannot place blocks in every reader: $shape" no "branch scan ci = $got, want 2 2 1; names line 8 =$said"
done

# 469. #299 AC5 — and the block is no wider than that. A draft whose only checkbox sits under
#      `## Requirements`, with no number, stays silent in every reader, as cases 11 and 12 do. A
#      spec with tasks counted is judged on them alone: a stray checkbox under a later heading
#      neither blocks an open spec nor replaces the receipt question on a finished one.
#      RED-CAPABLE under "Requirements is the heading numbered `1.` only" and "an unplaced line
#      is reported whatever was counted".
fixture r uw_repo draft-named-reqs 0
printf '# Spec: feature\n- Slug: 9-feature   Status: draft\n\n## Requirements\n- [ ] **AC1:** an acceptance criterion.\n\n## Tasks\n<not written yet>\n' > "$r/.specs/9-feature/spec.md"
( cd "$r" && git add .specs && git commit -qm "spec: draft" ) >/dev/null 2>&1
draft_got=$(three_readers "$r")
fixture r shaped_repo stray-open "$(printf '## 3. Tasks\n- [ ] T1\n\n## 4. Follow-ups\n- [ ] later')"
open_got=$(three_readers "$r")
fixture r shaped_repo stray-done "$(printf '## 3. Tasks\n- [x] T1\n\n## 4. Follow-ups\n- [ ] later')"
done_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
[ "$draft_got | $open_got | $done_got $said" = "0 0 0 | 0 0 0 | 2 2 1 ok" ] && report "an unplaced checkbox blocks only where no task is counted" ok \
  || report "an unplaced checkbox blocks only where no task is counted" no "draft = $draft_got, want 0 0 0; open with a stray box = $open_got, want 0 0 0; finished with one = $done_got says-no-receipt=$said, want 2 2 1 ok"

# 470. #299 AC7 — the digest's open count comes from the reader the gates use. It kept a copy of
#      the old rule, and told a session "0 task(s) still open" about a spec holding two open
#      tasks written with `*` under sub-headings.
#      RED-CAPABLE under "the digest counts hyphens under `3.` itself".
fixture r shaped_repo digest-shape "$(printf '## 3. Tasks\n### Phase 1\n* [x] T1\n### Phase 2\n* [ ] T2\n* [ ] T3')"
cp "$ROOT/hooks/steering-digest.sh" "$r/hooks/"
( cd "$r" && sh hooks/steering-digest.sh >"$TMP/dgout" 2>"$TMP/dgerr" )
case "$(cat "$TMP/dgout")" in
  *"2 task(s) still open"*) report "the digest counts open tasks through the gates' reader" ok ;;
  *) report "the digest counts open tasks through the gates' reader" no "$(grep -F 'active branch' "$TMP/dgout")" ;;
esac

# 473. #299 AC10 — a reader that does not run to completion is not a spec with nothing written.
#      The shim is an `awk` that fails for the task reader alone, told by a word only that
#      program holds, and is the real one for everything else, so the block can still be written.
#      Every reader blocks and says the tasks could not be read.
#      RED-CAPABLE under "the reader's exit status is not read", and the message halves under
#      "delete the `tasks-unread=*` arm" in check_spec_here and in gate_review_state_sentence.
fixture r shaped_repo reader-dies "$(shape_text star x)"
mkdir -p "$r/bin"
printf '#!/bin/sh\ncase "$*" in *unplaced*) exit 2 ;; esac\nexec %s "$@"\n' "$(command -v awk)" > "$r/bin/awk"
chmod +x "$r/bin/awk"
got=$(PATH="$r/bin:$PATH"; export PATH; three_readers "$r")
said=''
for m in branch scan ci; do
  case "$(cat "$TMP/tr.$m")" in *"could not read"*"tasks"*"exited 2"*) said="$said ok" ;; *) said="$said no" ;; esac
done
[ "$got$said" = "2 2 1 ok ok ok" ] && report "a task reader that fails blocks in every reader" ok \
  || report "a task reader that fails blocks in every reader" no "branch scan ci = $got, want 2 2 1; says the tasks could not be read =$said"

# 474. #299 AC10 — and a byte that is not valid UTF-8 does not make it fail. BWK awk in a UTF-8
#      locale aborts at such a byte, having printed nothing; the reader runs under LC_ALL=C, so
#      the finished spec is read and blocks on its missing receipt. Other awks do not abort, so
#      this half is red-capable where awk is BWK's.
#      RED-CAPABLE under "the reader runs awk in the inherited locale".
fixture r shaped_repo reader-bad-byte "$(printf '## 2. Design\nA stray \377 byte.\n\n## 3. Tasks\n- [x] T1')"
got=$(LC_ALL=en_US.UTF-8; export LC_ALL; three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
[ "$got $said" = "2 2 1 ok" ] && report "an invalid byte in a spec does not stop the task reader" ok \
  || report "an invalid byte in a spec does not stop the task reader" no "branch scan ci = $got, want 2 2 1; says-no-receipt=$said"

# 475. #299 AC11 — tasks inside a closed fence. A Tasks section pasted with the template's fence
#      counted no task and, the fence being closed, reported nothing: silent, where the reader
#      before #299 counted inside fences and blocked. Where no task is counted, a task-shaped
#      line in a fence is unplaced. A spec wrapped whole in a fence has no headings either, so
#      it blocks on its first checkbox, the criterion on line 6. The control is a draft whose
#      only fenced checkbox sits under Requirements.
#      RED-CAPABLE under "a line inside a fence is never unplaced", and the control under "a
#      fenced checkbox under Requirements is unplaced".
fixture r shaped_repo fenced-tasks "$(printf '## 3. Tasks\n%smarkdown\n- [x] T1\n- [x] T2\n%s' "$fence" "$fence")"
tasks_got=$(three_readers "$r")
said=''
for m in branch scan ci; do
  case "$(cat "$TMP/tr.$m")" in *"no task the gate can read, but line 9 looks like"*) said="$said ok" ;; *) said="$said no" ;; esac
done
fixture r uw_repo fenced-whole 0
printf '%smarkdown\n# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion.\n\n## 3. Tasks\n- [x] T1\n%s\n' "$fence" "$fence" > "$r/.specs/9-feature/spec.md"
( cd "$r" && git add .specs && git commit -qm "spec: fenced whole" ) >/dev/null 2>&1
whole_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no task the gate can read, but line 6 looks like"*) whole_said=ok ;; *) whole_said=no ;; esac
fixture r uw_repo fenced-requirement 0
printf '# Spec: feature\n- Slug: 9-feature   Status: draft\n\n## 1. Requirements\n- Reproduction:\n%s\n- [x] T1\n%s\n\n## 3. Tasks\n<not written yet>\n' "$fence" "$fence" > "$r/.specs/9-feature/spec.md"
( cd "$r" && git add .specs && git commit -qm "spec: draft with a fenced reproduction" ) >/dev/null 2>&1
draft_got=$(three_readers "$r")
[ "$tasks_got$said | $whole_got $whole_said | $draft_got" = "2 2 1 ok ok ok | 2 2 1 ok | 0 0 0" ] && report "tasks inside a closed fence block where none is counted" ok \
  || report "tasks inside a closed fence block where none is counted" no "fenced Tasks = $tasks_got, names line 9 =$said; a spec fenced whole = $whole_got names-line-6=$whole_said (want 2 2 1 for both); a fenced checkbox under Requirements = $draft_got, want 0 0 0"

# 476. #299 AC12 — a spec with CRLF line endings reads as the same spec with LF. A fence line
#      ending in a carriage return never matched as a closing fence, so every fenced block read
#      as a fence left open: a finished spec blocked with the wrong message, and a draft blocked.
#      RED-CAPABLE under "a trailing carriage return is part of the line".
crlf_spec() {  # <repo> <the Tasks section's body> — a spec with a fenced block under Design, in CRLF
  printf '# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion.\n\n## 2. Design\n%ssh\nls\n%s\n\n## 3. Tasks\n%s\n' "$fence" "$fence" "$2" \
    | awk '{ printf "%s\r\n", $0 }' > "$1/.specs/9-feature/spec.md"
  ( cd "$1" && git add .specs && git commit -qm "spec: crlf" ) >/dev/null 2>&1
}
fixture r uw_repo crlf-done 0; crlf_spec "$r" '- [x] T1'
done_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
fixture r uw_repo crlf-draft 0; crlf_spec "$r" '<not written yet>'
draft_got=$(three_readers "$r")
[ "$done_got $said | $draft_got" = "2 2 1 ok | 0 0 0" ] && report "a CRLF spec reads as the same spec with LF endings" ok \
  || report "a CRLF spec reads as the same spec with LF endings" no "finished = $done_got says-no-receipt=$said, want 2 2 1 ok; draft = $draft_got, want 0 0 0"

# A whole spec file for 9-feature, committed, with the CI check copied in.
whole_spec_repo() {  # <name> <the spec's text>
  fixture _r uw_repo "$1" 0
  printf '%s\n' "$2" > "$_r/.specs/9-feature/spec.md"
  ( cd "$_r" && git add .specs && git commit -qm "spec: rewritten" ) >/dev/null 2>&1
  echo "$_r"
}

# 478. #299 AC13 — a fence that opens under Requirements and closes after the Tasks section. The
#      exemption for a fenced checkbox under Requirements was keyed to where the fence opened,
#      so the fence hid the Tasks heading and the task under it and nothing was reported. The
#      exemption ends at the first fenced line shaped like a heading: the criterion on line 8
#      stays exempt, the task on line 11 is unplaced.
#      RED-CAPABLE under "a fence under Requirements exempts every line in it".
fixture r whole_spec_repo fence-from-requirements "$(printf '# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- Reproduction:\n%ssh\nsh hooks/review-gate.sh\n- [ ] **AC1:** a criterion.\n\n## 3. Tasks\n- [x] T1\n%s' "$fence" "$fence")"
got=$(three_readers "$r")
said=''
for m in branch scan ci; do
  case "$(cat "$TMP/tr.$m")" in *"no task the gate can read, but line 11 looks like"*) said="$said ok" ;; *) said="$said no" ;; esac
done
[ "$got$said" = "2 2 1 ok ok ok" ] && report "a fence from Requirements does not hide the Tasks section" ok \
  || report "a fence from Requirements does not hide the Tasks section" no "branch scan ci = $got, want 2 2 1; names line 11 =$said"

# 479. #299 AC13 — a line that begins with an inline triple-backtick span is not a fence. Read as
#      one it never closed: a finished spec blocked on the wrong message, and a draft blocked.
#      RED-CAPABLE under "three backticks at the start of a line open a fence".
fixture r shaped_repo span-done "$(printf '## 2. Design\n%sfoo%s is how a fence starts.\n\n## 3. Tasks\n- [x] T1' "$fence" "$fence")"
done_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
fixture r shaped_repo span-draft "$(printf '## 2. Design\n%sfoo%s is how a fence starts.\n\n## 3. Tasks\n<not written yet>' "$fence" "$fence")"
draft_got=$(three_readers "$r")
[ "$done_got $said | $draft_got" = "2 2 1 ok | 0 0 0" ] && report "an inline code span at the start of a line opens no fence" ok \
  || report "an inline code span at the start of a line opens no fence" no "finished = $done_got says-no-receipt=$said, want 2 2 1 ok; draft = $draft_got, want 0 0 0"

# 480. #299 AC14 — a Requirements heading inside a section named Tasks. A line under both
#      headings was read as a task, so an unticked criterion counted as open work and the spec
#      never armed: under a title named Tasks, and under `### Acceptance criteria` inside
#      `## Tasks`. There a checkbox is neither a task nor exempt. Not exempt, because a
#      sub-heading named Requirements can hold the tasks themselves, and those must still block.
#      The control is the other nesting, `### Tasks` under Requirements, where Tasks is the
#      inner heading and its lines are tasks.
#      RED-CAPABLE under "a line under both headings is a task", the third fixture under "a line
#      under Requirements inside Tasks is exempt", and the control under "Requirements wins
#      wherever both headings hold a line".
fixture r whole_spec_repo tasks-title "$(printf '# Tasks: bulk complete\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion, left unticked.\n\n## 3. Tasks\n- [x] T1')"
title_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) title_said=ok ;; *) title_said=no ;; esac
fixture r shaped_repo criteria-in-tasks "$(printf '## Tasks\n### Acceptance criteria\n- [ ] **AC2:** another criterion, left unticked.\n### Work\n- [x] T1')"
inner_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) inner_said=ok ;; *) inner_said=no ;; esac
fixture r shaped_repo tasks-under-requirements-heading "$(printf '## Tasks\n### Requirements\n- [x] T1\n- [x] T2')"
held_got=$(three_readers "$r")
held_said=''
for m in branch scan ci; do
  case "$(cat "$TMP/tr.$m")" in *"under a Requirements heading that is itself inside a Tasks section"*) held_said="$held_said ok" ;; *) held_said="$held_said no" ;; esac
done
fixture r whole_spec_repo tasks-in-requirements "$(printf '# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Requirements\n- [ ] **AC1:** a criterion, left unticked.\n### Tasks\n- [x] T1')"
ctl_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) ctl_said=ok ;; *) ctl_said=no ;; esac
[ "$title_got $title_said | $inner_got $inner_said | $held_got$held_said | $ctl_got $ctl_said" = "2 2 1 ok | 2 2 1 ok | 2 2 1 ok ok ok | 2 2 1 ok" ] && report "a criterion under Requirements inside Tasks is not a task" ok \
  || report "a criterion under Requirements inside Tasks is not a task" no "a title named Tasks = $title_got says-no-receipt=$title_said; criteria inside Tasks = $inner_got says-no-receipt=$inner_said; tasks under a Requirements sub-heading = $held_got, names that cause =$held_said; Tasks inside Requirements = $ctl_got says-no-receipt=$ctl_said (want 2 2 1 for each, and the receipt message where asked)"

# 481. #299 AC2 — a sub-heading numbered `1.` inside the Tasks section holds tasks. In a spec
#      with no heading named Requirements, the `1.` fallback read `### 1. Backend` as the
#      Requirements heading, and case 480's rule then made its tasks unplaced: a spec with an
#      open task blocked. The fallback is for a heading outside any Tasks section.
#      RED-CAPABLE under "the `1.` fallback applies inside a Tasks section".
phase_spec() {  # <the box of T2: x or a space>
  printf '# Spec: feature\n- Slug: 9-feature   Status: approved\n\n## 1. Background\n- [ ] **AC1:** a criterion, left unticked.\n\n## 3. Tasks\n### 1. Backend\n- [x] T1\n- [%s] T2' "$1"
}
fixture r whole_spec_repo numbered-phase-open "$(phase_spec ' ')"
open_got=$(three_readers "$r")
fixture r whole_spec_repo numbered-phase-done "$(phase_spec x)"
done_got=$(three_readers "$r")
case "$(cat "$TMP/tr.branch")" in *"no reviewer receipt exists"*) said=ok ;; *) said=no ;; esac
[ "$open_got | $done_got $said" = "0 0 0 | 2 2 1 ok" ] && report "a sub-heading numbered 1 inside Tasks holds tasks" ok \
  || report "a sub-heading numbered 1 inside Tasks holds tasks" no "open = $open_got, want 0 0 0; finished = $done_got says-no-receipt=$said, want 2 2 1 ok"

# 482. #299 — four rules of the reader that no fixture above reaches, asked of gate_tasks_text
#      itself and compared with the lines it must print.
#      (a) A second heading named Tasks opens a Tasks section too: its box is a task.
#      (b) A fence closes only at a run of its own character at least as long as its opener: a
#          three-backtick line inside a four-backtick fence closes nothing.
#      (c) The end of the Requirements exemption at a fenced heading lasts for that fence alone:
#          a checkbox quoted in the next fence is exempt again.
#      (d) A checkbox with no space after its marker, with nothing in its brackets, or behind a
#          quote mark is unplaced.
#      RED-CAPABLE under "only the first heading named Tasks opens a section", "any fence line
#      closes a fence", "a fenced heading ends the exemption for the rest of the section", and
#      "a quoted checkbox is not unplaced".
reads() { ( . "$ROOT/hooks/gate-lib.sh"; gate_tasks_text "$1" | tr '\n' ' ' ); }
a=$(reads "$(printf '## 3. Tasks\n- [x] T1\n\n## 4. Tasks for later\n- [ ] T2')")
b=$(reads "$(printf '## 3. Tasks\n%s%smd\n%s\n- [ ] not a task\n%s%s\n- [x] T1' "$fence" '`' "$fence" "$fence" '`')")
c=$(reads "$(printf '## 1. Requirements\n%s\n# a heading\n%s\n%s\n- [x] quoted\n%s' "$fence" "$fence" "$fence" "$fence")")
d=$(reads "$(printf '## 3. Tasks\n-[x] T1\n- [] T2\n> - [x] T3')")
[ "$a|$b|$c|$d" = "2 done 5 open |4 unplaced 6 done ||2 unplaced 3 unplaced 4 unplaced " ] && report "the task reader's remaining rules read as written" ok \
  || report "the task reader's remaining rules read as written" no "second Tasks heading=[$a] want [2 done 5 open ]; fence length=[$b] want [4 unplaced 6 done ]; exemption per fence=[$c] want []; markerless forms=[$d] want [2 unplaced 3 unplaced 4 unplaced ]"

suite_file_ran task-reader
