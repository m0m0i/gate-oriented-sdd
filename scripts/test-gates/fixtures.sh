# --- a case gets its fixture, or the suite stops (#381) ---------------------------
#
# This section is last: it calls every builder, and a builder is defined in the section that uses it.

# The builders: the functions that make a fixture and say where. `path` prints the directory it
# made; `at` is told the directory. Each row is that, whether the builder runs git, the builder,
# and arguments it builds with. The case under AC6 fails on a builder with no row here.
fixture_builders() { cat <<'FIXTURE_BUILDERS'
path git make_repo fxb-make_repo 0
path git agy_digest_repo fxb-agy_digest_repo
path - allowlist_repo fxb-allowlist_repo
path - anchor_repo fxb-anchor_repo '- Owns: x'
path git antigravity_repo fxb-antigravity_repo 1
path git bs_repo fxb-bs_repo
path - bt_repo fxb-bt_repo
path git cascade_repo fxb-cascade_repo bootstrap
path git contract_repo fxb-contract_repo
path - contracts_repo fxb-contracts_repo
path - cpath_repo fxb-cpath_repo
path - docset_repo fxb-docset_repo full
path git fences_repo fxb-fences_repo
path git ghg_reg_repo fxb-ghg_reg_repo
path git hf_repo fxb-hf_repo
path git hook_repo fxb-hook_repo
path git leak_repo fxb-leak_repo
path git lock_repo fxb-lock_repo
path - manifest_repo fxb-manifest_repo
path git pg_repo fxb-pg_repo
path git qg_repo fxb-qg_repo
path git qgp_repo fxb-qgp_repo
path - readme_repo fxb-readme_repo
path - receipt_repo fxb-receipt_repo
path git shaped_repo fxb-shaped_repo '## 3. Tasks'
path - specs_repo fxb-specs_repo
path git t3_repo fxb-t3_repo true
path git t4_repo fxb-t4_repo
path - templates_repo fxb-templates_repo
path git uw_repo fxb-uw_repo 0
path git vbump_repo fxb-vbump_repo
path git whole_spec_repo fxb-whole_spec_repo '# Spec: feature'
path git anc_git fxb-anc_git
path - init_tree fxb-init_tree bootstrap
path - install_reviewers fxb-install_reviewers .claude/agents
path - docset_repo_tpl fxb-docset_repo_tpl
path - ghg_fake fxb-ghg_fake 'x = 1'
path - ghg_checkout fxb-ghg_checkout
path - adopted_tree fxb-adopted_tree
path - nomode_tree fxb-nomode_tree
path - mutate_agy_template fxb-mutate_agy_template 'pass'
path - lib_elsewhere fxb-lib_elsewhere
path - lk_shim fxb-lk_shim 'exit 1'
path - lk_unwritable fxb-lk_unwritable names
path - lk_git fxb-lk_git log
at git sib_docs_repo "$TMP/fxb-sib_docs_repo"
at git st_repo "$TMP/fxb-st_repo"
FIXTURE_BUILDERS
}

# fixture_lint <file>... — prints every builder call that goes round `fixture`, every builder with no
# row in fixture_builders, every row these files do not define or never ask `fixture` for, and every
# list of commands in a row's builder in which errexit does not see a failed step. Nothing printed
# is a pass. Comment lines and heredoc bodies are not commands, and quoted text is not operators.
#   A builder with no row is a function named *_repo, or one that makes a directory or asks `fixture`
#   for one and whose last command prints $TMP/… or a variable it set to that. The fx_* doubles of
#   this section's cases are not read for that.
#   A list errexit sees into is `[ … ] && x` or `[ … ] || x` from the start of a line, a closing
#   `|| true`, and a `( … )` list that holds no loop, `if`, `case` or brace group.
fixture_lint() {
  awk -v names="$(fixture_builders | awk '{ printf "%s ", $3 }')" -v q="'" '
    function bare(s,   o, i, c) {  # s without its quoted text and its comment; qst carries a quote over lines
      o = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (qst == q) { if (c == q) qst = ""; continue }
        if (c == "\\") { i++; continue }
        if (qst == "\"") { if (c == "\"") qst = ""; continue }
        if (c == q || c == "\"") { qst = c; continue }
        if (c == "#" && (o == "" || substr(o, length(o)) ~ /[ \t;]/)) break
        o = o c
      }
      return o
    }
    function prints_path(s,   w) {  # the last command prints $TMP/… or a variable set to that
      if (!match(s, pr)) return 0
      w = substr(s, RSTART, RLENGTH); sub(/^[^"]*"[$][{]?/, "", w); sub(/[^A-Za-z_0-9].*$/, "", w)
      return (w == "TMP" || (w in pv))
    }
    BEGIN {
      n = split(names, N, " "); alt = N[1]; row[N[1]] = 1
      for (i = 2; i <= n; i++) { alt = alt "|" N[i]; row[N[i]] = 1 }
      guard = "fixture(_at| [A-Za-z_][A-Za-z_0-9]*) (" alt ")([ \t;)]|$)"
      call = "([$][(][ \t]*|^[ \t]*|;[ \t]*|then[ \t]+|else[ \t]+|do[ \t]+|&&[ \t]*|[|][|][ \t]*|[{][ \t]+)(" alt ")([ \t;)]|$)"
      heredoc = "<<-?[ \t]*[" q "\"]?[A-Za-z_][A-Za-z_0-9]*"
      pr = "(echo|printf " q "%s(\\\\n)?" q ")[ \t]+\"[$][^\" \t]*\"[ \t]*$"
      cur = ""
    }
    tag != "" { t = $0; sub(/^\t+/, "", t); if (t == tag) tag = ""; next }
    /^[ \t]*#/ { next }
    {
      line = $0; body = $0; ondef = 0
      if (match(line, heredoc)) { tag = substr(line, RSTART, RLENGTH); sub("^<<-?[ \t]*[" q "\"]?", "", tag) }
      if (match(line, /^[A-Za-z_][A-Za-z_0-9]*\(\)/)) {
        d = substr(line, 1, RLENGTH - 2); defined[d] = 1
        if (d ~ /_repo$/ && !(d in row)) print FILENAME ":" FNR ": " d " is a builder by its name and has no row in fixture_builders"
        cur = d; at = FNR; mk = 0; grp = 0; last = ""; qst = ""; split("", pv); ondef = 1
        body = substr(line, RLENGTH + 1); sub(/^[ \t]*[{]/, "", body)
      }
      while (match(line, guard)) {
        m = substr(line, RSTART, RLENGTH); sub(/[ \t;)]$/, "", m); k = split(m, P, " "); asked[P[k]] = 1
        if (cur != "") { mk = 1; if (k == 3) pv[P[2]] = 1 }
        line = substr(line, 1, RSTART - 1) "@" substr(line, RSTART + RLENGTH)
      }
      if (match(line, call)) print FILENAME ":" FNR ": a builder is called outside fixture: " $0
      if (cur == "") next
      ends = ($0 == "}")
      if (!ends) {
        b = bare(body)
        if (ondef && b ~ /[}][ \t]*$/) { ends = 1; sub(/[ \t]*;?[ \t]*[}][ \t]*$/, "", b); sub(/[ \t]*;?[ \t]*[}][ \t]*(#.*)?$/, "", body) }
        t = body
        while (match(t, /[A-Za-z_][A-Za-z_0-9]*="?[$]TMP\//)) { v = substr(t, RSTART, RLENGTH); sub(/=.*$/, "", v); pv[v] = 1; t = substr(t, RSTART + RLENGTH) }
        if (b ~ /(^|[ \t;&|(])(mkdir|git init)[ \t]/) mk = 1
        sub(/^[ \t]+/, "", b); sub(/[ \t]+$/, "", b)
        if (cur in row) {
          if (!grp && substr(b, 1, 1) == "(") grp = 1
          if (grp) {
            if (b ~ /(^|[ \t;&|(])(for|while|until|if|case)[ \t]/ || b ~ /[{][ \t]/) print FILENAME ":" FNR ": " cur " holds a loop, a branch or a group inside a ( ) list, where errexit does not see a failed step: " $0
            if (b ~ /[)][ \t]*([0-9]*>[^ \t]*[ \t]*)*$/) grp = 0
          } else {
            t = b; k = gsub(/&&|[|][|]/, "", t)
            if (k > 1 || (k == 1 && substr(b, 1, 2) != "[ " && b !~ /[|][|] true$/)) print FILENAME ":" FNR ": " cur " chains commands outside a ( ) list, where errexit does not see a failed step: " $0
          }
        }
        if (b != "") last = body
      }
      if (ends) {
        if (!(cur in row) && cur !~ /^fx_/ && mk && prints_path(last)) print FILENAME ":" at ": " cur " makes a directory and prints where, and has no row in fixture_builders"
        cur = ""
      }
    }
    END {
      for (i = 1; i <= n; i++) {
        if (!(N[i] in defined)) print "fixture_builders names " N[i] ", which these files do not define"
        if (!(N[i] in asked)) print "fixture_builders names " N[i] ", which these files never ask fixture for"
      }
    }' "$@"
}

# fx_try <tag> <commands> — the commands in a subshell of the suite, with a stop mark of its own so
# that a stop there is not this run's. Prints the status, and +on when a command after them still
# ran; stdout is in $TMP/fx-<tag>.out and stderr in $TMP/fx-<tag>.err.
fx_try() {
  rm -f "$TMP/fx-$1.stop" "$TMP/fx-$1.on"
  ( FIXTURE_STOP="$TMP/fx-$1.stop"; eval "$2"; echo on > "$TMP/fx-$1.on" ) >"$TMP/fx-$1.out" 2>"$TMP/fx-$1.err"
  _fxt=$?
  if [ -e "$TMP/fx-$1.on" ]; then echo "$_fxt+on"; else echo "$_fxt"; fi
}
# fx_said <tag> <builder> <reason, a grep pattern> — "1" when the stop's line was printed once, for
# that builder and that reason, and no other stop's line with it.
fx_said() {
  [ "$(grep -c '^test-gates: fixture builder ' "$TMP/fx-$1.err")" = 1 ] || { echo "lines: $(cat "$TMP/fx-$1.err")"; return 0; }
  grep -c "^test-gates: fixture builder $2 failed: $3" "$TMP/fx-$1.err"
}

# 483. #381 AC1 — a builder that is not defined when a case asks for it stops the shell that asked,
#      before its next command, with one line naming the builder; and when that shell is a `$(…)`
#      of the suite, the suite stops before it reports another result or asks for another fixture.
fx_good() { mkdir -p "$TMP/fx-good"; echo "$TMP/fx-good"; }
bad=""
out=$(fx_try 483a 'fixture fx_r fx_absent x')
[ "$out" = 1 ] || bad="$bad[asked-in-the-shell=$out] "
[ "$(fx_said 483a fx_absent 'status 127')" = 1 ] || bad="$bad[line=$(cat "$TMP/fx-483a.err")] "
[ -s "$TMP/fx-483a.stop" ] || bad="$bad[no-mark] "
out=$(fx_try 483b 'fx_x=$(fixture fx_r fx_absent x; echo "$fx_r"); echo after; report fx-483-must-not-print ok')
[ "$out" = 1 ] || bad="$bad[asked-in-a-substitution=$out] "
[ "$(cat "$TMP/fx-483b.out")" = after ] || bad="$bad[reported-after-a-stop=$(cat "$TMP/fx-483b.out")] "
[ "$(fx_said 483b fx_absent 'status 127')" = 1 ] || bad="$bad[substitution-line=$(cat "$TMP/fx-483b.err")] "
out=$(fx_try 483c 'fx_x=$(fixture fx_r fx_absent x; echo "$fx_r"); fixture fx_r fx_good; echo "$fx_r"')
[ "$out" = 1 ] || bad="$bad[asked-again-after-a-stop=$out] "
[ ! -s "$TMP/fx-483c.out" ] || bad="$bad[built-after-a-stop=$(cat "$TMP/fx-483c.out")] "
[ -z "$bad" ] && report "fixture: a builder that is not defined stops the suite, and names it" ok \
  || report "fixture: a builder that is not defined stops the suite, and names it" no "$bad"

# 484. #381 AC2, AC4 — a builder that ends non-zero stops the suite: by its own status, by an unbound
#      variable under `set -u`, by a step that fails in the middle of its setup, and from inside
#      another builder, where the line is printed once.
fx_ends_3() { mkdir -p "$TMP/fx-484"; echo "$TMP/fx-484"; return 3; }
fx_unbound() { echo "$TMP/fx-484$fx_never_set_381"; }
fx_outer() { fixture fxo_in fx_ends_3; echo "$fxo_in"; }
fx_half() { mkdir -p "$TMP/fx-484-half"; false; echo "$TMP/fx-484-half"; }
bad=""
out=$(fx_try 484a 'fixture fx_r fx_ends_3')
[ "$out" = 1 ] || bad="$bad[status=$out] "
[ "$(fx_said 484a fx_ends_3 'status 3')" = 1 ] || bad="$bad[status-line=$(cat "$TMP/fx-484a.err")] "
out=$(fx_try 484b 'fixture fx_r fx_unbound')
[ "$out" = 1 ] || bad="$bad[unbound=$out] "
[ "$(grep -c '^test-gates: fixture builder fx_unbound failed: status [1-9]' "$TMP/fx-484b.err")" = 1 ] || bad="$bad[unbound-line=$(cat "$TMP/fx-484b.err")] "
out=$(fx_try 484d 'fixture fx_r fx_half')
[ "$out" = 1 ] || bad="$bad[half-built=$out] "
[ "$(fx_said 484d fx_half 'status 1')" = 1 ] || bad="$bad[half-built-line=$(cat "$TMP/fx-484d.err")] "
out=$(fx_try 484c 'fixture fx_r fx_outer')
[ "$out" = 1 ] || bad="$bad[nested=$out] "
[ "$(fx_said 484c fx_ends_3 'status 3')" = 1 ] || bad="$bad[nested-line=$(cat "$TMP/fx-484c.err")] "
[ -z "$bad" ] && report "fixture: a builder that ends non-zero stops the suite, once, from any depth" ok \
  || report "fixture: a builder that ends non-zero stops the suite, once, from any depth" no "$bad"

# 485. #381 AC3 — a builder that ends 0 without an existing directory under $TMP to show stops the
#      suite; one that has a directory is assigned and the case carries on. The same for a builder
#      that is told where to build, which also stops on a step that fails in the middle of its setup
#      (AC4), and for a name `fixture` cannot assign to.
fx_says_nothing() { :; }
fx_says_root() { echo "$ROOT"; }
fx_says_missing() { echo "$TMP/fx-485-never-made"; }
fx_says_file() { echo x > "$TMP/fx-485-file"; echo "$TMP/fx-485-file"; }
fx_at_fails() { return 4; }
fx_at_idle() { :; }
fx_at_good() { mkdir -p "$1"; }
fx_at_half() { mkdir -p "$1"; false; echo late > "$1/late"; }
bad=""
for fx_b in fx_says_nothing fx_says_root; do
  out=$(fx_try 485a "fixture fx_r $fx_b")
  [ "$out" = 1 ] || bad="$bad[$fx_b=$out] "
  [ "$(fx_said 485a "$fx_b" 'it gave back .*, which is not under')" = 1 ] || bad="$bad[$fx_b-line=$(cat "$TMP/fx-485a.err")] "
done
for fx_b in fx_says_missing fx_says_file; do
  out=$(fx_try 485b "fixture fx_r $fx_b")
  [ "$out" = 1 ] || bad="$bad[$fx_b=$out] "
  [ "$(fx_said 485b "$fx_b" 'it gave back .*, which is not a directory')" = 1 ] || bad="$bad[$fx_b-line=$(cat "$TMP/fx-485b.err")] "
done
out=$(fx_try 485c 'fixture fx_r fx_good; echo "$fx_r"')
[ "$out" = "0+on" ] || bad="$bad[good=$out] "
[ "$(cat "$TMP/fx-485c.out")" = "$TMP/fx-good" ] || bad="$bad[good-assigned=$(cat "$TMP/fx-485c.out")] "
[ ! -s "$TMP/fx-485c.err" ] || bad="$bad[good-said=$(cat "$TMP/fx-485c.err")] "
out=$(fx_try 485d 'fixture "fx r" fx_good')
[ "$out" = 1 ] || bad="$bad[bad-name=$out] "
[ "$(fx_said 485d fx_good '.fx r. is not a variable name')" = 1 ] || bad="$bad[bad-name-line=$(cat "$TMP/fx-485d.err")] "
out=$(fx_try 485e 'fixture_at fx_at_fails "$TMP/fx-485-at-fails"')
[ "$out" = 1 ] || bad="$bad[at-fails=$out] "
[ "$(fx_said 485e fx_at_fails 'status 4')" = 1 ] || bad="$bad[at-fails-line=$(cat "$TMP/fx-485e.err")] "
out=$(fx_try 485f 'fixture_at fx_at_idle "$TMP/fx-485-at-idle"')
[ "$out" = 1 ] || bad="$bad[at-idle=$out] "
[ "$(fx_said 485f fx_at_idle 'it left .*, which is not a directory')" = 1 ] || bad="$bad[at-idle-line=$(cat "$TMP/fx-485f.err")] "
out=$(fx_try 485g 'fixture_at fx_at_good "$ROOT/fx-485-outside"')
[ "$out" = 1 ] || bad="$bad[at-outside=$out] "
[ ! -e "$ROOT/fx-485-outside" ] || { bad="$bad[at-outside-built] "; rmdir "$ROOT/fx-485-outside"; }
out=$(fx_try 485i 'fixture_at fx_at_half "$TMP/fx-485-at-half"')
[ "$out" = 1 ] || bad="$bad[at-half-built=$out] "
[ "$(fx_said 485i fx_at_half 'status 1')" = 1 ] || bad="$bad[at-half-built-line=$(cat "$TMP/fx-485i.err")] "
out=$(fx_try 485h 'fixture_at fx_at_good "$TMP/fx-485-at-good"')
[ "$out" = "0+on" ] || bad="$bad[at-good=$out] "
[ -z "$bad" ] && report "fixture: a case gets an existing directory under \$TMP, or the suite stops" ok \
  || report "fixture: a case gets an existing directory under \$TMP, or the suite stops" no "$bad"

# 486. #381 AC6 — no builder is called outside `fixture` in the suite's own text, none is without a
#      row, and none holds a list errexit does not see into; and the check that says so finds each
#      such call, builder and list, passes the forms beside them, and fails a text with no builder.
bad=""
out=$( IFS='
'; set -f; fixture_lint $SUITE_FILES )
[ -z "$out" ] || bad="$bad[the-suite: $out] "
fx_o='$''('; fx_h='<''<'   # spelled apart, so that this case's own text holds neither a call nor a heredoc
printf '%s\n' "r=${fx_o}make_repo a 0)" '  uw_repo b' 'new_kind_repo() { :; }' 'fixture r make_repo c 0' \
  "# r=${fx_o}make_repo d 0)" "cat ${fx_h}EOF" "r=${fx_o}make_repo e 0)" 'EOF' "if x; then r=${fx_o}leak_repo f); fi" > "$TMP/fx-486.sh"
# Lines 10 to 21, a row's builder and its lists; 22 to 32, functions with no row.
printf '%s\n' 'uw_repo() {' '  r="$TMP/$1"; mkdir -p "$r/a" && cp x "$r/a/"' '  [ -n "$2" ] && echo y >> "$r/f"' \
  '  ( cd "$r" && git init -q -b main ) >/dev/null 2>&1' '  ( cd "$r" && for f in a b; do cp "$f" x; done )' \
  '  mkdir -p "$r/b" 2>/dev/null || true' '  echo "a && b" > "$r/g"  # a note, not a list: a && b' \
  '  echo "say \"a && b\" twice" > "$r/h"' '  printf "%s\n" "one line' '  && another" > "$r/i"' '  echo "$r"' '}' \
  'other_kind() {' '  d="$TMP/o-$1"; mkdir -p "$d"' "  printf '%s' \"\$d\"" '}' \
  'says_status() { mkdir -p "$TMP/s"; out=0; echo "$out"; }' 'one_line_kind() { mkdir -p "$TMP/k"; echo "$TMP/k"; }' \
  'fx_double() { mkdir -p "$TMP/x"; echo "$TMP/x"; }' 'asks_kind() {' '  fixture ak make_repo g 0' '  echo "$ak"' '}' >> "$TMP/fx-486.sh"
out=$(fixture_lint "$TMP/fx-486.sh")
for fx_n in '1: ' '2: ' '3: ' '9: ' '11: uw_repo chains' '14: uw_repo holds a loop' '22: other_kind makes a directory' \
    '27: one_line_kind makes a directory' '29: asks_kind makes a directory'; do
  case "$out" in *"fx-486.sh:$fx_n"*) ;; *) bad="$bad[line-$fx_n-not-found] " ;; esac
done
for fx_n in 4 5 7 10 12 13 15 16 17 18 19 20 21 23 24 25 26 28 30 31 32; do
  case "$out" in *"fx-486.sh:$fx_n: "*) bad="$bad[line-$fx_n-found] " ;; esac
done
case "$out" in *"names make_repo, which these files do not define"*) ;; *) bad="$bad[undefined-row-not-found] " ;; esac
case "$out" in *"names uw_repo, which these files never ask fixture for"*) ;; *) bad="$bad[unasked-row-not-found] " ;; esac
case "$out" in *"names make_repo, which these files never ask fixture for"*) bad="$bad[asked-row-found] " ;; esac
[ -z "$bad" ] && report "fixture: no builder is called outside it, and the check that says so can fail" ok \
  || report "fixture: no builder is called outside it, and the check that says so can fail" no "$bad"

# 487. #381 AC4 — every builder ends non-zero when a step of its setup fails, so the suite stops:
#      under a $TMP nothing can be created in, and, for each that runs git, under a git that fails.
#      Each row also builds when nothing is wrong, and a row that says it runs no git builds under
#      the failing one. The line names the builder that failed, which for a builder made of another
#      is the inner one.
mkdir -p "$TMP/fx-487-bin"; printf '#!/bin/sh\nexit 1\n' > "$TMP/fx-487-bin/git"; chmod +x "$TMP/fx-487-bin/git"
echo x > "$TMP/fx-487-file"
fixture_builders > "$TMP/fx-487-rows"
bad=""; fx_rows=0
while IFS= read -r fx_row <&3; do
  fx_rows=$((fx_rows + 1))
  fx_kind=${fx_row%% *}; fx_row=${fx_row#* }; fx_git=${fx_row%% *}; fx_row=${fx_row#* }; fx_b=${fx_row%% *}
  if [ "$fx_kind" = at ]; then fx_ask="fixture_at $fx_row"; else fx_ask="fixture fx_r $fx_row"; fi
  out=$(fx_try 487 "$fx_ask")
  [ "$out" = "0+on" ] || bad="$bad[$fx_b-builds=$out: $(tail -n 2 "$TMP/fx-487.err")] "
  out=$(fx_try 487 "TMP=\"\$TMP/fx-487-file/x\"; $fx_ask")
  [ "$out" = 1 ] || bad="$bad[$fx_b-no-tmp=$out] "
  [ "$(fx_said 487 '[a-z_0-9]*' 'status [1-9]')" = 1 ] || bad="$bad[$fx_b-no-tmp-line=$(grep '^test-gates: ' "$TMP/fx-487.err")] "
  fx_ask=$(printf '%s\n' "$fx_ask" | sed 's/fxb-/fxg-/')
  out=$(fx_try 487 "PATH=\"\$TMP/fx-487-bin:\$PATH\"; $fx_ask")
  if [ "$fx_git" = git ]; then
    [ "$out" = 1 ] || bad="$bad[$fx_b-no-git=$out] "
    [ "$(fx_said 487 '[a-z_0-9]*' 'status [1-9]')" = 1 ] || bad="$bad[$fx_b-no-git-line=$(grep '^test-gates: ' "$TMP/fx-487.err")] "
  else
    [ "$out" = "0+on" ] || bad="$bad[$fx_b-runs-git-after-all=$out] "
  fi
done 3< "$TMP/fx-487-rows"
[ "$fx_rows" -gt 0 ] || bad="$bad[no-rows] "
[ -z "$bad" ] && report "fixture: every builder ends non-zero when a step of its setup fails" ok \
  || report "fixture: every builder ends non-zero when a step of its setup fails" no "$bad"

# 488. #381 AC5 — the suite stands in a directory of its own under $TMP, and is still there after
#      the last case, so a command given an empty path runs there and not in the checkout.
bad=""
[ "$(pwd)" = "$TMP/.suite-cwd" ] || bad="$bad[stands-in=$(pwd)] "
fx_e=""
[ "$(cd "$fx_e" && pwd)" = "$TMP/.suite-cwd" ] || bad="$bad[an-empty-path-is=$(cd "$fx_e" && pwd)] "
[ "$(cd "$fx_e" && git rev-parse --show-toplevel 2>/dev/null)" != "$ROOT" ] || bad="$bad[an-empty-path-is-the-checkout] "
[ -z "$bad" ] && report "fixture: the suite stands under \$TMP, so an empty path is not the checkout" ok \
  || report "fixture: the suite stands under \$TMP, so an empty path is not the checkout" no "$bad"

suite_file_ran fixtures
