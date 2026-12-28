# --- GATE_SDD_HARNESS: the hook file says which harness reads the block (#302) ----------------
#
# A gate guessed its harness from ANTIGRAVITY_* variables, which a nested session inherits: a
# Claude Code session started from a shell inside Antigravity read every block as Antigravity's,
# exited 0, and Claude Code ended the turn. Claude Code's own CLAUDECODE=1 would break the mirror
# case the same way. The hook file knows its harness, so it says so: the Antigravity template runs
# each gate as `GATE_SDD_HARNESS=antigravity sh …`, and plugin-gate.sh exports claude-code. The
# marker wins; with none, or a value it does not know, the gate keeps the old reading (AC6, C4).

# 396. #302 AC5, AC6 — gate_block's channel by marker, against an inherited variable of the other
#      harness. On main the marker is not read, so the first row exits 0 and the second's
#      CLAUDECODE changes nothing either way.
gbh_res=''
for row in "claude-code ANTIGRAVITY_AGENT 2" "claude-code ANTIGRAVITY_CONVERSATION_ID 2" \
           "antigravity CLAUDECODE 0" "- ANTIGRAVITY_AGENT 0" "- CLAUDECODE 2" "claudecode ANTIGRAVITY_AGENT 0"; do
  h=${row%% *}; v=${row#* }; want=${v#* }; v=${v%% *}
  (
    [ "$h" = - ] || { GATE_SDD_HARNESS=$h; export GATE_SDD_HARNESS; }
    eval "$v=1; export $v"
    . "$ROOT/hooks/gate-lib.sh"; gate_block "marker probe"
  ) > "$TMP/gbh.out" 2> "$TMP/gbh.err"; rc=$?
  if [ "$rc" = "$want" ] && [ "$(cat "$TMP/gbh.out")" = "{\"decision\":\"continue\",\"reason\":\"marker probe\\n\\n$ADR_PARA\"}" ] \
     && [ "$(cat "$TMP/gbh.err")" = "marker probe

$ADR_PARA" ]; then gbh_res="$gbh_res ok"; else gbh_res="$gbh_res $h/$v=$rc"; fi
done
[ "$gbh_res" = " ok ok ok ok ok ok" ] \
  && report "gate_block takes its channel from GATE_SDD_HARNESS, and keeps the old reading without one" ok \
  || report "gate_block takes its channel from GATE_SDD_HARNESS, and keeps the old reading without one" no "$gbh_res"

# 397. #302 AC5, AC6 — the bootstrap guards decide the same way, for the one state that cannot
#      call gate_block: each gate with its library absent, under the marker and an inherited
#      variable of the other harness.
gbh_res=''
for gate in $BS_GATES; do
  fixture r bs_repo "bs-marker-${gate%.sh}"; rm -f "$r/hooks/gate-lib.sh"
  out=$( GATE_SDD_HARNESS=claude-code ANTIGRAVITY_AGENT=1; export GATE_SDD_HARNESS ANTIGRAVITY_AGENT; run_bs "$r" "$gate" )
  case "$out" in *"exit=2"*) gbh_res="$gbh_res ok" ;; *) gbh_res="$gbh_res $gate/cc=$out" ;; esac
  out=$( GATE_SDD_HARNESS=antigravity CLAUDECODE=1; export GATE_SDD_HARNESS CLAUDECODE; run_bs "$r" "$gate" )
  case "$out" in *"exit=0"*) gbh_res="$gbh_res ok" ;; *) gbh_res="$gbh_res $gate/agy=$out" ;; esac
done
[ "$gbh_res" = " ok ok ok ok" ] \
  && report "the bootstrap guards take their channel from GATE_SDD_HARNESS" ok \
  || report "the bootstrap guards take their channel from GATE_SDD_HARNESS" no "$gbh_res"



suite_file_ran harness-variable
