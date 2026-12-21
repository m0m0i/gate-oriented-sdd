# --- gate_block: a block is valid JSON whatever its message holds (#302) ---------------
#
# Every message a gate blocks with can carry bytes it did not write: a validator's output tail,
# a file or branch name. Antigravity parses the block with Go's protojson, which rejects a raw
# byte below 0x20 or invalid UTF-8 in a string, and a rejected Stop result ends the turn as a pass
# (docs/verified.md, A14 and the #302 runs). So each case below runs gate_block over its messages
# under LC_ALL=C and under a UTF-8 locale, on both channels, and holds every block to a check as
# strict as protojson's: the bytes decode as UTF-8 with no replacement, the object parses with no
# raw control character, no duplicate key and nothing after it, and no surrogate is decoded.
# Python's json.loads alone takes a lone surrogate escape, hence the last.
#
# The reason must decode to the message with each invalid byte as one U+FFFD (C3): gbs_expect
# below states that rule independently of the awk, using Python's own strict decoder to judge
# each sequence a lead byte starts.
gbs_utf8=''
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
  locale -a 2>/dev/null | grep -qx "$l" && { gbs_utf8=$l; break; }
done

# gbs_run <dir>: every m<n> in <dir> through gate_block, under each locale and on each channel.
# Each message file ends in a byte other than a newline, so $(cat) reads it whole.
gbs_run() {
  for gbs_loc in C "${gbs_utf8:-C}"; do
    for gbs_ch in cc agy; do
      (
        LC_ALL=$gbs_loc; export LC_ALL
        [ "$gbs_ch" = agy ] && { ANTIGRAVITY_AGENT=1; export ANTIGRAVITY_AGENT; }
        . "$ROOT/hooks/gate-lib.sh"
        for f in "$1"/m*; do
          case "${f##*/}" in *.*) continue ;; esac
          m=$(cat "$f")
          ( gate_block "$m" ) > "$f.$gbs_loc.$gbs_ch.out" 2>/dev/null
          echo "$?" > "$f.$gbs_loc.$gbs_ch.rc"
        done
      )
    done
  done
}

# gbs_expect is the Python each check of a block execs: expect(), that rule, and block_reason(),
# the strict parse of one block's stdout.
gbs_expect='
import json
def expect(b):
    out, i = [], 0
    while i < len(b):
        c = b[i]
        if c < 0x80:
            out.append(chr(c)); i += 1; continue
        k = 2 if 0xC2 <= c <= 0xDF else 3 if 0xE0 <= c <= 0xEF else 4 if 0xF0 <= c <= 0xF4 else 0
        try:
            if not k or len(b) < i + k:
                raise UnicodeDecodeError("utf-8", b, i, i + 1, "no sequence")
            out.append(b[i:i + k].decode("utf-8")); i += k
        except UnicodeDecodeError:
            out.append("\ufffd"); i += 1
    return "".join(out)
def dup(pairs):
    keys = [k for k, _ in pairs]
    if len(keys) != len(set(keys)):
        raise ValueError("duplicate key")
    return dict(pairs)
def block_reason(out):
    if not out.endswith(b"\n") or out.count(b"\n") != 1:
        raise ValueError("not one line")
    obj = json.loads(out.decode("utf-8"), object_pairs_hook=dup)
    if set(obj) != {"decision", "reason"} or obj["decision"] != "continue":
        raise ValueError("keys or decision")
    r = obj["reason"]
    if any(0xD800 <= ord(x) <= 0xDFFF for x in r):
        raise ValueError("surrogate")
    return r
'

# gbs_check <dir>: prints nothing and returns 0 when every block passes, else the first failures.
gbs_check() {
  python3 -I - "$1" "${gbs_utf8:-C}" "$ADR_PARA" "$gbs_expect" <<'PY'
import glob, os, sys
d, utf8, para = sys.argv[1], sys.argv[2], sys.argv[3].encode()
exec(sys.argv[4])
bad = []
for f in sorted(glob.glob(os.path.join(d, "m*"))):
    if "." in os.path.basename(f):
        continue
    msg = open(f, "rb").read() + b"\n\n" + para   # every block ends with it (#329)
    for loc in ("C", utf8):
        for ch, rc in (("cc", "2"), ("agy", "0")):
            out = open(f"{f}.{loc}.{ch}.out", "rb").read()
            got_rc = open(f"{f}.{loc}.{ch}.rc").read().strip()
            tag = f"{os.path.basename(f)}/{loc}/{ch}"
            try:
                if got_rc != rc:
                    raise ValueError(f"exit {got_rc}")
                r = block_reason(out)
                if r != expect(msg):
                    raise ValueError(f"reason {r!r} != {expect(msg)!r}")
            except Exception as e:
                bad.append(f"{tag}: {e}"[:200])
if bad:
    print(f"{len(bad)} bad; " + " | ".join(bad[:4]))
    sys.exit(1)
PY
}

# 392. #302 — every byte from 0x01 to 0xFF, alone and in one run, comes out of gate_block as a
# block that check accepts: a control byte escaped, DEL and the rest of ASCII kept, and a byte of
# 0x80 or above on its own, which is never UTF-8, as one U+FFFD. On main it fails at ESC.
gbs=$TMP/gbs-sweep; mkdir -p "$gbs"
python3 -I -c '
import sys
d = sys.argv[1]
for i in range(1, 256):
    open(f"{d}/m{i:03d}", "wb").write(b"a" + bytes([i]) + b"z")
open(f"{d}/mall", "wb").write(bytes(range(1, 256)) + b"z")
' "$gbs"
gbs_run "$gbs"; gbs_out=$(gbs_check "$gbs") && c1=ok || c1=no
[ -n "$gbs_utf8" ] && c2=ok || c2=no
[ "$c1$c2" = okok ] \
  && report "gate_block prints a strict-JSON block for every byte, in both locales and on both channels" ok \
  || report "gate_block prints a strict-JSON block for every byte, in both locales and on both channels" no \
     "utf8-locale=${gbs_utf8:-none} $gbs_out"

# 393. #302 — invalid UTF-8 between Japanese text: each invalid byte becomes one U+FFFD and every
# Japanese character is kept, in either locale. On main a UTF-8 locale's awk aborts at the first
# bad byte, so the reason is cut short, and under LC_ALL=C the bytes pass raw. The medge messages
# put each kind across the walk's window edges.
gbs=$TMP/gbs-utf8; mkdir -p "$gbs"
python3 -I -c '
import sys
d, j, t = sys.argv[1], "日本語".encode(), "テスト".encode()
bad = {
    "stray": b"\x80", "stray2": b"\xbf\x80", "c0": b"\xc0\xaf", "c1": b"\xc1\xbf",
    "f5": b"\xf5\x80\x80\x80", "fe": b"\xfe", "ff": b"\xff",
    "over3": b"\xe0\x80\xaf", "over4": b"\xf0\x80\x80\xaf",
    "surr": b"\xed\xa0\x80", "surr2": b"\xed\xbf\xbf", "big": b"\xf4\x90\x80\x80",
    "cut3": b"\xe6\x97", "cut4": b"\xf0\x9f\x98",
}
for name, b in bad.items():
    open(f"{d}/m{name}", "wb").write(j + b + t)
open(f"{d}/mend", "wb").write(j + b"\xe6\x97")
open(f"{d}/mlines", "wb").write(j + b"\xff\n" + t + b"\n\xe6\x97\xa5")
# The escape reads a line through windows of 256 bytes and 64 KB (review round 1): a character,
# a cut-short one and an invalid byte, each across both edges.
for edge in (256, 65536):
    for name, b in (("char", "日".encode()), ("four", "😀".encode()), ("cut", b"\xe6\x97"), ("bad", b"\xff\xfe")):
        for back in range(1, len(b) + 1):
            open(f"{d}/medge{edge}{name}{back}", "wb").write(b"x" * (edge - back) + b + t)
' "$gbs"
gbs_run "$gbs"; gbs_out=$(gbs_check "$gbs") && c1=ok || c1=no
[ -n "$gbs_utf8" ] && c2=ok || c2=no
[ "$c1$c2" = okok ] \
  && report "gate_block replaces each invalid UTF-8 byte with one U+FFFD and keeps the text around it" ok \
  || report "gate_block replaces each invalid UTF-8 byte with one U+FFFD and keeps the text around it" no \
     "utf8-locale=${gbs_utf8:-none} $gbs_out"

# 394. #302 — when the escape itself fails, gate_block still blocks, with a fixed reason that says
# the message is on stderr: never an empty or cut-short reason (AC3). One stand-in awk prints part
# of a reason and exits 1, as one killed mid-message would, and one prints nothing and exits 0. On
# main the block's reason is that part, or empty.
gbf=$TMP/gbs-fail; mkdir -p "$gbf/bin"
printf '#!/bin/sh\nprintf partial\nexit 1\n' > "$gbf/bin/awk"; chmod +x "$gbf/bin/awk"
# And one that prints nothing and exits 0, the condition's other half (review round 1).
mkdir -p "$gbf/bin0"; printf '#!/bin/sh\nexit 0\n' > "$gbf/bin0/awk"; chmod +x "$gbf/bin0/awk"
for ch in cc agy cc0 agy0; do
  case "$ch" in *0) gbf_bin=$gbf/bin0 ;; *) gbf_bin=$gbf/bin ;; esac
  (
    PATH=$gbf_bin:$PATH
    case "$ch" in agy*) ANTIGRAVITY_AGENT=1; export ANTIGRAVITY_AGENT ;; esac
    . "$ROOT/hooks/gate-lib.sh"; gate_block "the real message"
  ) > "$gbf/$ch.out" 2> "$gbf/$ch.err"
  echo "$?" > "$gbf/$ch.rc"
done
gbf_out=$(python3 -I -c '
import json, sys
d, bad = sys.argv[1], []
for ch, rc in (("cc", "2"), ("agy", "0"), ("cc0", "2"), ("agy0", "0")):
    out = open(f"{d}/{ch}.out", "rb").read()
    try:
        r = json.loads(out.decode("utf-8"))["reason"]
    except Exception as e:
        bad.append(f"{ch}: {e}"); continue
    if open(f"{d}/{ch}.rc").read().strip() != rc: bad.append(f"{ch}: exit")
    if "could not be encoded" not in r or "stderr" not in r: bad.append(f"{ch}: reason {r!r}")
    if open(f"{d}/{ch}.err").read() != f"the real message\n\n{sys.argv[2]}\n": bad.append(f"{ch}: stderr")
print(" ".join(bad)); sys.exit(1 if bad else 0)
' "$gbf" "$ADR_PARA") && c1=ok || c1=no
[ "$c1" = ok ] \
  && report "gate_block blocks with a fixed reason when the escape fails" ok \
  || report "gate_block blocks with a fixed reason when the escape fails" no "$gbf_out"

# 395. #302 — gate_replay refuses a child's verdict the harness could not parse: the right shape,
# with a raw ESC or invalid UTF-8 in its reason, is no verdict, and the parent blocks on its own
# (AC4). A clean verdict beside them still replays, so the refusal is the check and not the
# fixture. On main both bad verdicts are replayed as they are.
gbr=$TMP/gbs-replay
for v in esc utf8 clean; do
  mkdir -p "$gbr/$v"; : > "$gbr/$v/end"; printf 'child said\n' > "$gbr/$v/err"
done
printf '{"decision":"continue","reason":"\033[31mFAIL\033[0m"}\n' > "$gbr/esc/verdict"
printf '{"decision":"continue","reason":"bad \377 byte"}\n' > "$gbr/utf8/verdict"
printf '{"decision":"continue","reason":"\\u001b[31mFAIL"}\n' > "$gbr/clean/verdict"
gbr_res=''
for ch in cc agy; do
  [ "$ch" = agy ] && st=0 || st=2
  for v in esc utf8 clean; do
    o=$(
      [ "$ch" = agy ] && { ANTIGRAVITY_AGENT=1; export ANTIGRAVITY_AGENT; }
      . "$ROOT/hooks/gate-lib.sh"; gate_replay "$gbr/$v" "$st" 2>/dev/null; echo "returned=$?"
    ); rc=$?
    case "$v:$o:$rc" in
      esc:returned=1:0|utf8:returned=1:0) gbr_res="$gbr_res ok" ;;
      clean:*:"$st") [ "$o" = "$(cat "$gbr/clean/verdict")" ] && gbr_res="$gbr_res ok" || gbr_res="$gbr_res $ch/$v=no" ;;
      *) gbr_res="$gbr_res $ch/$v=no($rc)" ;;
    esac
  done
done
[ "$gbr_res" = " ok ok ok ok ok ok" ] \
  && report "gate_replay refuses a verdict holding a raw control byte or invalid UTF-8" ok \
  || report "gate_replay refuses a verdict holding a raw control byte or invalid UTF-8" no "$gbr_res"

# 402. #302 review round 1, HIGH — a block is written in time linear in its message. A gate writes
#      its block inside the margin it keeps before the harness timeout, which is a pass, and the
#      validator tail it escapes is twenty lines of any length. A walk over the line itself was
#      quadratic on BWK awk: 300 KB took 3 s, so this 1 MB line, escaped by gate_block and again by
#      gate_replay's check, took over a minute. Ten seconds is far above the linear walk's time.
gbt=$TMP/gbs-time; mkdir -p "$gbt"; : > "$gbt/end"; : > "$gbt/err"
python3 -I -c 'import sys; open(sys.argv[1], "wb").write(b"a" * 900000 + "日本語".encode() * 30000)' "$gbt/m"
gbt_m=$(cat "$gbt/m"); gbt_s=$(date +%s)
( . "$ROOT/hooks/gate-lib.sh"; gate_block "$gbt_m" ) > "$gbt/verdict" 2>/dev/null
( . "$ROOT/hooks/gate-lib.sh"; gate_replay "$gbt" 2 ) > "$gbt/replay" 2>/dev/null; gbt_rc=$?
gbt_t=$(( $(date +%s) - gbt_s ))
[ "$gbt_t" -le 10 ] && [ "$gbt_rc" = 2 ] && cmp -s "$gbt/verdict" "$gbt/replay" && c1=ok || c1=no
[ "$c1" = ok ] && report "gate_block and gate_replay handle a 1 MB line in linear time" ok \
  || report "gate_block and gate_replay handle a 1 MB line in linear time" no "seconds=$gbt_t replay-exit=$gbt_rc"

suite_file_ran gate-block-json
