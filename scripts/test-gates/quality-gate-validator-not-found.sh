# --- quality gate: a validator the hook's PATH cannot find (#355) -----------------------
#
# A hook runs with the PATH its host started it with, which need not be the session's shell's. A
# validator whose command that PATH does not hold exits 127, and the gate blocked on it with the
# header it gives a failure of the project's code and a remedy aimed at the agent, which cannot
# change a host's environment. The block now keeps each status: a 127 gets one line after its
# output, and the block one paragraph with the PATH and what a person can do. These cases drive
# the child's block through t3_repo and t3_qg, on both harnesses, and hold the reason and stderr
# to one text. The texts are stated here, not read from the gate, so a rewording is a decision
# this file records.
pn_miss=gate-sdd-absent-355   # a command on no PATH
PN_HEAD="Quality gate: a gating validator failed. These are the harness checks this gate ships with, then the commands on the '- Validators:' line in .steering/tech.md, and they gate CI too — fix the failure rather than working around the gate."
PN_HEAD_HOST="Quality gate: a gating validator failed. These are the harness checks this gate ships with, then the commands on the '- Validators:' line in .steering/tech.md, and they gate CI too — none of these could be started on the hook's PATH, which no agent can change; the paragraph below says what a person can."
PN_BARE="gate-sdd: exit 127: '$pn_miss' is not on the PATH this hook runs with."
PN_OTHER="gate-sdd: exit 127, the shell's status for a command it could not find: the one this validator names, or one it runs, such as an 'env' shebang's interpreter or a script's tool."
PN_OPEN='The PATH this hook ran with is: '
# The timeout block's own header and remedy at a budget of 3 s the line set, and its cut-off line.
PN_TB_HEAD="Quality gate: the validators did not finish within this gate's budget of 3 s, set by the '- Validator budget:' line in .steering/tech.md, so this turn is blocked rather than passed. A gate the harness kills at its timeout ends the turn as a pass, so this gate keeps a deadline of its own and blocks at it."
PN_TB_FIX="To give it more time, write '- Validator budget: <seconds>' in .steering/tech.md, a whole number up to 590, or make the suite faster. A validator that alone needs more than 590 s belongs in CI rather than on the '- Validators:' line."
PN_CUT='--- sleep 20 (cut off at the deadline)'
pn_para() { # pn_para <bare|other> <harness> [<PATH>] — the paragraph a block with a 127 carries
  case "$1" in
    bare) _pp='That is the environment the host started this hook with, and no agent can change it from inside the session. A person can: ' ;;
    *) _pp='The command that was not found may be missing from this PATH, or may be one the project or its checkout should provide. If it is missing from this PATH, a person can: ' ;;
  esac
  case "$2" in
    antigravity) _pp="${_pp}start 'agy' from a terminal whose shell has the tool on its PATH." ;;
    *) _pp="${_pp}start 'claude' from a terminal whose shell has the tool on its PATH, since a hook inherits the session's environment; or, for the desktop app, put the tool's directory on the login shell's PATH, then quit and reopen the app." ;;
  esac
  printf '%s%s\n%s' "$PN_OPEN" "${3-$PATH}" "$_pp"
}
pn_read() { # the block in $t3d/out and $t3d/err: stderr in $pn_err, the decoded reason in $pn_rsn
  pn_err=$(cat "$t3d/err")
  pn_rsn=$(python3 -I -c 'import json, sys; sys.stdout.buffer.write(json.loads(open(sys.argv[1], "rb").read().decode("utf-8"))["reason"].encode("utf-8"))' "$t3d/out" 2>&1)
}
pn_run() { # pn_run <repo> <harness> [<PATH>] — the gate as <harness> runs it: its status in $pn_rc, stderr in $pn_err, the decoded reason in $pn_rsn
  pn_rc=$( GATE_SDD_HARNESS=$2; PATH=${3-$PATH}; export GATE_SDD_HARNESS PATH; t3_qg "$1" ); pn_rc=${pn_rc#exit=}
  pn_read
}
pn_chan() { # pn_chan <tag> <harness> — prints nothing when the last pn_run blocked on both channels, with one text
  case "$2" in antigravity) _pc=0 ;; *) _pc=2 ;; esac
  adr_check "$1" "$t3d/out" "$t3d/err" "$pn_rc" "$_pc"
  [ "$pn_rsn" = "$pn_err" ] || printf '%s: the reason and stderr differ; ' "$1"
}
pn_seen() { # which of this section's texts the last block holds, for a failure's detail
  _ps=""
  case "$pn_err" in *"$PN_HEAD"*) _ps="$_ps main's-header" ;; esac
  case "$pn_err" in *"$PN_HEAD_HOST"*) _ps="$_ps the-host's-header" ;; esac
  case "$pn_err" in *"$PN_TB_HEAD"*) _ps="$_ps the-timeout-header" ;; esac
  case "$pn_err" in *"is not on the PATH this hook runs with."*) _ps="$_ps AC1's-line" ;; esac
  case "$pn_err" in *"$PN_OTHER"*) _ps="$_ps AC2's-line" ;; esac
  case "$pn_err" in *"$PN_OPEN"*) _ps="$_ps the-paragraph" ;; esac
  printf 'the block holds:%s' "${_ps:- none of them}"
}

# 421. #355 AC1 — a validator whose first word is on no PATH, alone and after an assignment that is
#      not PATH (Design step 2's skip). The gate blocks as for any failure, and the block names
#      the word after the shell's own output, prints the PATH once, says no agent can change it,
#      and gives the harness's remedy. Every failure is AC1's, so the header's last clause is the
#      host's (step 5). RED on main, whose block is the header aimed at the agent over the
#      shell's text alone. RED-CAPABLE under "an assignment ends the reading", which makes the
#      second row AC2's.
fixture r t3_repo pn-bare "$pn_miss"; fixture r2 t3_repo pn-assign "FOO=1 $pn_miss"
bad=""
for row in "alone|$r|$pn_miss" "assignment|$r2|FOO=1 $pn_miss"; do
  tag=${row%%|*}; row=${row#*|}; rr=${row%%|*}; cmd=${row#*|}
  for h in claude-code antigravity; do
    pn_run "$rr" "$h"; bad="$bad$(pn_chan "$tag/$h" "$h")"
    case "$pn_err" in
      "$PN_HEAD_HOST

--- $cmd
"*"
$PN_BARE

$(pn_para bare "$h")

$ADR_PARA") ;;
      *) bad="$bad[$tag/$h: $(pn_seen)] " ;;
    esac
    rest=${pn_err#*"$PATH"}; case "$rest" in *"$PATH"*) bad="$bad[$tag/$h: the PATH is printed more than once] " ;; esac
    [ "$tag" != alone ] || cp "$t3d/err" "$t3d/pn-bare-$h.err"
  done
done
[ -z "$bad" ] && report "a validator the hook's PATH does not hold blocks, naming the word, the PATH and a person's remedy" ok \
  || report "a validator the hook's PATH does not hold blocks, naming the word, the PATH and a person's remedy" no "$bad"

# 422. #355 AC2 — a 127 the gate cannot put on the hook's PATH says only what is known. One row per
#      rule of Design step 2: a first word that resolves (`sh -c`, and a script on the PATH whose
#      `env` shebang names a missing interpreter), one holding a `/` (a script calling a missing
#      name, and a script that is not there), one after a PATH assignment, a redirection, and an
#      `=` word that is no assignment. Each keeps main's header, gets AC2's line and the PATH, and
#      is not told that no agent can change the cause. RED on main, which has no line and no
#      paragraph. RED-CAPABLE under "every 127 is AC1's", which swaps the header on all seven.
pn_bin="$t3d/pn-bin"; mkdir -p "$pn_bin"
printf '#!/usr/bin/env %s\n' "$pn_miss" > "$pn_bin/pn-envtool"; chmod +x "$pn_bin/pn-envtool"
fixture r t3_repo pn-other true
printf '#!/bin/sh\n%s\n' "$pn_miss" > "$r/lint.sh"; chmod +x "$r/lint.sh"
bad=""
set -- "sh -c $pn_miss" pn-envtool ./lint.sh ./missing.sh "PATH=/x $pn_miss" ">o.flag $pn_miss" "a-b=c $pn_miss"
for cmd; do
  printf -- '- Validators: %s\n' "$cmd" > "$r/.steering/tech.md"
  for h in claude-code antigravity; do
    pn_run "$r" "$h" "$pn_bin:$PATH"; bad="$bad$(pn_chan "$cmd/$h" "$h")"
    case "$pn_err" in
      "$PN_HEAD

--- $cmd
"*"
$PN_OTHER

$(pn_para other "$h" "$pn_bin:$PATH")

$ADR_PARA") ;;
      *) bad="$bad[$cmd/$h: $(pn_seen)] " ;;
    esac
    case "$pn_err" in *"no agent can change"*|*"is not on the PATH this hook runs with"*) bad="$bad[$cmd/$h: AC1's words on a 127 that is not AC1's] " ;; esac
    case "$cmd" in "sh -c "*) cp "$t3d/err" "$t3d/pn-other-$h.err" ;; esac
  done
done
[ -z "$bad" ] && report "a 127 the gate cannot put on the hook's PATH says only what is known, under main's header" ok \
  || report "a 127 the gate cannot put on the hook's PATH says only what is known, under main's header" no "$bad"

# 423. #355 AC1, AC3 — mixed blocks: an exit 1 beside an AC1 127, and an AC1 127 beside an AC2
#      127. The header is main's, since not every failure is AC1's; each 127 has its own line
#      after its own output, and the block has one paragraph, AC1's, after the last failure.
#      RED on main. RED-CAPABLE under "swap the header when any failure is AC1's".
fixture r t3_repo pn-mixed1 "sh -c 'echo boom >&2; exit 1', $pn_miss"
fixture r2 t3_repo pn-mixed2 "$pn_miss, sh -c 'echo said; exit 127'"
bad=""
for h in claude-code antigravity; do
  pn_run "$r" "$h"; bad="$bad$(pn_chan "exit-1+AC1/$h" "$h")"
  case "$pn_err" in
    "$PN_HEAD

--- sh -c 'echo boom >&2; exit 1'
boom
--- $pn_miss
"*"
$PN_BARE

$(pn_para bare "$h")

$ADR_PARA") ;;
    *) bad="$bad[exit-1+AC1/$h: $(pn_seen)] " ;;
  esac
  rest=${pn_err#*"$PN_OPEN"}; case "$rest" in *"$PN_OPEN"*) bad="$bad[exit-1+AC1/$h: more than one paragraph] " ;; esac
  pn_run "$r2" "$h"; bad="$bad$(pn_chan "AC1+AC2/$h" "$h")"
  case "$pn_err" in
    "$PN_HEAD

--- $pn_miss
"*"
$PN_BARE
--- sh -c 'echo said; exit 127'
said
$PN_OTHER

$(pn_para bare "$h")

$ADR_PARA") ;;
    *) bad="$bad[AC1+AC2/$h: $(pn_seen)] " ;;
  esac
  rest=${pn_err#*"$PN_OPEN"}; case "$rest" in *"$PN_OPEN"*) bad="$bad[AC1+AC2/$h: more than one paragraph] " ;; esac
done
[ -z "$bad" ] && report "a block that mixes failures keeps main's header, a line per 127 and one paragraph" ok \
  || report "a block that mixes failures keeps main's header, a line per 127 and one paragraph" no "$bad"

# 424. #355 AC3 — a block with no 127 is main's, byte for byte, on both channels: an exit 1, and
#      an exit 126, the status for a command that was found and could not be run. Green on main,
#      where it is the block being held. RED-CAPABLE under "explain every non-zero status", and
#      under "print the paragraph for every failed block".
fixture r t3_repo pn-plain "sh -c 'echo boom >&2; exit 1', sh -c 'echo deny; exit 126'"
want="$PN_HEAD

--- sh -c 'echo boom >&2; exit 1'
boom
--- sh -c 'echo deny; exit 126'
deny

$ADR_PARA"
bad=""
for h in claude-code antigravity; do
  pn_run "$r" "$h"; bad="$bad$(pn_chan "$h" "$h")"
  [ "$pn_err" = "$want" ] || bad="$bad[$h: $(pn_seen); stderr: $(printf '%s' "$pn_err" | head -c 400)] "
done
[ -z "$bad" ] && report "a block with no 127 is main's, byte for byte" ok \
  || report "a block with no 127 is main's, byte for byte" no "$bad"

# 425. #355 Design step 3 — the line is appended on a line of its own. A validator whose output
#      does not end in a newline gets one before the line, and one that printed nothing gets
#      the line straight under its `--- <command>`, with no blank line between. The whole block
#      is compared, both outputs being the validators' own. RED on main. RED-CAPABLE under
#      "append the line as it is", which glues it onto `x`, and under "always write the newline".
fixture r t3_repo pn-glue "sh -c 'printf x; exit 127', sh -c 'exit 127'"
bad=""
for h in claude-code antigravity; do
  pn_run "$r" "$h"; bad="$bad$(pn_chan "$h" "$h")"
  [ "$pn_err" = "$PN_HEAD

--- sh -c 'printf x; exit 127'
x
$PN_OTHER
--- sh -c 'exit 127'
$PN_OTHER

$(pn_para other "$h")

$ADR_PARA" ] || bad="$bad[$h: $(pn_seen); stderr: $(printf '%s' "$pn_err" | head -c 500)] "
done
[ -z "$bad" ] && report "a 127's line stands on a line of its own, whatever the validator printed" ok \
  || report "a 127's line stands on a line of its own, whatever the validator printed" no "$bad"

# 426. #355 AC4 — a 127 stays an ordinary failure. A pass is recorded; then the line gains a
#      validator on no PATH, and one after it that copies `progress` out of the run dir. The run
#      blocks with AC1's line, leaves no pass record, and names itself failed in the start token;
#      `progress` holds `127 3 bare` and then `fail 3`, as the timeout block reads them; and the
#      next turn end runs the validators again and blocks again. RED on main, which has neither
#      the line nor the `127` record. RED-CAPABLE under "a 127 does not count as a failure".
fixture r t3_repo pn-ac4 "sh -c 'echo x >> ran.log'" '- Source globs: *.txt'; mkdir -p "$t3d/pn-tmp"
o1=$(t3_qg "$r"); [ -s "$r/.git/gate-sdd/quality-pass" ] && rec1=yes || rec1=no
printf -- '- Validators: %s\n- Source globs: *.txt\n' "sh -c 'echo x >> ran.log', $pn_miss, cat \"\$TMPDIR\"/gate-sdd-run.*/progress > progress.flag" > "$r/.steering/tech.md"
o2=$( TMPDIR="$t3d/pn-tmp"; export TMPDIR; t3_qg "$r" ); err2=$(cat "$t3d/err"); n2=$(qgp_runs "$r")
[ -e "$r/.git/gate-sdd/quality-pass" ] && rec2=yes || rec2=no
tok=$(cat "$r/.git/gate-sdd/quality-run" 2>/dev/null)
prog=$(tr '\n' ' ' < "$r/progress.flag" 2>/dev/null)
o3=$(t3_qg "$r"); n3=$(qgp_runs "$r"); [ -e "$r/.git/gate-sdd/quality-pass" ] && rec3=yes || rec3=no
case "$err2" in *"$PN_BARE"*) m=ok ;; *) m=no ;; esac
case "$tok" in *.failed) t=ok ;; *) t="no($tok)" ;; esac
case "$prog" in *"start 3 $pn_miss 127 3 bare fail 3 start 4 "*) p=ok ;; *) p="no($prog)" ;; esac
[ "$o1$o2$o3" = exit=0exit=2exit=2 ] && [ "$rec1$rec2$rec3" = yesnono ] && [ "$m$t$p" = okokok ] && [ "$n2$n3" = 23 ] \
  && report "a 127 is an ordinary failure: no pass is recorded, and the next turn end runs the validators" ok \
  || report "a 127 is an ordinary failure: no pass is recorded, and the next turn end runs the validators" no "exits=$o1,$o2,$o3 records=$rec1,$rec2,$rec3 line=$m token=$t progress=$p runs=$n2,$n3"

# 427. #355 AC5 — the text this change adds names nothing an agent could make the gate pass
#      through. From case 421's and 422's blocks, on each harness: the paragraph, found by its
#      opening words and with the printed PATH taken out, each 127's line, and the header's
#      clause where it was replaced. None may hold a hook file's name, a settings file's, a git
#      setting, the steering file or its line, a home-directory path, or a way to set a
#      variable. RED on main, where there is no paragraph to find. RED-CAPABLE under a remedy
#      that names any of them.
pn_levers() { # pn_levers <stderr file> <PATH> — prints what the added text names that it must not, or why it could not be read
  python3 -I - "$1" "$2" "$PN_OPEN" <<'PY'
import sys
err = open(sys.argv[1], "rb").read().decode("utf-8", "replace")
path, opening = sys.argv[2], sys.argv[3]
i = err.find("\n\n" + opening)
if i < 0:
    print("no paragraph"); sys.exit()
rest = err[i + 2 + len(opening):]
if not rest.startswith(path):
    print("the paragraph does not print the PATH"); sys.exit()
added = [opening + rest[len(path):].split("\n\n", 1)[0]]
added += [l for l in err.splitlines() if l.startswith("gate-sdd: exit 127")]
head = err.splitlines()[0]
if "fix the failure rather than working around the gate" not in head:
    added.append(head.split("they gate CI too", 1)[-1])
if len(added) < 2:
    print("no line for a 127"); sys.exit()
text = "\n".join(added)
hits = [w for w in ("hooks.json", "settings.json", "git config", "tech.md", "Validators", "~/", "export", "launchctl") if w in text]
if hits:
    print("names " + ", ".join(hits))
PY
}
bad=""
for h in claude-code antigravity; do
  o=$(pn_levers "$t3d/pn-bare-$h.err" "$PATH" 2>&1); [ -z "$o" ] || bad="$bad[AC1/$h: $o] "
  o=$(pn_levers "$t3d/pn-other-$h.err" "$pn_bin:$PATH" 2>&1); [ -z "$o" ] || bad="$bad[AC2/$h: $o] "
done
[ -z "$bad" ] && report "the text a 127 adds names nothing an agent could make the gate pass through" ok \
  || report "the text a 127 adds names nothing an agent could make the gate pass through" no "$bad"

# 428. #355 AC1, Design step 4 — the remedy is the harness's own, one row each. Claude Code's
#      names starting `claude` from a terminal and the desktop app's login shell, and not `agy`;
#      Antigravity's names starting `agy` and neither of the others. A hook file with no marker,
#      read as Antigravity by its variables, gets Antigravity's: the wording follows the test the
#      block's exit status follows. RED on main. RED-CAPABLE under "one remedy for both".
cc=$(cat "$t3d/pn-bare-claude-code.err" 2>/dev/null); agy=$(cat "$t3d/pn-bare-antigravity.err" 2>/dev/null)
o3=$( ANTIGRAVITY_AGENT=1; export ANTIGRAVITY_AGENT; t3_qg "$t3d/pn-bare" ); nm=$(cat "$t3d/err")
case "$cc" in *"A person can: start 'claude' from a terminal whose shell has the tool on its PATH"*"for the desktop app, put the tool's directory on the login shell's PATH, then quit and reopen the app."*) c1=ok ;; *) c1=no ;; esac
case "$cc" in *"'agy'"*) c1="no(names agy)" ;; esac
case "$agy" in *"A person can: start 'agy' from a terminal whose shell has the tool on its PATH."*) c2=ok ;; *) c2=no ;; esac
case "$agy" in *"'claude'"*|*"desktop app"*) c2="no(names Claude Code's)" ;; esac
case "$o3:$nm" in exit=0:*"A person can: start 'agy' from a terminal"*) c3=ok ;; *) c3="no($o3)" ;; esac
[ "$c1$c2$c3" = okokok ] && report "a 127's remedy is worded for the harness the gate runs under" ok \
  || report "a 127's remedy is worded for the harness the gate runs under" no "claude-code=$c1 antigravity=$c2 no-marker=$c3"

# The timeout block, and the PATH's bytes. The parent's timeout block carries the line each 127
# left in its tail and the same paragraph, and reads each printed failure's class from `progress`
# alone. Both blocks print a PATH they did not write, which may hold any byte. The timed runs go
# as cases 294 to 309 do: concurrently through t3_run, at a budget of 3 s with a 20 s validator
# last, judged once all have finished, each with an elapsed bound beside its outcome.
pn_tb() { # pn_tb <name> — a timed run's block, read as pn_run leaves one, and its elapsed time in $pn_ms
  cp "$t3d/$1.run/out" "$t3d/out"; cp "$t3d/$1.run/err" "$t3d/err"
  pn_rc=$(t3f "$1.run/exit"); pn_ms=$(t3f "$1.run/ms"); pn_read
}
pn_jobs=""
pn_go() { # pn_go <name> <harness> <validators> [<PATH>] — a fixture at a budget of 3 s, holding say.sh, and its gate started in the background
  fixture _pg t3_repo "$1" "$3" '- Validator budget: 3'
  printf '#!/bin/sh\necho "%s"\nexit 1\n' "$PN_BARE" > "$_pg/say.sh"; chmod +x "$_pg/say.sh"
  ( GATE_SDD_HARNESS=$2; PATH=${4-$PATH}; export GATE_SDD_HARNESS PATH; t3_run "$1" "$_pg" hooks/quality-gate.sh ) & pn_jobs="$pn_jobs $!"
}
# Two PATH entries of bytes no gate wrote, built by printf and never typed: (a) a tab, both
# quotes, a backslash, `%s` and a two-byte character; (b) a lone byte that is not UTF-8.
pn_pa="$t3d/$(printf 'pn\ta\047b"c\\d%%se\303\251f'):$PATH"; printf '%s' "$pn_pa" > "$t3d/pn-path-a"
pn_pb="$t3d/$(printf 'pn\377ff'):$PATH"; printf '%s' "$pn_pb" > "$t3d/pn-path-b"
pn_bytes() { # pn_bytes <tag> <stdout> <stderr> <exit> <wanted exit> <PATH file> <a|b> <header> — prints nothing when the block holds that PATH: raw on stderr, and in a strict reason that is stderr's text as gbs_expect decodes it
  python3 -I - "$@" "$PN_OPEN" "$ADR_PARA" "$gbs_expect" <<'PY'
import sys
tag, out, err, rc, want, pathf, kind, head, opening, para, lib = sys.argv[1:12]
exec(lib)
try:
    e, path = open(err, "rb").read(), open(pathf, "rb").read()
    shown = expect(path)
    if kind == "a":
        if shown.encode("utf-8") != path or not all(x in shown for x in (chr(9), chr(39), chr(34), chr(92), "%s", chr(0xE9))):
            raise ValueError("the fixture's PATH is not (a)'s: " + repr(path[:80]))
    elif bytes([0xFF]) not in path or "pn" + chr(0xFFFD) + "ff" not in shown or shown.count(chr(0xFFFD)) != 1:
        raise ValueError("the fixture's PATH is not (b)'s: " + repr(path[:80]))
    if rc != want:
        raise ValueError(f"exit {rc}")
    r = block_reason(open(out, "rb").read())
    if not e.startswith(head.encode() + b"\n") or not e.endswith(("\n\n" + para + "\n").encode()):
        raise ValueError("stderr is not this block: " + repr(e[:80]))
    if e.count(b"\n\n" + opening.encode() + path + b"\n") != 1:
        raise ValueError("stderr does not hold the PATH's bytes, once")
    if r != expect(e[:-1]):
        raise ValueError("the reason is not stderr's text, decoded")
    if r.count("\n\n" + opening + shown + "\n") != 1:
        raise ValueError("the reason does not hold the PATH, once")
except Exception as x:
    print(f"[{tag}: {str(x)[:200]}] ", end="")
PY
}

for h in claude-code antigravity; do
  pn_go "pn-tb-bare-$h" "$h" "$pn_miss, sleep 20"
  pn_go "pn-tb-said-$h" "$h" "./say.sh, sleep 20"
  pn_go "pn-tb-a-$h" "$h" "$pn_miss, sleep 20" "$pn_pa"
  pn_go "pn-tb-b-$h" "$h" "$pn_miss, sleep 20" "$pn_pb"
done
pn_go pn-tb-both claude-code "$pn_miss, sh -c 'exit 127', sleep 20"
pn_go pn-tb-other antigravity "sh -c 'exit 127', sleep 20"

# 429. #355 AC6 — the child's block is a block whatever bytes the PATH holds. Case 421's fixture
#      under each PATH, on both harnesses and in both locales: stdout is one strict JSON object,
#      stderr holds the PATH's raw bytes once, and the reason is stderr's text as gbs_expect
#      decodes it, so (a)'s PATH is there exactly and (b)'s byte is one U+FFFD. RED on main,
#      which prints no PATH. RED-CAPABLE under "print the PATH as part of the format", which
#      loses (a)'s `%s`.
bad=""
for k in a b; do
  case "$k" in a) p=$pn_pa ;; *) p=$pn_pb ;; esac
  for h in claude-code antigravity; do
    case "$h" in antigravity) want=0 ;; *) want=2 ;; esac
    for loc in C "${gbs_utf8:-C}"; do
      o=$( LC_ALL=$loc; GATE_SDD_HARNESS=$h; PATH=$p; export LC_ALL GATE_SDD_HARNESS PATH; t3_qg "$t3d/pn-bare" )
      bad="$bad$(pn_bytes "$k/$h/$loc" "$t3d/out" "$t3d/err" "${o#exit=}" "$want" "$t3d/pn-path-$k" "$k" "$PN_HEAD_HOST")"
    done
  done
done
[ -z "$bad" ] && report "the child's block holds the PATH whatever its bytes: raw on stderr, strict JSON in the reason" ok \
  || report "the child's block holds the PATH whatever its bytes: raw on stderr, strict JSON in the reason" no "$bad"

for p in $pn_jobs; do while kill -0 "$p" 2>/dev/null; do wait "$p"; done; done

# 430. #355 AC1, AC2 — the timeout block. A 127 before the validator the deadline cut off keeps
#      its line under its own output, and the block carries the paragraph once, after the
#      failures and before the timeout block's own remedy, under the timeout block's own header:
#      AC1's on both harnesses, AC1's when an AC2 127 follows an AC1 one, and AC2's for an AC2
#      127 alone. RED on main, whose timeout block has neither. RED-CAPABLE under "the paragraph
#      is the child's alone", "every 127 the timeout block prints is AC1's" and "the last 127's
#      class is the block's".
bad=""
for h in claude-code antigravity; do
  pn_tb "pn-tb-bare-$h"; bad="$bad$(pn_chan "AC1/$h" "$h")"
  case "$pn_err" in
    "$PN_TB_HEAD

--- $pn_miss
"*"
$PN_BARE
$PN_CUT

$(pn_para bare "$h")

$PN_TB_FIX

$ADR_PARA") ;;
    *) bad="$bad[AC1/$h: $(pn_seen)] " ;;
  esac
  rest=${pn_err#*"$PATH"}; case "$rest" in *"$PATH"*) bad="$bad[AC1/$h: the PATH is printed more than once] " ;; esac
  [ "${pn_ms:-99999}" -le 8000 ] || bad="$bad[AC1/$h: $pn_ms ms] "
done
pn_tb pn-tb-both; bad="$bad$(pn_chan AC1+AC2 claude-code)"
case "$pn_err" in
  "$PN_TB_HEAD

--- $pn_miss
"*"
$PN_BARE
--- sh -c 'exit 127'
$PN_OTHER
$PN_CUT

$(pn_para bare claude-code)

$PN_TB_FIX

$ADR_PARA") ;;
  *) bad="$bad[AC1+AC2: $(pn_seen)] " ;;
esac
rest=${pn_err#*"$PN_OPEN"}; case "$rest" in *"$PN_OPEN"*) bad="$bad[AC1+AC2: more than one paragraph] " ;; esac
[ "${pn_ms:-99999}" -le 8000 ] || bad="$bad[AC1+AC2: $pn_ms ms] "
pn_tb pn-tb-other; bad="$bad$(pn_chan AC2 antigravity)"
[ "$pn_err" = "$PN_TB_HEAD

--- sh -c 'exit 127'
$PN_OTHER
$PN_CUT

$(pn_para other antigravity)

$PN_TB_FIX

$ADR_PARA" ] || bad="$bad[AC2: $(pn_seen); stderr: $(printf '%s' "$pn_err" | head -c 500)] "
[ "${pn_ms:-99999}" -le 8000 ] || bad="$bad[AC2: $pn_ms ms] "
[ -z "$bad" ] && report "the timeout block carries a 127's line and the paragraph, under its own header and remedy" ok \
  || report "the timeout block carries a 127's line and the paragraph, under its own header and remedy" no "$bad"

# 431. #355 AC3, Design step 4 — a 127 is known from `progress`, never from a tail's text. A
#      validator that prints AC1's line itself and exits 1, before the cut-off: the timeout block
#      is main's, byte for byte, with that line as the output it is and no paragraph. Green on
#      main, where it is the block being held. RED-CAPABLE under "find a 127 by the line in its
#      tail".
want="$PN_TB_HEAD

--- ./say.sh
$PN_BARE
$PN_CUT

$PN_TB_FIX

$ADR_PARA"
bad=""
for h in claude-code antigravity; do
  pn_tb "pn-tb-said-$h"; bad="$bad$(pn_chan "$h" "$h")"
  [ "$pn_err" = "$want" ] || bad="$bad[$h: $(pn_seen); stderr: $(printf '%s' "$pn_err" | head -c 500)] "
  [ "${pn_ms:-99999}" -le 8000 ] || bad="$bad[$h: $pn_ms ms] "
done
[ -z "$bad" ] && report "a validator that prints a 127's line and exits 1 leaves the timeout block main's, byte for byte" ok \
  || report "a validator that prints a 127's line and exits 1 leaves the timeout block main's, byte for byte" no "$bad"

# 432. #355 AC6 — the timeout block is a block whatever bytes the PATH holds: case 429's check,
#      on the block the parent builds, on both harnesses. RED on main, which prints no PATH.
#      RED-CAPABLE under "print the PATH as part of the format".
bad=""
for k in a b; do
  for h in claude-code antigravity; do
    case "$h" in antigravity) want=0 ;; *) want=2 ;; esac
    n="pn-tb-$k-$h"; ms=$(t3f "$n.run/ms")
    bad="$bad$(pn_bytes "$k/$h" "$t3d/$n.run/out" "$t3d/$n.run/err" "$(t3f "$n.run/exit")" "$want" "$t3d/pn-path-$k" "$k" "$PN_TB_HEAD")"
    [ "${ms:-99999}" -le 8000 ] || bad="$bad[$k/$h: $ms ms] "
  done
done
[ -z "$bad" ] && report "the timeout block holds the PATH whatever its bytes: raw on stderr, strict JSON in the reason" ok \
  || report "the timeout block holds the PATH whatever its bytes: raw on stderr, strict JSON in the reason" no "$bad"

# 433. #363 AC3 — scripts/check-manifests.py enforces Antigravity's 24,000-byte UTF-8 body cap
#      across every skills/*/SKILL.md and forbids YAML frontmatter on non-SKILL.md reference files
#      under skills/<name>/, failing closed on missing/unclosed frontmatter, invalid UTF-8,
#      missing SKILL.md, empty/unreadable skills/, or over-cap bodies.
bad=""
fixture r manifest_repo mf-363-control
out=$(run_manifest "$r"); [ "$out" = "0" ] || bad="$bad[control=$out: $(cat "$TMP/mferr")] "

# Exact 24,000 UTF-8 bytes (8,000 × 3-byte em-dashes, plus leading/trailing whitespace so raw > 24,000
# while stripped UTF-8 == 24,000) MUST pass; adding 1 ASCII byte (24,001 UTF-8 bytes) MUST fail.
fixture r manifest_repo mf-363-exact
python3 - "$r/skills/worklog/SKILL.md" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
p.write_bytes(b"---\nname: worklog\ndescription: test\n---\n\n  " + ("\u2014" * 8000).encode("utf-8") + b"  \n")
PYEOF
out=$(run_manifest "$r"); [ "$out" = "0" ] || bad="$bad[exact-24000=$out: $(cat "$TMP/mferr")] "

fixture r manifest_repo mf-363-over
python3 - "$r/skills/worklog/SKILL.md" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
p.write_bytes(b"---\nname: worklog\ndescription: test\n---\n\n" + ("\u2014" * 8000).encode("utf-8") + b"x\n")
PYEOF
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[over-24001=$out] "
case "$err" in *"skills/worklog/SKILL.md"*24001*24000*) ;; *) bad="$bad[over-msg=$err] " ;; esac

# Missing/unclosed frontmatter fails closed.
fixture r manifest_repo mf-363-nofm
printf '# no frontmatter\n' > "$r/skills/worklog/SKILL.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[nofm=$out] "
case "$err" in *"skills/worklog/SKILL.md"*) ;; *) bad="$bad[nofm-msg=$err] " ;; esac

# Invalid UTF-8 in SKILL.md body fails closed.
fixture r manifest_repo mf-363-badutf8
python3 - "$r/skills/worklog/SKILL.md" <<'PYEOF'
import pathlib, sys
pathlib.Path(sys.argv[1]).write_bytes(b"---\nname: worklog\ndescription: test\n---\n\xff\xfe\n")
PYEOF
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[badutf8=$out] "
case "$err" in *"skills/worklog/SKILL.md"*) ;; *) bad="$bad[badutf8-msg=$err] " ;; esac

# Empty skills/ fails closed.
fixture r manifest_repo mf-363-empty
rm -rf "$r/skills"/*
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[empty-skills=$out] "

# Missing SKILL.md in a skill subdirectory (e.g. misspelled skill.md) fails closed.
fixture r manifest_repo mf-363-misspelled
mkdir -p "$r/skills/bogus"
printf -- '---\nname: bogus\ndescription: test\n---\nbody\n' > "$r/skills/bogus/skill.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[missing-skill-md=$out] "
case "$err" in *"skills/bogus"*) ;; *) bad="$bad[missing-skill-md-msg=$err] " ;; esac

# Non-SKILL.md reference file carrying YAML frontmatter fails closed.
fixture r manifest_repo mf-363-reffm
mkdir -p "$r/skills/init/references"
printf -- '---\nname: bad-ref\n---\nbody\n' > "$r/skills/init/references/bad.md"
out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
[ "$out" = "1" ] || bad="$bad[ref-fm=$out] "
case "$err" in *"skills/init/references/bad.md"*) ;; *) bad="$bad[ref-fm-msg=$err] " ;; esac

# Unreadable skills/ directory fails closed (non-root only).
if [ "$(id -u)" -ne 0 ]; then
  fixture r manifest_repo mf-363-unreadable
  chmod 000 "$r/skills"
  out=$(run_manifest "$r"); err=$(cat "$TMP/mferr")
  chmod 755 "$r/skills"
  [ "$out" = "1" ] || bad="$bad[unreadable-skills=$out] "
fi

[ -z "$bad" ] && report "check-manifests enforces the 24,000-byte UTF-8 skill body cap and forbids frontmatter on skill references" ok \
  || report "check-manifests enforces the 24,000-byte UTF-8 skill body cap and forbids frontmatter on skill references" no "$bad"

# 434. #363 AC4 — scripts/check-skill-contracts.py verifies that every non-SKILL.md Markdown file
#      under skills/<name>/ (covering skills/init/references/*.md and skills/spec/templates.md) is
#      linked via a Markdown link from its owning skills/<name>/SKILL.md, rejecting bare prose
#      mentions, `..` traversals, URLs, and unreadable or invalid-UTF-8 files.
bad=""
fixture r contracts_repo contracts-363-control
out=$(run_contracts "$r"); [ "$out" = "0" ] || bad="$bad[control=$out: $(cat "$TMP/cerr")] "

# Unlinked reference file under skills/init/references/ fails closed.
fixture r contracts_repo contracts-363-unlinked-init
printf '# Orphan\n\nNever linked.\n' > "$r/skills/init/references/orphan.md"
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[unlinked-init=$out] "
case "$err" in *"skills/init/references/orphan.md"*) ;; *) bad="$bad[unlinked-init-msg=$err] " ;; esac

# Unlinked skills/spec/templates.md fails closed (covers sibling reference files too).
fixture r contracts_repo contracts-363-unlinked-spec
python3 - "$r/skills/spec/SKILL.md" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
p.write_text(p.read_text().replace("(./templates.md)", "(./other.md)"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[unlinked-spec=$out] "
case "$err" in *"skills/spec/templates.md"*) ;; *) bad="$bad[unlinked-spec-msg=$err] " ;; esac

# Bare prose mention without a Markdown link fails closed.
fixture r contracts_repo contracts-363-bare
printf '# Bare\n' > "$r/skills/init/references/bare.md"
printf '\nSee references/bare.md for details.\n' >> "$r/skills/init/SKILL.md"
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[bare=$out] "
case "$err" in *"skills/init/references/bare.md"*) ;; *) bad="$bad[bare-msg=$err] " ;; esac

# `..` traversal or external URL link does not satisfy the relative reference link check.
fixture r contracts_repo contracts-363-traversal
printf '# Trav\n' > "$r/skills/init/references/trav.md"
printf '\nSee [trav](../init/references/trav.md) and [url](https://example.com/references/trav.md).\n' >> "$r/skills/init/SKILL.md"
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[traversal=$out] "
case "$err" in *"skills/init/references/trav.md"*) ;; *) bad="$bad[traversal-msg=$err] " ;; esac

# Valid relative Markdown link (with optional #fragment and title) passes.
fixture r contracts_repo contracts-363-valid-link
printf '# Valid\n' > "$r/skills/init/references/valid.md"
printf '\nSee [valid](./references/valid.md#top "Valid Ref").\n' >> "$r/skills/init/SKILL.md"
out=$(run_contracts "$r"); [ "$out" = "0" ] || bad="$bad[valid-link=$out: $(cat "$TMP/cerr")] "

# Moved init needle mutation in verification.md fails closed.
fixture r contracts_repo contracts-363-moved-needle
python3 - "$r/skills/init/references/verification.md" <<'PYEOF'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
p.write_text(p.read_text().replace("Check whether it can actually be invoked", "Assume it works"))
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[moved-needle=$out] "
case "$err" in *"skills/init/references/verification.md"*) ;; *) bad="$bad[moved-needle-msg=$err] " ;; esac

# Invalid UTF-8 in owning SKILL.md fails closed cleanly (no traceback).
fixture r contracts_repo contracts-363-badutf8
python3 - "$r/skills/init/SKILL.md" <<'PYEOF'
import pathlib, sys
pathlib.Path(sys.argv[1]).write_bytes(b"\xff\xfe\n")
PYEOF
out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
[ "$out" = "1" ] || bad="$bad[badutf8=$out] "
case "$err" in *Traceback*) bad="$bad[badutf8-tb=$err] " ;; esac

# Unreadable skills/init/references/ directory fails closed (non-root only).
if [ "$(id -u)" -ne 0 ]; then
  fixture r contracts_repo contracts-363-unreadable
  chmod 000 "$r/skills/init/references"
  out=$(run_contracts "$r"); err=$(cat "$TMP/cerr")
  chmod 755 "$r/skills/init/references"
  [ "$out" = "1" ] || bad="$bad[unreadable=$out] "
  case "$err" in *Traceback*) bad="$bad[unreadable-tb=$err] " ;; esac
fi

[ -z "$bad" ] && report "check-skill-contracts pins every skill reference file as linked from its owning SKILL.md" ok \
  || report "check-skill-contracts pins every skill reference file as linked from its owning SKILL.md" no "$bad"

suite_file_ran quality-gate-validator-not-found
