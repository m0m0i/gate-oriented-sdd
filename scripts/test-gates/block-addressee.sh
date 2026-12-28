# --- every block says who it is for (#329) -------------------------------------------------
#
# Antigravity runs a workspace's Stop hooks in a subagent's own turn (docs/verified.md, #329's
# runs on CLI 1.4.7), so the reviewer `implement` spawns there meets these gates when it
# finishes, and every block is written to the session doing the work: run the reviewer, write
# the receipt, fix the validator, wait for it. The gates cannot tell whose turn it is, so each
# block ends with one paragraph saying whom it is for and that a reviewer ends its turn. These
# cases hold every kind of block to it, on both channels: the reason ends in the paragraph
# after one blank line, and so does stderr, each exactly once. ADR_PARA, at the top, is the text.

# adr_check <tag> <stdout> <stderr> <exit> <wanted exit>: prints nothing when the block holds.
adr_check() {
  python3 -I - "$@" "$ADR_PARA" <<'PY'
import json, sys
tag, out, err, rc, want, para = sys.argv[1:7]
bad = []
o = open(out, "rb").read().decode("utf-8", "replace")
e = open(err, "rb").read().decode("utf-8", "replace")
if rc != want: bad.append(f"exit {rc}")
try:
    if o.count("\n") != 1 or not o.endswith("\n"): raise ValueError("not one line")
    r = json.loads(o)["reason"]
    if not r.endswith("\n\n" + para) or r.count(para) != 1: bad.append("reason " + repr(r[-90:]))
except Exception as x:
    bad.append(f"json {x}")
if not e.endswith("\n\n" + para + "\n") or e.count(para) != 1: bad.append("stderr " + repr(e[-90:]))
if bad: print(f"{tag}: " + "; ".join(bad))
PY
}

# 403. #329 AC1, AC2 — the blocks a reviewer meets at its turn end, from the real gates, which run
#      as a bounded child and hand its block on (#304): the review gate's no-receipt, BLOCKED and
#      stale arms and its other-branch scan, and the quality gate's failure and deadline. Each
#      still blocks as before; the no-receipt arm still names waiting (#27). On main no block
#      carries the paragraph.
adr_res=''
fixture r make_repo adr-norcpt 0
fixture r2 make_repo adr-blocked 0
printf 'reviewed_sha=%s\nverdict=BLOCKED\n' "$(cd "$r2" && git rev-parse HEAD)" > "$r2/.specs/9-feature/.review-receipt"
fixture r3 make_repo adr-stale 0
printf 'reviewed_sha=%s\nverdict=CLEAN\n' "$(cd "$r3" && git rev-parse HEAD~1)" > "$r3/.specs/9-feature/.review-receipt"
fixture r4 make_repo adr-scan 1; park_spec "$r4" 12-parked 0
fixture q1 qg_repo adr-qgfail                       # this section's qg_repo: a validator that fails
fixture q2 qg_repo adr-qgslow
printf -- '- Validators: sh -c "exec sleep 20"\n- Source globs: *.txt\n- Validator budget: 1\n' > "$q2/.steering/tech.md"
for row in "norcpt $r review" "blocked $r2 review" "stale $r3 review" "scan $r4 review" "qgfail $q1 quality" "qgslow $q2 quality"; do
  set -- $row
  for h in claude-code:2 antigravity:0; do
    ( cd "$2" && GATE_SDD_HARNESS=${h%:*} sh "hooks/$3-gate.sh" > "$TMP/adr.out" 2> "$TMP/adr.err"; echo "$?" > "$TMP/adr.rc" )
    adr_res="$adr_res$(adr_check "$1/${h%:*}" "$TMP/adr.out" "$TMP/adr.err" "$(cat "$TMP/adr.rc")" "${h#*:}")"
    # Each row is the arm it names, so a fixture that drifts into another arm fails here.
    case "$1:$(cat "$TMP/adr.err")" in
      norcpt:*"already running, wait for it"*|blocked:*"verdict is 'BLOCKED'"*|stale:*"source changed since"*) ;;
      scan:*"on a branch other than"*|qgfail:*"a gating validator failed"*|qgslow:*"did not finish within"*) ;;
      *) adr_res="$adr_res $1/${h%:*}: not its arm;" ;;
    esac
  done
done
[ -z "$adr_res" ] \
  && report "every block a reviewer meets at its turn end says it is for the session doing the work" ok \
  || report "every block a reviewer meets at its turn end says it is for the session doing the work" no "$adr_res"

# 404. #329 AC1 — the fixed reason gate_block falls back to when the escape fails (#302's AC3)
#      carries the paragraph too, and stderr still carries the message with it. The last row is
#      an escape that prints part of a reason and exits 0: a reason that does not end in the
#      paragraph was cut short, so it gets the fixed one too. On main that row's reason is the part.
mkdir -p "$gbf/bincut"; printf '#!/bin/sh\nprintf partial\nexit 0\n' > "$gbf/bincut/awk"; chmod +x "$gbf/bincut/awk"
adr_res=''
for ch in cc:2 agy:0 cccut:2; do
  case "$ch" in *cut*) adr_bin=$gbf/bincut ;; *) adr_bin=$gbf/bin ;; esac
  (
    PATH=$adr_bin:$PATH
    [ "${ch%:*}" = agy ] && { GATE_SDD_HARNESS=antigravity; export GATE_SDD_HARNESS; }
    . "$ROOT/hooks/gate-lib.sh"; gate_block "the real message"
  ) > "$TMP/adr.out" 2> "$TMP/adr.err"; rc=$?
  adr_res="$adr_res$(adr_check "fallback/${ch%:*}" "$TMP/adr.out" "$TMP/adr.err" "$rc" "${ch#*:}")"
  case "$(cat "$TMP/adr.out")" in *"could not be encoded"*) ;; *) adr_res="$adr_res fallback/${ch%:*}: not the fixed reason;" ;; esac
done
[ -z "$adr_res" ] \
  && report "gate_block's fixed fallback reason says it is for the session doing the work" ok \
  || report "gate_block's fixed fallback reason says it is for the session doing the work" no "$adr_res"

# 405. #329 AC1 — the blocks written by hand, for the states that cannot call gate_block: each
#      gate's bootstrap guard with its library absent, and plugin-gate.sh refusing a name it does
#      not run. The bootstrap-drift case above already holds the guard's output to gate_block's.
adr_res=''
for gate in $BS_GATES; do
  fixture r bs_repo "adr-bs-${gate%.sh}"; rm -f "$r/hooks/gate-lib.sh"
  for h in claude-code:2 antigravity:0; do
    out=$( GATE_SDD_HARNESS=${h%:*}; export GATE_SDD_HARNESS; run_bs "$r" "$gate" )
    adr_res="$adr_res$(adr_check "$gate/${h%:*}" "$TMP/bsout" "$TMP/bserr" "${out#exit=}" "${h#*:}")"
  done
done
( cd "$TMP" && sh "$ROOT/hooks/plugin-gate.sh" no-such-gate.sh > "$TMP/adr.out" 2> "$TMP/adr.err" ); rc=$?
adr_res="$adr_res$(adr_check plugin-gate "$TMP/adr.out" "$TMP/adr.err" "$rc" 2)"
[ -z "$adr_res" ] \
  && report "the hand-written blocks say they are for the session doing the work" ok \
  || report "the hand-written blocks say they are for the session doing the work" no "$adr_res"


suite_file_ran block-addressee
