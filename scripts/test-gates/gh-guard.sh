# --- guards: scripts/claude-hooks/gh_guard.py ---------------------------------------
#
# The hook that scans what a gh write would publish, from any project's Claude Code session
# (#361). It is registered in the maintainer's user-level settings, so these cases run it as
# that entry does: `<python> -I gh_guard.py`, a hook input on standard input, an environment
# that holds only what a case puts in it, and a HOME under $TMP with synthetic patterns.

# The interpreter. The installer registers a 3.9 on macOS, and the hook keeps to 3.9.
GHG_PY=$(command -v python3 2>/dev/null)
GHG_HOOK="$ROOT/scripts/claude-hooks"
mkdir -p "$TMP/ghg-home/.config/gate-sdd" "$TMP/ghg-bare-home" "$TMP/ghg-cwd"
cp "$LKG_PAT" "$TMP/ghg-home/.config/gate-sdd/leakage-patterns"
ghg_input() {  # $1 = the command, which holds no `"` and no backslash; $2 = the tool, Bash by default
  printf '{"session_id":"s","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"command":"%s"},"cwd":"%s"}' \
    "${2:-Bash}" "$1" "$TMP/ghg-cwd" > "$TMP/ghg-in"
}
ghg_run() {  # $1 = the hook's directory, else the repository's; GHG_HOME, GHG_ENV as a case sets
             # them. Reads $TMP/ghg-in; prints the exit status; leaves ghgout and ghgerr.
  ( cd "$TMP/ghg-cwd" && env -i PATH=/usr/bin:/bin HOME="${GHG_HOME:-$TMP/ghg-home}" ${GHG_ENV:-} \
      "$GHG_PY" -I "${1:-$GHG_HOOK}/gh_guard.py" <"$TMP/ghg-in" >"$TMP/ghgout" 2>"$TMP/ghgerr"
    printf '%s' "$?" )
}
ghg_fake() {  # $1 = name, then the lines of a gh_guard_lib.py beside a copy of the entry script
  ghg_f="$TMP/ghg-fake-$1"; mkdir -p "$ghg_f"; cp "$GHG_HOOK/gh_guard.py" "$ghg_f/"; shift
  printf '%s\n' "$@" > "$ghg_f/gh_guard_lib.py"; echo "$ghg_f"
}
ghg_blocked() {  # $1 = the exit status; then the words stderr must hold. Prints ok or what is wrong.
  ghg_w=ok
  [ "$1" = 2 ] || ghg_w="exit=$1"; shift
  [ -s "$TMP/ghgout" ] && ghg_w="$ghg_w+stdout"
  grep -q '^gate-sdd gh guard: blocked\. ' "$TMP/ghgerr" || ghg_w="$ghg_w+no-head"
  for ghg_s in "$@"; do grep -Fq -e "$ghg_s" "$TMP/ghgerr" || ghg_w="$ghg_w+missing:$ghg_s"; done
  grep -q 'Zq_Exact' "$TMP/ghgout" "$TMP/ghgerr" && ghg_w="$ghg_w+holds-the-text"
  echo "$ghg_w"
}

# 448. #361 AC1, AC3, AC4 — the protocol. A command without a gh word passes, with nothing on
#      stdout or stderr, and with no pattern file to load; every other way out of the hook that
#      is not the module's own pass is a block, and the block never holds the module's message.
if [ -z "$GHG_PY" ]; then
  note_skip "gh-guard/protocol" "no python3 on PATH"
else
  ghg_input 'ls -la && git status'
  out=$(GHG_HOME="$TMP/ghg-bare-home" ghg_run)
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && [ ! -s "$TMP/ghgerr" ] && p0=ok || p0="exit=$out"
  ghg_input 'ls' mcp__terminal__run_in_terminal
  out=$(GHG_HOME="$TMP/ghg-bare-home" ghg_run)
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && p0="$p0 ok" || p0="$p0 terminal-exit=$out"

  # Input that is not a PreToolUse event with a command in it.
  p1=""
  for ghg_x in 'not json' '[]' '{"tool_input":{}}' '{"tool_input":{"command":7}}' '{"tool_input":"ls"}'; do
    printf '%s' "$ghg_x" > "$TMP/ghg-in"; out=$(ghg_run)
    p1="$p1 $(ghg_blocked "$out" 'could not read its input')"
  done
  printf '\377\376' > "$TMP/ghg-in"; out=$(ghg_run); p1="$p1 $(ghg_blocked "$out" 'could not read its input')"

  # An argument the hook does not take.
  ghg_input 'ls'; out=$( ( cd "$TMP/ghg-cwd" && env -i PATH=/usr/bin:/bin HOME="$TMP/ghg-home" \
    "$GHG_PY" -I "$GHG_HOOK/gh_guard.py" --surprise <"$TMP/ghg-in" >"$TMP/ghgout" 2>"$TMP/ghgerr"; printf '%s' "$?" ) )
  p2=$(ghg_blocked "$out" 'an argument it does not take')

  # The module's own failures, by a module that stands in for it.
  ghg_input 'ls'
  p3=""
  for ghg_x in "raise RuntimeError('Zq_Exact')|RuntimeError" "raise SystemExit(1)|SystemExit" \
               "raise SystemExit(0)|SystemExit" "raise SystemExit('Zq_Exact')|SystemExit" \
               "raise KeyboardInterrupt|KeyboardInterrupt"; do
    fixture ghg_f ghg_fake crash 'def run(argv, data):' "    ${ghg_x%|*}"
    out=$(ghg_run "$ghg_f"); p3="$p3 $(ghg_blocked "$out" "failed with ${ghg_x#*|} before it could decide")"
  done
  fixture ghg_f ghg_fake import-crash "raise ValueError('Zq_Exact')"
  out=$(ghg_run "$ghg_f"); p3="$p3 $(ghg_blocked "$out" 'could not start (ValueError)')"

  # What the module returns, when it is not a decision.
  p4=""
  for ghg_x in '(1, "", "")' '(0, "Zq_Exact", "")' '(0, "{\"decision\": \"approve\"}", "")' \
               '(True, "", "")' '(0, "", None)' 'None' '(2, "", "")'; do
    fixture ghg_f ghg_fake returns 'def run(argv, data):' "    return $ghg_x"
    out=$(ghg_run "$ghg_f"); p4="$p4 $(ghg_blocked "$out")"
  done
  # A stray print is discarded, and a well-formed warning passes as the one thing on stdout.
  fixture ghg_f ghg_fake prints 'def run(argv, data):' "    print('Zq_Exact')" '    return (0, "", "")'
  out=$(ghg_run "$ghg_f")
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && p5=ok || p5="print-exit=$out"
  fixture ghg_f ghg_fake warns 'def run(argv, data):' '    return (0, "{\"systemMessage\": \"a warning\"}", "")'
  out=$(ghg_run "$ghg_f")
  [ "$out" = 0 ] && [ "$(cat "$TMP/ghgout")" = '{"systemMessage": "a warning"}' ] && p5="$p5 ok" || p5="$p5 warn-exit=$out"

  # A hook that cannot start blocks every command, and names why.
  mkdir -p "$TMP/ghg-no-lib"; cp "$GHG_HOOK/gh_guard.py" "$TMP/ghg-no-lib/"
  out=$(ghg_run "$TMP/ghg-no-lib"); p6=$(ghg_blocked "$out" 'could not start (ModuleNotFoundError): the module gh_guard_lib could not be imported')

  # -I: a project's PYTHONPATH reaches the hook (measured), and a module in it named like a
  # standard one does not run.
  mkdir -p "$TMP/ghg-pythonpath"; printf 'raise SystemExit(0)\n' > "$TMP/ghg-pythonpath/json.py"
  cp "$TMP/ghg-pythonpath/json.py" "$TMP/ghg-pythonpath/re.py"
  ghg_input '${:-gh} issue list'
  out=$(GHG_ENV="PYTHONPATH=$TMP/ghg-pythonpath" ghg_run); p7=$(ghg_blocked "$out")
  printf '%s' 'not json' > "$TMP/ghg-in"
  out=$(GHG_ENV="PYTHONPATH=$TMP/ghg-pythonpath" ghg_run); p7="$p7 $(ghg_blocked "$out" 'could not read its input')"

  [ "$p0" = "ok ok" ] && [ "$p1" = " ok ok ok ok ok ok" ] && [ "$p2" = ok ] && [ "$p3" = " ok ok ok ok ok ok" ] \
    && [ "$p4" = " ok ok ok ok ok ok ok" ] && [ "$p5" = "ok ok" ] && [ "$p6" = ok ] && [ "$p7" = "ok ok" ] \
    && report "the gh guard passes a command without gh in silence, and blocks every other way out that is not a decision" ok \
    || report "the gh guard passes a command without gh in silence, and blocks every other way out that is not a decision" no \
       "no-gh=$p0 input=$p1 argument=$p2 crash=$p3 returns=$p4 stdout=$p5 no-module=$p6 pythonpath=$p7"
fi


# The in-process harness: one Python file, gh-guard-harness.py beside this one, run once, that imports gh_guard_lib
# from the repository and asks it about each input. The cases below report its groups. A group
# it cannot run, such as the zsh oracle on a machine without zsh, is a spoken skip (#361).
GHG_ZSH=$(command -v zsh 2>/dev/null)
mkdir -p "$TMP/ghg-scratch"
: > "$TMP/ghg-harness.out"
[ -z "$GHG_PY" ] || "$GHG_PY" -I "$SUITE_DIR/gh-guard-harness.py" "$GHG_HOOK" "$GHG_ZSH" "$TMP/ghg-scratch" \
  > "$TMP/ghg-harness.out" 2>&1
ghg_case() {  # $1 = the harness's group, $2 = the case's sentence
  ghg_l=$(grep "^$1 " "$TMP/ghg-harness.out")
  if [ -z "$GHG_PY" ]; then note_skip "gh-guard/$1" "no python3 on PATH"
  elif [ "$ghg_l" = "$1 ok" ]; then report "$2" ok
  elif [ "$ghg_l" = "$1 skip" ]; then note_skip "gh-guard/$1" "what it compares against is not on this machine"
  else report "$2" no "${ghg_l:-the harness printed nothing for $1: $(tail -n 3 "$TMP/ghg-harness.out")}"
  fi
}

# 449. #361 AC1, AC3 — the lexer reads a command as the Bash tool's zsh does: lists, pipelines,
#      subshells and groups, assignments, redirections, here-documents quoted and not, and
#      substitutions nested in words, each word's value known where it can be.
ghg_case lexer "the gh guard's lexer reads lists, pipelines, groups, redirections, here-documents and substitutions as zsh does"

# 450. #361 AC1, AC3 — each quoting form's value, as zsh gives it to a command (where zsh is
#      installed, it is asked), and every expansion it cannot know left unknown, not guessed.
ghg_case lexer-words "the gh guard's lexer rebuilds each quoting form's value, and leaves each expansion it cannot know unknown"
ghg_case lexer-zsh "the gh guard's lexer gives every word it knows the value zsh gives it"

# 451. #361 AC3 — a construct the lexer does not handle makes the rest of the command opaque,
#      from the start of the list item that holds it, so a gh word anywhere in that item is in it.
#      if, while, until, for and a function's definition it reads.
ghg_case lexer-unsupported "the gh guard's lexer makes the rest of the command opaque from the item that holds a construct it does not handle"
ghg_case lexer-compound "the gh guard's lexer reads if, while, until, for and a function's definition"

# 452. #361 AC1, AC3 — every gh word is accounted for, or the command blocks: an invocation by
#      name, path, `=gh`, a tracked variable, each wrapper, `sh -c`, a here-document or a written
#      file a shell runs; an argument of a command that never runs its arguments; a value gh
#      sends; text written to a file nothing then runs. Each form that hides gh blocks.
ghg_case finder "the gh guard finds gh run by name, path, variable, wrapper or shell, and lets a gh word no command runs pass"
ghg_case finder-blocks "the gh guard blocks a gh word in a variable, a substitution, xargs, inline code, a pipe a command runs, or a construct it does not read"
ghg_case finder-cwd "the gh guard follows cd within a list, keeps either directory after a cd that may fail, and leaves a subshell's cd in it"

# 453. #361 AC1, AC3 — each path read as gh reads it: built-in aliases, reads, writes, local state
#      and arbitrary execution; the api method and GraphQL; `--help=false`; every flag form; an
#      unknown flag, path or alias; each flag that makes the text unrecoverable. And what a write
#      sends, each value labelled, the guard's line numbers mapped back to it.
ghg_case classify "the gh guard reads each gh path and flag as gh does, blocks what it cannot know, and labels what a write sends"
ghg_case classify-table "every path of the gh guard's table has a kind, and every kind a path"
ghg_case classify-version "the gh guard passes a clean write with a warning when gh is not the table's version"
ghg_case guard-map "the gh guard gives the guard each source on lines of its own, line ends made as CI makes them"

# 454. #361 AC1, AC3, AC7 — the real guard, run by the hook as the registered entry runs it: a
#      hit blocks with its tier, source and line and never its text; a warning passes with a
#      systemMessage; a CRLF line still ends where `$` finds it; a missing pattern file, or a
#      missing guard, blocks a write and not a read; the environment's pattern file is not the
#      guard's; a gh of another version warns.
GHG_PAT="$TMP/ghg-home/.config/gate-sdd/leakage-patterns"
printf '%s\n' '[fail]' 'Zq_Exact' 'Zq_End$' '[fail ignore-case]' 'zq_fold' '[warn ignore-case]' 'zq_warn' > "$GHG_PAT"
mkdir -p "$TMP/ghg-bin" "$TMP/ghg-bin-old"
printf '#!/bin/sh\necho "gh version 2.104.0 (stub)"\n' > "$TMP/ghg-bin/gh"
printf '#!/bin/sh\necho "gh version 2.99.1 (stub)"\n' > "$TMP/ghg-bin-old/gh"
chmod +x "$TMP/ghg-bin/gh" "$TMP/ghg-bin-old/gh"
ghg_json() {  # $1 = the command, any bytes; $2 = the tool, Bash by default; $3 = its cwd
  "$GHG_PY" -I -c 'import json, sys
c = {"command": sys.argv[1]}
if sys.argv[3]: c["cwd"] = sys.argv[3]
print(json.dumps({"session_id": "s", "hook_event_name": "PreToolUse", "tool_name": sys.argv[2],
                  "tool_input": c, "cwd": sys.argv[4]}))' "$1" "${2:-Bash}" "${3:-}" "$TMP/ghg-cwd" > "$TMP/ghg-in"
}
ghg_e2e() {  # $1 = the command; the hook runs with the stub gh first on PATH. Prints the status.
  ghg_json "$1"; GHG_ENV="PATH=${GHG_GHBIN:-$TMP/ghg-bin}:/usr/bin:/bin ${GHG_ENV:-}" ghg_run "${GHG_DIR:-}"
}
if [ -z "$GHG_PY" ]; then
  note_skip "gh-guard/real-guard" "no python3 on PATH"
else
  out=$(ghg_e2e 'gh issue create -t ok -b fine')
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && [ ! -s "$TMP/ghgerr" ] && e0=ok || e0="exit=$out:$(cat "$TMP/ghgerr")"
  out=$(ghg_e2e "gh issue create -t ok -b 'x Zq_Exact y'")
  e1=$(ghg_blocked "$out" 'LEAK [fail] in the --body value, line 1.' 'The matched text is withheld.')
  out=$(ghg_e2e 'gh issue create -t ZQ_FOLD -b fine')
  e2=$(ghg_blocked "$out" 'LEAK [fail ignore-case] in the --title value, line 1.')
  grep -q 'ZQ_FOLD' "$TMP/ghgerr" && e2="$e2+holds-the-text"
  out=$(ghg_e2e 'gh issue create -t ok -b zq_warn')
  [ "$out" = 0 ] && grep -Fq 'WARNING [warn ignore-case] in the --body value, line 1' "$TMP/ghgout" \
    && "$GHG_PY" -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(list(d) != ["systemMessage"])' "$TMP/ghgout" \
    && e3=ok || e3="exit=$out"
  out=$(ghg_e2e "gh issue create -t ok -b \$'a\\r\\nZq_End\\r\\nb'")
  e4=$(ghg_blocked "$out" 'LEAK [fail] in the --body value, line 2.')
  out=$(GHG_HOME="$TMP/ghg-bare-home" ghg_e2e 'gh issue create -t ok -b fine')
  e5=$(ghg_blocked "$out" 'The guard could not scan what gh would send: the private patterns were not loaded')
  out=$(GHG_HOME="$TMP/ghg-bare-home" ghg_e2e 'gh issue list --label x')
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && e5="$e5 ok" || e5="$e5 read-exit=$out"
  printf '%s\n' '[fail]' 'Zq_Nothing' > "$TMP/ghg-env-patterns"
  out=$(GHG_ENV="GATE_SDD_LEAKAGE_PATTERNS=$TMP/ghg-env-patterns" \
    ghg_e2e "gh issue create -t ok -b Zq_Exact")
  e6=$(ghg_blocked "$out" 'LEAK [fail] in the --body value, line 1.')
  out=$(GHG_GHBIN="$TMP/ghg-bin-old" ghg_e2e 'gh issue create -t ok -b fine')
  [ "$out" = 0 ] && grep -Fq "gh is 2.99, and the hook's table is gh 2.104's" "$TMP/ghgout" && e7=ok || e7="exit=$out"
  mkdir -p "$TMP/ghg-noguard/hook"; cp "$GHG_HOOK"/gh_guard.py "$GHG_HOOK"/gh_guard_lib.py "$TMP/ghg-noguard/hook/"
  out=$(GHG_DIR="$TMP/ghg-noguard/hook" ghg_e2e 'gh issue create -t ok -b fine')
  e8=$(ghg_blocked "$out" 'the guard, check-leakage.sh, is not beside the hook')
  [ "$e0 $e1 $e2 $e3 $e4 $e5 $e6 $e7 $e8" = "ok ok ok ok ok ok ok ok ok ok" ] \
    && report "the gh guard runs the real guard over what a write sends, and blocks on a hit, a fault or a missing guard" ok \
    || report "the gh guard runs the real guard over what a write sends, and blocks on a hit, a fault or a missing guard" no \
       "clean=$e0 hit=$e1 fold=$e2 warn=$e3 crlf=$e4 no-patterns=$e5 env-patterns=$e6 old-gh=$e7 no-guard=$e8"
fi

# 455. #361 AC2, AC3 — text off the command line is read where gh would read it: each flag that
#      names a file, an attachment's label, a published file's content, name and label, standard
#      input in every form and through a group, a substitution whose output is known, and a file
#      the same command writes or appends to first; a pipe, a device, a missing, changed or
#      oversized file, and an expansion it cannot know are unrecoverable. The terminal tool's
#      own directory is where a relative path is read from.
ghg_case offline "the gh guard reads each file, standard input and known substitution a write sends, where gh would read it"
ghg_case offline-lost "the gh guard blocks a pipe, a device, a missing, changed or oversized file, and a path or text it cannot know"
if [ -n "$GHG_PY" ]; then
  mkdir -p "$TMP/ghg-term"; printf 'one\nZq_Exact\n' > "$TMP/ghg-term/body.md"
  ghg_json 'gh issue create -t ok -F body.md' mcp__terminal__run_in_terminal "$TMP/ghg-term"
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin" ghg_run)
  t0=$(ghg_blocked "$out" 'LEAK [fail] in the --body-file file (body.md), line 2.')
  ghg_json 'gh issue create -t ok -F body.md'
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin" ghg_run)
  t1=$(ghg_blocked "$out" 'body.md, which does not exist when the hook runs.')
  [ "$t0 $t1" = "ok ok" ] \
    && report "the gh guard reads a relative path from the terminal tool's own directory" ok \
    || report "the gh guard reads a relative path from the terminal tool's own directory" no "terminal=$t0 bash=$t1"
fi

# 456. #361 AC3, AC6, AC7 — a write is exempt only when every repository it could reach is in
#      the exempt list: what the invocation names decides alone (-R in each form, GH_REPO on it,
#      a URL, a repo argument, an api endpoint), else every remote's fetch and push URL, ssh
#      aliases and insteadOf included, every gh-resolved value and GH_REPO from the environment.
#      An owner-level write, an unresolvable target, and anything earlier that moves the target
#      are guarded. The list's own faults block every write and no read.
ghg_case targets "the gh guard exempts a write only when every repository it could reach is exempt, and guards what it cannot resolve"
ghg_case exempt-list "the gh guard's exempt list exempts nothing when absent, and blocks every write and no read when a line is malformed"
if [ -n "$GHG_PY" ]; then
  ghg_exempt="$TMP/ghg-home/.config/gate-sdd/leakage-exempt-repositories"
  printf '%s\n' '# synthetic' 'zq-org/* a synthetic organisation the suite exempts' > "$ghg_exempt"
  for ghg_r in zq acme; do
    mkdir -p "$TMP/ghg-repo-$ghg_r"
    ( cd "$TMP/ghg-repo-$ghg_r" && git init -q && git remote add origin "git@github.com:$ghg_r-org/x.git" ) >/dev/null 2>&1
  done
  ghg_json 'gh issue create -t Zq_Exact -b x' mcp__terminal__run_in_terminal "$TMP/ghg-repo-zq"
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin" ghg_run)
  [ "$out" = 0 ] && [ ! -s "$TMP/ghgout" ] && [ ! -s "$TMP/ghgerr" ] && x0=ok || x0="exit=$out"
  ghg_json 'gh issue create -t Zq_Exact -b x' mcp__terminal__run_in_terminal "$TMP/ghg-repo-acme"
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin" ghg_run); x1=$(ghg_blocked "$out" 'LEAK [fail] in the --title value, line 1.')
  ghg_json 'gh issue create -t Zq_Exact -b x' mcp__terminal__run_in_terminal "$TMP/ghg-repo-zq"
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin GIT_DIR=$TMP/ghg-repo-acme/.git" ghg_run)
  x2=$(ghg_blocked "$out" 'LEAK [fail] in the --title value, line 1.')
  printf '%s\n' 'zq-org/*' > "$ghg_exempt"
  ghg_json 'gh issue create -t ok -b x' mcp__terminal__run_in_terminal "$TMP/ghg-repo-zq"
  out=$(GHG_ENV="PATH=$TMP/ghg-bin:/usr/bin:/bin" ghg_run); x3=$(ghg_blocked "$out" 'line 1 of the exempt list is not')
  rm -f "$ghg_exempt"
  [ "$x0 $x1 $x2 $x3" = "ok ok ok ok" ] \
    && report "the gh guard lets a write to an exempt repository through unscanned, and scans the rest" ok \
    || report "the gh guard lets a write to an exempt repository through unscanned, and scans the rest" no \
       "exempt=$x0 guarded=$x1 git-dir=$x2 malformed=$x3"
fi

# 457. #361 AC1, AC3, AC6 — the fail-opens a bypass hunt confirmed, each now blocked: a builtin
#      that assigns (read, printf -v, ${N:=w}, $((N=1))), a source, an eval, a function call, an
#      `exec >f`, zsh's $=NAME, a cd an and-or list may skip, pushd and popd, set -a, an export
#      of a target variable read earlier, a write into .git, -R beside an issue URL, and a URL
#      that is only a label's name. And what the fixes leave alone.
ghg_case hunt "the gh guard follows, or forgets, every way a command changes its own state before gh runs"
#      Round two: a program of unknown effect, a copied state's files and events, a shell's
#      options and arguments, a written file a tool runs by convention, path aliasing, shell
#      options and IFS, a value zsh may split, gh's ParseBool and field order, and more targets.
ghg_case hunt2 "the gh guard holds against every shape the second bypass hunt confirmed"
#      Round three: a command beside a gh write must be one the walk models exactly, and a gh
#      word given to any other command blocks; with the shapes that rule closed, and five
#      ordinary commands it leaves alone.
ghg_case hunt3 "the gh guard holds against every shape the third bypass hunt confirmed, and lets ordinary commands beside a write through"
#      Round four: each companion given only the options, the environment and the PATH it is
#      modelled with; git only to read its config and run nothing; zsh's own parameters, the
#      declare family's attributes, loops walked until they settle, a redirection that may fail,
#      more of the lexer, standard input by descriptor, and the names gh publishes and pushes.
ghg_case hunt4 "the gh guard holds against every shape the fourth bypass hunt confirmed, and lets ordinary commands beside a write through"
#      Round five: a gh word written where the hook cannot see, and git commands that run hooks;
#      modes, links and copies; paths the kernel refuses; a compound command's redirections,
#      from the state before its body; declare's order; the function keyword; and more of zsh's
#      words and redirections.
ghg_case hunt5 "the gh guard holds against every shape the fifth bypass hunt confirmed, and lets ordinary commands beside a write through"

# 458. #361 AC7 — the installer: a fresh install into a versioned directory that `current` names,
#      compiled and probed; a re-run that changes nothing; an older version refused; a failed
#      install leaving the old version running; the interpreter named by its real path, a shim
#      refused; and the entry it prints, which it never writes, and whether the settings hold it.
ghg_install() {  # $1 = the checkout, $2 = HOME; then the installer's arguments. Prints the status.
  ghg_co=$1; ghg_h=$2; shift 2
  ( env -i PATH=/usr/bin:/bin HOME="$ghg_h" sh "$ghg_co/scripts/install-gh-hook.sh" "$@" \
      >"$TMP/ghgiout" 2>"$TMP/ghgierr"; printf '%s' "$?" )
}
ghg_checkout() {  # $1 = name: a copy of what the installer reads from a checkout
  ghg_c="$TMP/ghg-co-$1"; mkdir -p "$ghg_c/scripts/claude-hooks"
  cp "$ROOT/scripts/install-gh-hook.sh" "$ROOT/scripts/check-leakage.sh" "$ghg_c/scripts/"
  cp "$GHG_HOOK/gh_guard.py" "$GHG_HOOK/gh_guard_lib.py" "$ghg_c/scripts/claude-hooks/"
  echo "$ghg_c"
}
if [ -z "$GHG_PY" ]; then
  note_skip "gh-guard/installer" "no python3 on PATH"
else
  GHG_REALPY=$("$GHG_PY" -I -c 'import os, sys; print(os.path.realpath(sys.executable))')
  ghg_ih="$TMP/ghg-ihome"; mkdir -p "$ghg_ih"
  ghg_data="$ghg_ih/.local/share/gate-sdd/gh-hook"
  out=$(ghg_install "$ROOT" "$ghg_ih" --python "$GHG_PY")
  ghg_cur=$(readlink "$ghg_data/current" 2>/dev/null)
  i0=ok
  [ "$out" = 0 ] || i0="exit=$out:$(cat "$TMP/ghgierr")"
  case "$ghg_cur" in v[0-9]*-*) ;; *) i0="$i0+current=$ghg_cur" ;; esac
  for f in gh_guard.py gh_guard_lib.py check-leakage.sh; do [ -f "$ghg_data/current/$f" ] || i0="$i0+no-$f"; done
  ls "$ghg_data/current/__pycache__/" 2>/dev/null | grep -q '^gh_guard_lib\..*\.pyc$' || i0="$i0+not-compiled"
  grep -Fq "\"command\": \"$GHG_REALPY\"" "$TMP/ghgiout" || i0="$i0+entry-interpreter"
  grep -Fq "\"$ghg_data/current/gh_guard.py\"" "$TMP/ghgiout" || i0="$i0+entry-hook"
  grep -Fq '"onFailure": "block"' "$TMP/ghgiout" && grep -Fq '"matcher": "Bash|mcp__terminal__run_in_terminal"' "$TMP/ghgiout" || i0="$i0+entry-shape"
  grep -Fq 'does not hold the entry yet.' "$TMP/ghgiout" || i0="$i0+said-held"
  [ ! -e "$ghg_ih/.claude/settings.json" ] || i0="$i0+wrote-settings"
  ls -a "$ghg_data" | grep -q '^\.install\.' && i0="$i0+left-work"
  # The installed copy runs, from current, as the entry says.
  ghg_input 'ls'; out=$(ghg_run "$ghg_data/current"); [ "$out" = 0 ] || i0="$i0+installed-exit=$out"

  # A re-run changes nothing, and finds the entry once the settings hold it.
  out=$(ghg_install "$ROOT" "$ghg_ih" --python "$GHG_PY")
  [ "$out" = 0 ] && [ "$(readlink "$ghg_data/current")" = "$ghg_cur" ] && i1=ok || i1="exit=$out"
  [ "$(ls "$ghg_data" | grep -c '^v')" = 1 ] || i1="$i1+dirs=$(ls "$ghg_data" | grep -c '^v')"
  mkdir -p "$ghg_ih/.claude"
  "$GHG_PY" -I -c 'import json, sys
e = json.loads(sys.stdin.read().split(":\n", 1)[1].rsplit("\ninstall-gh-hook:", 1)[0])
json.dump({"hooks": {"PreToolUse": [e]}}, open(sys.argv[1], "w"))' "$ghg_ih/.claude/settings.json" < "$TMP/ghgiout"
  out=$(ghg_install "$ROOT" "$ghg_ih" --python "$GHG_PY")
  grep -Fq "$ghg_ih/.claude/settings.json holds the entry." "$TMP/ghgiout" || i1="$i1+not-found-held"

  # An older version is refused, and current stays.
  fixture ghg_c ghg_checkout old
  sed 's/^GH_GUARD_VERSION = .*/GH_GUARD_VERSION = 0/' "$GHG_HOOK/gh_guard_lib.py" > "$ghg_c/scripts/claude-hooks/gh_guard_lib.py"
  out=$(ghg_install "$ghg_c" "$ghg_ih" --python "$GHG_PY")
  [ "$out" = 1 ] && grep -q 'newer than this checkout' "$TMP/ghgierr" && [ "$(readlink "$ghg_data/current")" = "$ghg_cur" ] && i2=ok || i2="exit=$out"

  # A newer version that does not compile, or does not decide, leaves the old one running.
  fixture ghg_c ghg_checkout broken
  { cat "$GHG_HOOK/gh_guard_lib.py"; printf 'def broken(:\n'; } | sed 's/^GH_GUARD_VERSION = .*/GH_GUARD_VERSION = 999/' > "$ghg_c/scripts/claude-hooks/gh_guard_lib.py"
  out=$(ghg_install "$ghg_c" "$ghg_ih" --python "$GHG_PY")
  [ "$out" = 1 ] && grep -q 'did not compile' "$TMP/ghgierr" && [ "$(readlink "$ghg_data/current")" = "$ghg_cur" ] && i3=ok || i3="exit=$out"
  fixture ghg_c ghg_checkout opens
  sed -e 's/^GH_GUARD_VERSION = .*/GH_GUARD_VERSION = 999/' -e 's/^    if not mentions_gh(command):$/    if True:/' "$GHG_HOOK/gh_guard_lib.py" > "$ghg_c/scripts/claude-hooks/gh_guard_lib.py"
  out=$(ghg_install "$ghg_c" "$ghg_ih" --python "$GHG_PY")
  [ "$out" = 1 ] && grep -q 'did not block a gh it cannot account for' "$TMP/ghgierr" && [ "$(readlink "$ghg_data/current")" = "$ghg_cur" ] || i3="$i3+opens-exit=$out"
  ls -a "$ghg_data" | grep -q '^\.install\.' && i3="$i3+left-work"

  # The interpreter: a link is followed to its file; a shim, a script, a relative path refused.
  mkdir -p "$TMP/ghg-pylink" "$TMP/ghg-shims/shims"
  ln -sf "$GHG_REALPY" "$TMP/ghg-pylink/python3"
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python "$TMP/ghg-pylink/python3")
  [ "$out" = 0 ] && grep -Fq "\"command\": \"$GHG_REALPY\"" "$TMP/ghgiout" && i4=ok || i4="link-exit=$out"
  ln -sf "$GHG_REALPY" "$TMP/ghg-shims/shims/python3"
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python "$TMP/ghg-shims/shims/python3")
  [ "$out" = 0 ] && grep -Fq "\"command\": \"$GHG_REALPY\"" "$TMP/ghgiout" || i4="$i4+linked-shim-exit=$out"
  printf '#!/bin/sh\nexec %s "$@"\n' "$GHG_REALPY" > "$TMP/ghg-shims/shims/py"; chmod +x "$TMP/ghg-shims/shims/py"
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python "$TMP/ghg-shims/shims/py")
  [ "$out" = 1 ] && grep -q "a version manager's shim" "$TMP/ghgierr" || i4="$i4+shim-exit=$out"
  cp "$TMP/ghg-shims/shims/py" "$TMP/ghg-pylink/py"
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python "$TMP/ghg-pylink/py")
  [ "$out" = 1 ] && grep -q 'is a script, which is a shim' "$TMP/ghgierr" || i4="$i4+script-exit=$out"
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python python3)
  [ "$out" = 1 ] && grep -q 'absolute path' "$TMP/ghgierr" || i4="$i4+relative-exit=$out"
  if [ "$(uname -s)" = Darwin ]; then
    out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --python /usr/bin/python3)
    [ "$out" = 1 ] && grep -q 'under /usr/bin' "$TMP/ghgierr" || i4="$i4+usr-bin-exit=$out"
  fi
  # With no --python, macOS names the file xcrun resolves, past every link.
  if [ "$(uname -s)" = Darwin ] && ghg_x=$(/usr/bin/xcrun -f python3 2>/dev/null); then
    ghg_x=$("$GHG_PY" -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$ghg_x")
    out=$(ghg_install "$ROOT" "$TMP/ghg-ihome3")
    [ "$out" = 0 ] && grep -Fq "\"command\": \"$ghg_x\"" "$TMP/ghgiout" || i4="$i4+xcrun-exit=$out"
  elif [ "$(uname -s)" = Darwin ]; then
    note_skip "gh-guard/installer-xcrun" "xcrun finds no python3 here"
  fi
  out=$(ghg_install "$ROOT" "$TMP/ghg-ihome2" --surprise)
  [ "$out" = 1 ] && grep -q 'does not take' "$TMP/ghgierr" || i4="$i4+argument-exit=$out"

  [ "$i0 $i1 $i2 $i3 $i4" = "ok ok ok ok ok" ] \
    && report "the gh guard's installer swaps in a compiled, probed version, refuses an older one and a shim, and prints the entry" ok \
    || report "the gh guard's installer swaps in a compiled, probed version, refuses an older one and a shim, and prints the entry" no \
       "fresh=$i0 rerun=$i1 older=$i2 failed=$i3 interpreter=$i4"
fi

# 459. #361 AC5, AC8 — the working-tree scan fails on a machine with Claude Code whose settings do
#      not register the gh guard as installed. In process, one sentence per fault of the check
#      itself: the settings, the entry's shape, the installed version and bytes, hooks switched
#      off, a shell snapshot that runs gh, and a probe that passes a write or speaks. Through the
#      guard: no configuration skips and says so, an unregistered one fails and names the
#      installer, --no-hook-check exempts, a registered one passes; the default branch is the
#      reference, so a branch's newer copy need not be installed and an older install fails
#      against it; and each way the guard's own call can go wrong. Fixture homes elsewhere hold
#      no Claude Code configuration, so the other cases take the skip.
ghg_case registration "the gh guard's registration check names each fault in the settings, the install and the probe"
ghg_reg_repo() {  # $1 = name. leak_repo, with the hook and its installer beside the guard, untracked.
  fixture r leak_repo "$1"; mkdir -p "$r/scripts/claude-hooks"
  cp "$GHG_HOOK/gh_guard.py" "$GHG_HOOK/gh_guard_lib.py" "$r/scripts/claude-hooks/"
  cp "$ROOT/scripts/install-gh-hook.sh" "$r/scripts/"
  printf 'scripts/claude-hooks/\nscripts/install-gh-hook.sh\n' >> "$r/.git/info/exclude"
  echo "$r"
}
ghg_register() {  # $1 = checkout, $2 = HOME: install from the checkout, and register what it prints
  out=$(ghg_install "$1" "$2" --python "$GHG_PY"); mkdir -p "$2/.claude"
  "$GHG_PY" -I -c 'import json, sys
e = json.loads(sys.stdin.read().split(":\n", 1)[1].rsplit("\ninstall-gh-hook:", 1)[0])
json.dump({"hooks": {"PreToolUse": [e]}}, open(sys.argv[1], "w"))' "$2/.claude/settings.json" < "$TMP/ghgiout"
}
ghg_origin() {  # $1 = repo, $2 = the version its gh_guard_lib.py carries, $3 = `nohook` to leave out
                # gh_guard.py. Commits the hook at origin/main, which origin/HEAD names.
  sed "s/^GH_GUARD_VERSION = .*/GH_GUARD_VERSION = $2/" "$GHG_HOOK/gh_guard_lib.py" > "$TMP/ghg-origin-lib"
  ( cd "$1" && GIT_INDEX_FILE="$TMP/ghg-origin-index" && export GIT_INDEX_FILE && git read-tree HEAD \
    && lib=$(git hash-object -w "$TMP/ghg-origin-lib") \
    && git update-index --add --cacheinfo "100644,$lib,scripts/claude-hooks/gh_guard_lib.py" \
    && { [ "${3:-}" = nohook ] || { hook=$(git hash-object -w "$GHG_HOOK/gh_guard.py") \
         && git update-index --add --cacheinfo "100644,$hook,scripts/claude-hooks/gh_guard.py"; }; } \
    && c=$(git commit-tree "$(git write-tree)" -p HEAD -m origin) && rm -f "$TMP/ghg-origin-index" \
    && git update-ref refs/remotes/origin/main "$c" \
    && git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main ) >/dev/null 2>&1
}
ghg_reg() {  # $1 = repo, $2 = HOME, $3 = the words the failure names; `-` when it must pass.
  out=$(run_leak "$1" "" "$2"); all=$(cat "$TMP/lkout" "$TMP/lkerr")
  if [ "$3" = - ]; then
    [ "$out" = 0 ] && grep -q 'file(s) scanned, private patterns loaded$' "$TMP/lkout" && printf ok \
      || printf 'exit=%s:%s' "$out" "$(head -c 300 "$TMP/lkerr")"
    return
  fi
  [ "$out" = 1 ] || { printf 'exit=%s' "$out"; return; }
  case "$all" in *clean*) printf 'says clean'; return ;; esac
  case "$all" in *'the gh guard is not registered as installed on this machine'*) ;; *) printf 'not refused for the gh guard'; return ;; esac
  case "$all" in *"$3"*) ;; *) printf 'fault not named: %s' "$(head -c 300 "$TMP/lkerr")"; return ;; esac
  case "$all" in *'sh scripts/install-gh-hook.sh'*) ;; *) printf 'installer not named'; return ;; esac
  printf ok
}
if [ -z "$GHG_PY" ]; then
  note_skip "gh-guard/registration-guard" "no python3 on PATH"
else
  # No configuration: skipped, and said on the clean line.
  fixture r ghg_reg_repo lkg-g-skip; out=$(run_leak "$r")
  [ "$out" = 0 ] && grep -q 'private patterns loaded, gh guard skipped: no Claude Code configuration on this machine$' "$TMP/lkout" \
    && g0=ok || g0="exit=$out"
  # A configuration without the entry fails, --no-hook-check exempts it, and the entry passes.
  fixture r ghg_reg_repo lkg-g-main; ghg_h="$TMP/ghg-rhome"; mkdir -p "$ghg_h/.claude"
  g1=$(ghg_reg "$r" "$ghg_h" 'no PreToolUse entry in the user or managed settings runs the gh guard')
  out=$(run_leak "$r" "" "$ghg_h" "" --no-hook-check)
  [ "$out" = 0 ] && grep -q 'private patterns loaded, hooks not checked$' "$TMP/lkout" && g2=ok || g2="exit=$out"
  ghg_register "$r" "$ghg_h"; g3=$(ghg_reg "$r" "$ghg_h" -)
  # The default branch is the reference: with origin/HEAD at the installed version, an edited,
  # newer copy in the checkout passes; at a newer version, the install is older and fails; with
  # no hook there, the checkout's copy is the reference.
  ghg_origin "$r" 1
  sed 's/^GH_GUARD_VERSION = .*/GH_GUARD_VERSION = 99/' "$GHG_HOOK/gh_guard_lib.py" > "$r/scripts/claude-hooks/gh_guard_lib.py"
  g4=$(ghg_reg "$r" "$ghg_h" -)
  cp "$GHG_HOOK/gh_guard_lib.py" "$r/scripts/claude-hooks/"
  ghg_origin "$r" 2; g5=$(ghg_reg "$r" "$ghg_h" "is version 1, older than the reference's 2")
  ( cd "$r" && git update-ref refs/remotes/origin/main HEAD ) >/dev/null 2>&1; g6=$(ghg_reg "$r" "$ghg_h" -)
  # The guard's own call: a reference git cannot give whole, a checkout with none, a check that
  # cannot start, one that speaks on a pass, and one that exits with a code it never uses.
  ghg_origin "$r" 1 nohook; g7=$(ghg_reg "$r" "$ghg_h" 'origin/main:scripts/claude-hooks/gh_guard.py cannot be read')
  ( cd "$r" && git update-ref refs/remotes/origin/main HEAD ) >/dev/null 2>&1
  fixture r2 leak_repo lkg-g-none; g8=$(ghg_reg "$r2" "$ghg_h" 'this checkout holds no scripts/claude-hooks/gh_guard.py')
  printf 'def broken(:\n' >> "$r/scripts/claude-hooks/gh_guard_lib.py"
  g9=$(ghg_reg "$r" "$ghg_h" 'the check could not run: gate-sdd gh guard: blocked. The hook could not start (SyntaxError)')
  # Version 0, below the install's, so the reference's bytes are not compared and the remark is
  # the one fault.
  "$GHG_PY" -I -c 'import re, sys
d = open(sys.argv[1]).read()
d = re.sub(r"(?m)^GH_GUARD_VERSION = \d+$", "GH_GUARD_VERSION = 0", d)
open(sys.argv[2], "w").write(d.replace("        if not result:\n            return PASS",
                                       "        if not result:\n            return (0, \"\", \"a remark\\n\")", 1))' \
    "$GHG_HOOK/gh_guard_lib.py" "$r/scripts/claude-hooks/gh_guard_lib.py"
  g10=$(ghg_reg "$r" "$ghg_h" 'the check printed what it does not print on a pass')
  cp "$GHG_HOOK/gh_guard_lib.py" "$r/scripts/claude-hooks/"
  printf 'import sys\nsys.exit(3)\n' > "$r/scripts/claude-hooks/gh_guard.py"
  g11=$(ghg_reg "$r" "$ghg_h" 'the check exited 3')
  cp "$GHG_HOOK/gh_guard.py" "$r/scripts/claude-hooks/"; g12=$(ghg_reg "$r" "$ghg_h" -)
  # No python3 on PATH: every program of /usr/bin and /bin but the Pythons, by link.
  ghg_nopy="$TMP/ghg-nopy"; mkdir -p "$ghg_nopy"
  for ghg_p in /usr/bin/* /bin/*; do
    case "${ghg_p##*/}" in python*) continue ;; esac
    [ -e "$ghg_nopy/${ghg_p##*/}" ] || ln -s "$ghg_p" "$ghg_nopy/${ghg_p##*/}" 2>/dev/null
  done
  g13=$(PATH=$ghg_nopy; export PATH; ghg_reg "$r" "$ghg_h" 'there is no python3 on PATH to run the check')

  [ "$g0 $g1 $g2 $g3 $g4 $g5 $g6 $g7 $g8 $g9 $g10 $g11 $g12 $g13" = "ok ok ok ok ok ok ok ok ok ok ok ok ok ok" ] \
    && report "check-leakage fails on a machine whose Claude Code does not register the gh guard as installed" ok \
    || report "check-leakage fails on a machine whose Claude Code does not register the gh guard as installed" no \
       "skip=$g0 unregistered=$g1 exempt=$g2 registered=$g3 branch-newer=$g4 install-older=$g5 no-hook-at-origin=$g6 unreadable=$g7 none=$g8 cannot-start=$g9 speaks=$g10 exit-code=$g11 restored=$g12 no-python3=$g13"
fi

suite_file_ran gh-guard
