# --- shipped reviewers: the contract path they name -----------------------------------
#
# #82. A reference reviewer's FIRST instruction is "Read the reviewer contract first", and the
# contract it points at tells a reviewer that cannot find it to say so and stop. So a path that
# does not resolve does not degrade the review — it ends it, and the failure is
# indistinguishable from a careful reviewer being careful. CAP-1, falsified at install time.
#
# Resolution is judged FROM THE PROJECT ROOT, and that is the whole of this case. A reviewer
# reads its own instruction as a tool-using agent whose working directory is the project root,
# not the directory its own file sits in. Judging from the agents directory is what let the
# first cut of this branch pass a reviewer naming `_shared/reviewer-contract.md` alone — a path
# that resolves from neither root, and whose obvious guess (`reviewers/_shared/`) lands on the
# plugin's copy rather than the install's.

# $1 = repo name, $2 = the agents directory. Echoes the PROJECT ROOT.
install_reviewers() {
  r="$TMP/$1"; a="$r/$2"
  mkdir -p "$a/_shared"
  cp "$ROOT/reviewers/_shared/reviewer-contract.md" "$a/_shared/"
  cp "$ROOT/reviewers/ts-reviewer.md" "$ROOT/reviewers/python-reviewer.md" \
     "$ROOT/reviewers/dart-flutter-reviewer.md" "$a/"
  cp "$ROOT/reviewers/_template/reviewer.md" "$a/tpl-reviewer.md"
  echo "$r"
}

# $1 = project root, $2 = agents dir. Names every reviewer none of whose stated paths resolves
# from the project root. Prints nothing when every one of them can be opened.
unresolved() {
  python3 - "$1" "$2" <<'PYEOF'
import pathlib, re, sys
root, adir = pathlib.Path(sys.argv[1]), sys.argv[2]
for f in sorted((root / adir).glob("*reviewer.md")):
    stated = re.findall(r"[\w./-]*reviewer-contract\.md", f.read_text())
    if not stated:
        print(f"{f.name}: names no contract path"); continue
    if not any((root / s).exists() for s in stated):
        print(f"{f.name}: none of {sorted(set(stated))} resolves from the project root")
PYEOF
}

# 61. Every shipped reviewer resolves from the project root in both layouts, and a broken one
# is named.
#
# The template is the control and runs first: "the others are broken" is not evidence unless
# "the one that is right passes" sits beside it. The fifth copy is the accusing half, added
# after review observed that a passing-only case cannot distinguish "looked and found nothing"
# from "could not look" — G-4.
fixture r install_reviewers rv-claude ".claude/agents"
out=$(unresolved "$r" ".claude/agents")
case "$out" in *tpl-reviewer*) c0=no ;; *) c0=ok ;; esac
[ -z "$out" ] && c1=ok || c1=no

# The Antigravity layout is the one `init` writes — `.agents/agents/`, since #146. Until #217
# this fixture installed into `.agents/`, the directory the reviewers named and no install had,
# so the half that exists to catch a reviewer that cannot open its contract under Antigravity
# passed on a layout `init` had stopped writing: the fixture agreed with the reviewers rather
# than with the installer, which is #217's mechanism one file over.
fixture r install_reviewers rv-antigravity ".agents/agents"
out2=$(unresolved "$r" ".agents/agents")
[ -z "$out2" ] && c2=ok || c2=no

fixture r install_reviewers rv-broken ".claude/agents"
printf 'x\n\nRead `reviewers/_shared/reviewer-contract.md` first.\n' > "$r/.claude/agents/bad-reviewer.md"
out3=$(unresolved "$r" ".claude/agents")
case "$out3" in *bad-reviewer*) c3=ok ;; *) c3=no ;; esac
case "$out3" in *ts-reviewer*|*tpl-reviewer*) c4=no ;; *) c4=ok ;; esac   # and ONLY that one

grep -q 'say so and stop' "$ROOT/reviewers/_shared/reviewer-contract.md" && c5=ok || c5=no

# The contract must be named in the FIRST instruction, not buried in a footnote. The rewrite of
# this case dropped the `Read \`…\`` anchor the old regex had, so position went unguarded — the
# third thing neither condition covered, and it moved in the wrong direction.
c6=ok
for f in "$ROOT"/reviewers/ts-reviewer.md "$ROOT"/reviewers/python-reviewer.md \
         "$ROOT"/reviewers/dart-flutter-reviewer.md "$ROOT"/reviewers/_template/reviewer.md; do
  grep -q '^\*\*Read the reviewer contract first\*\*.*_shared/reviewer-contract\.md' "$f" || c6=no
done

[ "$c0$c1$c2$c3$c4$c5$c6" = "okokokokokokok" ] && report "every shipped reviewer resolves from the project root, and a broken one is named" ok \
  || report "every shipped reviewer resolves from the project root, and a broken one is named" no \
     "template-control=$c0 claude=$c1 antigravity=$c2 accuses-broken=$c3 only-broken=$c4 stop-rule-intact=$c5 first-instruction=$c6 [$out|$out3]"


suite_file_ran reviewers-contract-path
