# --- hooks/plugin-gate.sh: the gates as the plugin runs them (#256) ---------------------
#
# On Claude Code the gates ship from the plugin: .claude-plugin/hooks.json runs
# `sh "${CLAUDE_PLUGIN_ROOT}/hooks/plugin-gate.sh" <gate>` on Stop and SessionStart, and the
# wrapper decides whether the gate runs at all. Three answers, and the cases below pin each:
# silent when the project has no .steering/ (a user-scope install in a project that does not
# use the harness); stand down when the project's own settings run a copy of the same gate
# under the same event (V2: the harness runs both otherwise); otherwise exec the gate beside
# the wrapper, with the project as cwd. A gate missing from the plugin blocks: a broken install
# is loud, not silent. The fixture's validator proves the cwd — `test -f src.txt` passes only
# from the project root — and proves the gate ran, by exiting 1 so the gate blocks.
pg_repo() { # pg_repo <name> — prints the fixture root; plugin/ and project/ beneath it
  _p="$TMP/$1"; mkdir -p "$_p/plugin/hooks" "$_p/project/.steering" "$_p/project/.claude"
  for f in gate-lib.sh quality-gate.sh review-gate.sh steering-digest.sh plugin-gate.sh; do
    [ -f "$ROOT/hooks/$f" ] && cp "$ROOT/hooks/$f" "$_p/plugin/hooks/"
  done
  harness_stubs "$_p/plugin/hooks"
  printf -- '- Validators: sh -c "test -f src.txt && echo RAN >&2; exit 1"\n- Source globs: *.txt\n- Reviewer: test-reviewer\n' > "$_p/project/.steering/tech.md"
  ( cd "$_p/project" && git init -q -b main && git config user.email t@t && git config user.name t \
    && echo one > src.txt && git add -A && git commit -qm init && echo more >> src.txt ) >/dev/null 2>&1
  echo "$_p"
}
run_pg() { # run_pg <fixture root> <gate> [<dir below project/>] — runs the wrapper as hooks.json
  # does, launched from the project or the directory below it, with CLAUDE_PROJECT_DIR naming the
  # launch directory: Claude Code set it so, and ran every hook there, for the plugin's hook and the
  # project's alike in every measured launch (docs/verified.md, #262).
  _pgd="$1/project${3:+/$3}"
  ( cd "$_pgd" && CLAUDE_PROJECT_DIR="$_pgd" CLAUDE_PLUGIN_ROOT="$1/plugin" sh "$1/plugin/hooks/plugin-gate.sh" "$2" >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
}
run_pg_bare() { # run_pg_bare <fixture root> <gate> — run_pg outside Claude Code: no CLAUDE_PROJECT_DIR
  ( cd "$1/project" && CLAUDE_PLUGIN_ROOT="$1/plugin" sh "$1/plugin/hooks/plugin-gate.sh" "$2" >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
}

# 205. #256 AC1, AC7 — the plain case. A project with .steering/ and no settings entry: the
#      wrapper execs the quality gate, which runs the validator from the project root, finds it
#      failing, and blocks on both channels. RAN on stderr is the cwd proof.
fixture p pg_repo pg-plain; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$(cat "$TMP/pgout")" in *'"decision":"continue"'*) c2=ok ;; *) c2=no ;; esac
case "$(cat "$TMP/pgerr")" in *RAN*) c3=ok ;; *) c3=no ;; esac
[ "$c1$c2$c3" = "okokok" ] && report "plugin-gate runs the quality gate from the plugin with the project as cwd, and it blocks" ok \
  || report "plugin-gate runs the quality gate from the plugin with the project as cwd, and it blocks" no "exit=$c1 json=$c2 ran=$c3 ($out; $(head -c 200 "$TMP/pgerr"))"

# 398. #302 AC5 — plugin-gate.sh exports GATE_SDD_HARNESS=claude-code before it runs a gate, so a
#      Claude Code session that inherited an Antigravity variable still blocks with exit 2. Every
#      Claude Code project gets this by plugin update. On main the gate exits 0, which Claude Code
#      reads as a pass.
fixture p pg_repo pg-marker
out=$( ANTIGRAVITY_CONVERSATION_ID=inherited; export ANTIGRAVITY_CONVERSATION_ID; run_pg "$p" quality-gate.sh )
case "$out" in *"exit=2"*) c1=ok ;; *) c1=no ;; esac
case "$(cat "$TMP/pgerr")" in *RAN*) c2=ok ;; *) c2=no ;; esac
[ "$c1$c2" = okok ] && report "plugin-gate blocks with exit 2 under an inherited Antigravity variable" ok \
  || report "plugin-gate blocks with exit 2 under an inherited Antigravity variable" no "exit=$c1 ran=$c2 ($out)"

# 401. #302 — the stand-down still reads a settings entry that carries the marker. This repository's
#      own .claude/settings.json runs its gates as `GATE_SDD_HARNESS=claude-code sh hooks/<gate>`, and
#      the plugin's wrapper must still find the gate on that line and stand down, silent, or every
#      gate here would run twice.
fixture p pg_repo pg-sd-marker; mkdir -p "$p/project/hooks"; cp "$ROOT/hooks/quality-gate.sh" "$ROOT/hooks/gate-lib.sh" "$p/project/hooks/"; harness_stubs "$p/project/hooks"
printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"[ -f hooks/quality-gate.sh ] || exit 0; GATE_SDD_HARNESS=claude-code sh hooks/quality-gate.sh"}]}]}}' > "$p/project/.claude/settings.json"
out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) c1=ok ;; *) c1=no ;; esac
[ -s "$TMP/pgout" ] || [ -s "$TMP/pgerr" ] && c1=no
[ "$c1" = ok ] && report "plugin-gate stands down on a settings entry that runs the gate under the harness marker" ok \
  || report "plugin-gate stands down on a settings entry that runs the gate under the harness marker" no "$out $(head -c 200 "$TMP/pgerr")"

# 206. #256 AC2 — no .steering/, no sound. All three gates, because the digest would otherwise
#      print "## Repo facts" into every session of every project on the machine.
fixture p pg_repo pg-nosteer; rm -rf "$p/project/.steering"; all=ok
for g in quality-gate.sh review-gate.sh steering-digest.sh; do
  out=$(run_pg "$p" "$g")
  case "$out" in *"exit=0"*) ;; *) all="no($g:$out)" ;; esac
  [ -s "$TMP/pgout" ] && all="no($g: stdout $(head -c 80 "$TMP/pgout"))"
  [ -s "$TMP/pgerr" ] && all="no($g: stderr $(head -c 80 "$TMP/pgerr"))"
done
[ "$all" = ok ] && report "plugin-gate is silent in a project without .steering/" ok \
  || report "plugin-gate is silent in a project without .steering/" no "$all"

# 207. #256 AC3 — stand-down, and what is NOT evidence. Four settings shapes, one fixture each:
#      (a) .claude/settings.json runs quality-gate.sh under "Stop" — stand down, silent;
#      (b) .claude/settings.local.json does — the same;
#      (c) the copied file is on disk and no settings name it — the plugin's gate runs, because
#          a file alone is not evidence it runs (backlog row 1, under `- Owns:`);
#      (d) the settings name quality-gate.sh under "PostToolUse" only — runs, the event is wrong.
#      (e) the settings name review-gate.sh under "Stop" — the quality gate still runs: the
#          stand-down is per gate, not per event.
sd='{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh .claude/hooks/quality-gate.sh"}]}]}}'
with_copy() { mkdir -p "$1/project/.claude/hooks"; cp "$ROOT/hooks/quality-gate.sh" "$ROOT/hooks/gate-lib.sh" "$1/project/.claude/hooks/"; harness_stubs "$1/project/.claude/hooks"; }
fixture p pg_repo pg-sd-a; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) a=ok ;; *) a="no($out)" ;; esac; [ -s "$TMP/pgerr" ] && a="no(stderr)"
fixture p pg_repo pg-sd-b; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.local.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) b=ok ;; *) b="no($out)" ;; esac; [ -s "$TMP/pgerr" ] && b="no(stderr)"
fixture p pg_repo pg-sd-c; mkdir -p "$p/project/.claude/hooks"; cp "$ROOT/hooks/quality-gate.sh" "$ROOT/hooks/gate-lib.sh" "$p/project/.claude/hooks/"; harness_stubs "$p/project/.claude/hooks"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) c=ok ;; *) c="no($out)" ;; esac
fixture p pg_repo pg-sd-d; printf '%s\n' '{"hooks":{"PostToolUse":[{"matcher":"Write","hooks":[{"type":"command","command":"sh .claude/hooks/quality-gate.sh"}]}]}}' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) d=ok ;; *) d="no($out)" ;; esac
fixture p pg_repo pg-sd-e; printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh .claude/hooks/review-gate.sh"}]}]}}' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) e=ok ;; *) e="no($out)" ;; esac
#      (f) the gate's name NOT on a command line, and "Stop" belonging to another hook. Claude
#          Code writes `"permissions": {"allow": ["Bash(sh .claude/hooks/quality-gate.sh:*)"]}`
#          into settings.local.json when a by-hand run is approved with "don't ask again", and a
#          Stop entry for a notification is the documented example. Two whole-file greps joined
#          by nothing read that as the gate running under Stop. Review round 1's HIGH.
fixture p pg_repo pg-sd-f; printf '%s\n' '{"permissions":{"allow":["Bash(sh .claude/hooks/quality-gate.sh:*)"]},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"osascript -e \"display notification\""}]}]}}' > "$p/project/.claude/settings.local.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) f=ok ;; *) f="no($out)" ;; esac
#      (g) the entry every pre-0.23.0 project carries, with its copy gone: `[ -f
#          .claude/hooks/quality-gate.sh ] || exit 0; sh .claude/hooks/quality-gate.sh` exits
#          0 by its own guard, so an interrupted migration — scripts deleted, entries not yet —
#          had the project's entry silent and the plugin's wrapper standing down on it. Nothing
#          ran. The entry is evidence only together with the file it names. Review round 2.
#          Fixtures (a) and (b) therefore carry the copy on disk, as a migrated-in-place
#          project does; (g) is (a) without it.
fixture p pg_repo pg-sd-g; printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"[ -f .claude/hooks/quality-gate.sh ] || exit 0; sh .claude/hooks/quality-gate.sh"}]}]}}' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) g=ok ;; *) g="no($out)" ;; esac
#      (h) a file whose name ENDS in the gate's name without being it. A project's own
#          `code-review-gate.sh`, on disk and run under Stop, is not a copy of review-gate.sh,
#          and the review gate runs: `{}` on stdout, where a stand-down prints nothing. #256
#          round 3's MEDIUM, #262 AC4.
fixture p pg_repo pg-sd-h; mkdir -p "$p/project/.claude/hooks"; printf 'exit 0\n' > "$p/project/.claude/hooks/code-review-gate.sh"
printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh .claude/hooks/code-review-gate.sh"}]}]}}' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" review-gate.sh)
case "$(cat "$TMP/pgout")" in *'{}'*) h=ok ;; *) h="no($out, stood down)" ;; esac
#      (i) a word holding a glob character is tested as written. Inside the entry's quotes
#          `.claude/hook?/quality-gate.sh` names no file, so the entry runs nothing; split
#          unquoted with expansion on, the wrapper matched it to the real copy and stood
#          down. The wrapper's own split, which case 204's matcher does not reach (#256
#          round 4), #262 AC5.
fixture p pg_repo pg-sd-i; with_copy "$p"
printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh \".claude/hook?/quality-gate.sh\""}]}]}}' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) i=ok ;; *) i="no($out)" ;; esac
#      (j) the entry names the copy by its absolute path — stand down: the path is tested as
#          written, not under the start directory. No other case reaches that branch (#262,
#          review round 1).
#      (k) the entry single-quotes the relative path — stand down: the quote is not part of
#          the path (#262, review round 1).
fixture p pg_repo pg-sd-j; with_copy "$p"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh %s/project/.claude/hooks/quality-gate.sh"}]}]}}\n' "$p" > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) j=ok ;; *) j="no($out)" ;; esac; [ -s "$TMP/pgout" ] && j="no(printed)"
fixture p pg_repo pg-sd-k; with_copy "$p"
printf '%s\n' "{\"hooks\":{\"Stop\":[{\"hooks\":[{\"type\":\"command\",\"command\":\"sh '.claude/hooks/quality-gate.sh'\"}]}]}}" > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) k=ok ;; *) k="no($out)" ;; esac; [ -s "$TMP/pgout" ] && k="no(printed)"
[ "$a$b$c$d$e$f$g$h$i$j$k" = "okokokokokokokokokokok" ] && report "plugin-gate stands down on a settings entry for the same gate and event, and on nothing less" ok \
  || report "plugin-gate stands down on a settings entry for the same gate and event, and on nothing less" no "settings=$a local=$b file-alone=$c other-event=$d other-gate=$e permission-plus-other-stop=$f entry-without-file=$g name-suffix=$h glob-word=$i absolute=$j single-quoted=$k"

# 208. #256 AC3 — the digest's event is SessionStart, not Stop. Named under SessionStart it
#      stands down; named under Stop, where no digest runs, it prints the digest.
fixture p pg_repo pg-dg-a; mkdir -p "$p/project/.claude/hooks"; cp "$ROOT/hooks/steering-digest.sh" "$ROOT/hooks/gate-lib.sh" "$p/project/.claude/hooks/"
printf '%s\n' '{"hooks":{"SessionStart":[{"matcher":"startup","hooks":[{"type":"command","command":"sh .claude/hooks/steering-digest.sh"}]}]}}' > "$p/project/.claude/settings.json"
out=$(run_pg "$p" steering-digest.sh); case "$out" in *"exit=0"*) a=ok ;; *) a="no($out)" ;; esac; [ -s "$TMP/pgout" ] && a="no(printed)"
fixture p pg_repo pg-dg-b; printf '%s\n' '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh .claude/hooks/steering-digest.sh"}]}]}}' > "$p/project/.claude/settings.json"
out=$(run_pg "$p" steering-digest.sh); case "$(cat "$TMP/pgout")" in *"Repo facts"*) b=ok ;; *) b="no($out: $(head -c 80 "$TMP/pgout"))" ;; esac
[ "$a$b" = "okok" ] && report "plugin-gate pairs the digest with SessionStart" ok \
  || report "plugin-gate pairs the digest with SessionStart" no "session-start=$a stop=$b"

# 209. #256 — a broken install is loud. A gate the wrapper cannot find beside itself, and a name
#      the wrapper does not run, both block with a remedy rather than exiting 0 or 127.
fixture p pg_repo pg-missing; rm -f "$p/plugin/hooks/review-gate.sh"; out=$(run_pg "$p" review-gate.sh)
case "$out" in *"exit=2"*) a=ok ;; *) a="no($out)" ;; esac
case "$(cat "$TMP/pgout")" in *'"decision":"continue"'*) a2=ok ;; *) a2=no ;; esac
case "$(cat "$TMP/pgerr")" in *"install"*) a3=ok ;; *) a3=no ;; esac
fixture p pg_repo pg-badname; out=$(run_pg "$p" ../../etc/passwd)
case "$out" in *"exit=2"*) b=ok ;; *) b="no($out)" ;; esac
out=$(run_pg "$p" ""); case "$out" in *"exit=2"*) b2=ok ;; *) b2="no($out)" ;; esac
[ "$a$a2$a3$b$b2" = "okokokokok" ] && report "plugin-gate blocks on a gate it cannot find or does not run" ok \
  || report "plugin-gate blocks on a gate it cannot find or does not run" no "missing=$a json=$a2 remedy=$a3 path=$b empty=$b2"

# 221. #262 AC1–AC3 — an entry that names the copy through $CLAUDE_PROJECT_DIR, the form Claude
#      Code's hooks documentation asks for, each placeholder in double quotes. The plugin's hook
#      and the project's see one value of it (docs/verified.md), so the wrapper resolves the
#      three spellings — quoted around the variable, around the whole path, or not at all — to
#      that value, and stands down only with the copy there. Until #262 a JSON-escaped quote
#      ended the word, leaving `/.claude/hooks/quality-gate.sh` at the filesystem root, and a
#      word that kept the variable was tested under its own name: both gate sets ran.
#      (a) each spelling, the copy on disk — stand down, silent;
#      (b) the same spellings, no copy — the gate runs: the entry and the file are the evidence;
#      (c) a project path holding a space: quoted, stand down; unquoted, the entry's own shell
#          splits the path and runs nothing, so the gate runs;
#      (d) another variable naming the same directory — runs: only CLAUDE_PROJECT_DIR is read;
#      (e) CLAUDE_PROJECT_DIR unset — runs: the wrapper does not guess the entry's value;
#      (f) the digest's SessionStart entry in the documented spelling — stands down.
#      (g) the variable single-quoted, or its `$` escaped — the entry's shell does not expand
#          it and runs nothing, so the gate runs. The extraction stopped at the quote and read
#          the word as unquoted, and the wrapper stood down with no gate running (#262, review
#          round 1).
pd_spellings='sh \"${CLAUDE_PROJECT_DIR:-.}\"/.claude/hooks/quality-gate.sh
\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh
sh \"$CLAUDE_PROJECT_DIR/.claude/hooks/quality-gate.sh\"
sh \"${CLAUDE_PROJECT_DIR}\"/.claude/hooks/quality-gate.sh
sh ${CLAUDE_PROJECT_DIR}/.claude/hooks/quality-gate.sh
[ -f \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh ] || exit 0; sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh'
on_event() { # on_event <event> <command, JSON-escaped> — a settings file that runs it under the event
  printf '{"hooks":{"%s":[{"hooks":[{"type":"command","command":"%s"}]}]}}\n' "$1" "$2"
}
each_spelling() { # each_spelling <fixture root> <exit=N> — prints each spelling whose run differs
  printf '%s\n' "$pd_spellings" | while IFS= read -r _s; do
    on_event Stop "$_s" > "$1/project/.claude/settings.json"; _o=$(run_pg "$1" quality-gate.sh)
    case "$_o" in *"$2"*) ;; *) printf '[%s: %s] ' "$_s" "$_o"; continue ;; esac
    [ "$2" = exit=0 ] && [ -s "$TMP/pgout" ] && printf '[%s: printed] ' "$_s"
  done
}
fixture p pg_repo pg-pd-a; with_copy "$p"; a=$(each_spelling "$p" exit=0); [ -z "$a" ] && a=ok || a="no($a)"
fixture p pg_repo pg-pd-b; b=$(each_spelling "$p" exit=2); [ -z "$b" ] && b=ok || b="no($b)"
fixture p pg_repo "pg pd space"; with_copy "$p"
on_event Stop 'sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=0"*) c=ok ;; *) c="no(quoted: $out)" ;; esac; [ -s "$TMP/pgout" ] && c="no(quoted: printed)"
on_event Stop 'sh $CLAUDE_PROJECT_DIR/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
case "$out" in *"exit=2"*) ;; *) c="no(unquoted: $out)" ;; esac
fixture p pg_repo pg-pd-d; with_copy "$p"
on_event Stop 'sh \"$OTHER_DIR\"/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.json"
OTHER_DIR="$p/project"; export OTHER_DIR; out=$(run_pg "$p" quality-gate.sh); unset OTHER_DIR
case "$out" in *"exit=2"*) d=ok ;; *) d="no($out)" ;; esac
fixture p pg_repo pg-pd-e; with_copy "$p"
on_event Stop 'sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.json"; out=$(run_pg_bare "$p" quality-gate.sh)
case "$out" in *"exit=2"*) e=ok ;; *) e="no($out)" ;; esac
fixture p pg_repo pg-pd-f; mkdir -p "$p/project/.claude/hooks"; cp "$ROOT/hooks/steering-digest.sh" "$ROOT/hooks/gate-lib.sh" "$p/project/.claude/hooks/"
on_event SessionStart 'sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/steering-digest.sh' > "$p/project/.claude/settings.json"; out=$(run_pg "$p" steering-digest.sh)
case "$out" in *"exit=0"*) f=ok ;; *) f="no($out)" ;; esac; [ -s "$TMP/pgout" ] && f="no(printed the digest)"
fixture p pg_repo pg-pd-g; with_copy "$p"; g=
for _s in "sh '\$CLAUDE_PROJECT_DIR/.claude/hooks/quality-gate.sh'" 'sh \\$CLAUDE_PROJECT_DIR/.claude/hooks/quality-gate.sh'; do
  on_event Stop "$_s" > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh)
  case "$out" in *"exit=2"*) ;; *) g="$g[$_s: $out] " ;; esac
done
[ -z "$g" ] && g=ok || g="no($g)"
[ "$a$b$c$d$e$f$g" = "okokokokokokok" ] && report "plugin-gate stands down on an entry that names the copy through \$CLAUDE_PROJECT_DIR, and on nothing less" ok \
  || report "plugin-gate stands down on an entry that names the copy through \$CLAUDE_PROJECT_DIR, and on nothing less" no "with-copy=$a no-copy=$b space=$c other-variable=$d unset=$e digest=$f unexpanded=$g"

# 222. #262 AC10 — a session launched below the git root. Claude Code then reads the launch
#      directory's .claude/settings.json and settings.local.json and the root's
#      settings.local.json, NOT the root's settings.json, and runs every hook with the launch
#      directory as cwd and as CLAUDE_PROJECT_DIR (docs/verified.md). Until #262 the wrapper read
#      the root's two files and resolved a relative path from the root, so it stood down on a
#      root entry that never ran — and with the plugin enabled at user scope, nothing ran.
#      Launched from project/sub:
#      (a) the root's settings.json runs the root's copy — not read by this launch: the gate runs;
#      (b) the root's settings.local.json names `\"$CLAUDE_PROJECT_DIR\"/…` and the copy is under
#          sub/ — read, and resolved there: stand down;
#      (c) the same entry, the copy only at the root — the entry finds nothing: runs;
#      (d) a relative entry in the root's settings.local.json, the copy only at the root — the
#          entry's shell resolves it from sub/ and finds nothing: runs;
#      (e) sub/'s own settings.json runs sub/'s copy — stand down;
#      (f) outside Claude Code, CLAUDE_PROJECT_DIR unset, from the root — the root's files, as
#          before #262: (a)'s entry and copy stand down.
#      (g) launched at the root, the hook started in sub/ — the cwd the Bash tool last cd'ed
#          into, which #263's P4 measured a Stop hook running in. The root's relative entry
#          finds nothing from there, so the gate runs; resolved from CLAUDE_PROJECT_DIR instead
#          of the start directory, the wrapper stood down and nothing ran.
#      (h) launched at one repository's root, the hook started in another's: P1 saw the Bash
#          tool's cd reach another worktree, and P4 a Stop hook start where it had cd'ed. That
#          repository's settings.local.json runs its own copy by a relative path. The launch
#          never read it: the root whose local file a launch reads is CLAUDE_PROJECT_DIR's, not
#          the start directory's. The gate runs (#262, review round 1).
sub_copy() { mkdir -p "$1/project/sub/.claude/hooks"; cp "$ROOT/hooks/quality-gate.sh" "$ROOT/hooks/gate-lib.sh" "$1/project/sub/.claude/hooks/"; harness_stubs "$1/project/sub/.claude/hooks"; }
fixture p pg_repo pg-sub-a; mkdir -p "$p/project/sub"; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh sub)
case "$out" in *"exit=2"*) a=ok ;; *) a="no($out)" ;; esac
fixture p pg_repo pg-sub-b; sub_copy "$p"; on_event Stop 'sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.local.json"; out=$(run_pg "$p" quality-gate.sh sub)
case "$out" in *"exit=0"*) b=ok ;; *) b="no($out)" ;; esac; [ -s "$TMP/pgout" ] && b="no(printed)"
fixture p pg_repo pg-sub-c; mkdir -p "$p/project/sub"; with_copy "$p"; on_event Stop 'sh \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/quality-gate.sh' > "$p/project/.claude/settings.local.json"; out=$(run_pg "$p" quality-gate.sh sub)
case "$out" in *"exit=2"*) c=ok ;; *) c="no($out)" ;; esac
fixture p pg_repo pg-sub-d; mkdir -p "$p/project/sub"; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.local.json"; out=$(run_pg "$p" quality-gate.sh sub)
case "$out" in *"exit=2"*) d=ok ;; *) d="no($out)" ;; esac
fixture p pg_repo pg-sub-e; sub_copy "$p"; printf '%s\n' "$sd" > "$p/project/sub/.claude/settings.json"; out=$(run_pg "$p" quality-gate.sh sub)
case "$out" in *"exit=0"*) e=ok ;; *) e="no($out)" ;; esac; [ -s "$TMP/pgout" ] && e="no(printed)"
fixture p pg_repo pg-sub-f; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.json"; out=$(run_pg_bare "$p" quality-gate.sh)
case "$out" in *"exit=0"*) f=ok ;; *) f="no($out)" ;; esac; [ -s "$TMP/pgout" ] && f="no(printed)"
fixture p pg_repo pg-sub-g; mkdir -p "$p/project/sub"; with_copy "$p"; printf '%s\n' "$sd" > "$p/project/.claude/settings.json"
out=$( cd "$p/project/sub" && CLAUDE_PROJECT_DIR="$p/project" CLAUDE_PLUGIN_ROOT="$p/plugin" sh "$p/plugin/hooks/plugin-gate.sh" quality-gate.sh >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
case "$out" in *"exit=2"*) g=ok ;; *) g="no($out)" ;; esac
fixture p pg_repo pg-sub-h; fixture q pg_repo pg-sub-h-other; with_copy "$q"; printf '%s\n' "$sd" > "$q/project/.claude/settings.local.json"
out=$( cd "$q/project" && CLAUDE_PROJECT_DIR="$p/project" CLAUDE_PLUGIN_ROOT="$p/plugin" sh "$p/plugin/hooks/plugin-gate.sh" quality-gate.sh >"$TMP/pgout" 2>"$TMP/pgerr" </dev/null; echo "exit=$?" )
case "$out" in *"exit=2"*) h=ok ;; *) h="no($out)" ;; esac
[ "$a$b$c$d$e$f$g$h" = "okokokokokokokok" ] && report "plugin-gate reads the settings a launch below the git root reads, and resolves from where it was launched" ok \
  || report "plugin-gate reads the settings a launch below the git root reads, and resolves from where it was launched" no "root-settings=$a root-local-variable=$b root-local-variable-copy-at-root=$c root-local-relative=$d sub-settings=$e unset=$f moved-cwd=$g other-repository=$h"

suite_file_ran plugin-gates
