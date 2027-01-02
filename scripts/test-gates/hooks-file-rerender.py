import json, os, pathlib, shutil, subprocess
ROOT = pathlib.Path(os.environ["ROOT"]); TMP = pathlib.Path(os.environ["TMP"])
UP = ROOT / "assets" / "upgrade-install.py"
table = json.loads((ROOT / "assets" / "shipped-texts.json").read_text())
def shape(text):
    o = json.loads(text); g = o["gate-sdd"]; q = g["Stop"][0]["command"]
    if "GATE_SDD_HARNESS" in q: return "v0.38"
    if "gate-sdd-fast-check" in o: return "v0.37"
    if "PreInvocation" in g: return "v0.33" if g["Stop"][0]["timeout"] == 600 else "v0.21"
    return "cd-only" if "rev-parse" in q else "v0.2.3"
T = {shape(v): (k, v) for k, v in table["templates"].items()}
def render(name, fast):
    def walk(v):
        if isinstance(v, dict): return {k: walk(x) for k, x in v.items()}
        if isinstance(v, list): return [walk(x) for x in v]
        if isinstance(v, str): return v.replace("{{HOOKS_DIR}}", ".agents/hooks").replace("{{FAST_CHECK}}", fast)
        return v
    return walk(json.loads(T[name][1]))
n = [0]
def project(obj, text=None):
    n[0] += 1; d = TMP / f"hj-{n[0]}"; (d / ".agents" / "hooks").mkdir(parents=True)
    for rel, src in table["copy_set"].items():
        shutil.copy2(ROOT / src, d / rel)
    (d / ".agents" / "hooks.json").write_text(text if text is not None else json.dumps(obj, indent=2) + "\n")
    subprocess.run(["git", "init", "-q", "-b", "main", str(d)], check=True)
    return d
def run(d, *a):
    r = subprocess.run(["python3", str(UP), "--project", str(d), *a], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr
def hooks(d): return json.loads((d / ".agents" / "hooks.json").read_text())
def switches_ok(d):
    r = subprocess.run(["sh", "-c", '. "$1/hooks/gate-lib.sh"; gate_hook_switches "$2"', "sh", str(ROOT), str(d / ".agents/hooks.json")], capture_output=True, text=True)
    return r.returncode == 0 and "{{" not in (d / ".agents/hooks.json").read_text()
res = {}
def check(name, cond, why=""):
    res[name] = "ok" if cond else f"no({why})"
# Each template keyed once: two sharing a key would leave "each identifies itself" testing five.
check("distinct", len(T) == len(table["templates"]) == 6, f"shape() keyed {len(T)} of {len(table['templates'])}")
FAST_ENV = "cd \"$(git rev-parse --show-toplevel 2>/dev/null || pwd)\" && ( {} ) 1>&2; echo '{{}}'"

# Each of the six templates, rendered, identifies itself.
bad = []
for name, (k, _t) in T.items():
    d = project(render(name, "ruff check ."))
    rc, out = run(d)
    want = "current  .agents/hooks.json" if name == "v0.38" else f"written by the template {k[:12]}"
    if want not in out: bad.append(f"{name}: {out[-300:]}")
check("identify", not bad, "; ".join(bad))

# A v0.33-v0.36 render: the fast check holding & and a quote, kept and escaped, its .* becoming
# the write-tool list, no PostToolUse left in gate-sdd, the marker and the timeouts the template's.
fast = "ruff check . && echo \"it's\""
d = project(render("v0.33", fast)); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
cur = render("v0.38", fast)
check("v036", rc == 0 and h == cur and "PostToolUse" not in h["gate-sdd"] and switches_ok(d), f"{rc} {out[-400:]}")

# A project matcher on a v0.38 render is kept; so are a project group and a project Stop entry
# placed before the gates; so is the fast-check group's enabled false.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"][0]["matcher"] = "write_file"
o["gate-sdd-fast-check"]["enabled"] = False
o["my-hooks"] = {"enabled": True, "Stop": [{"type": "command", "command": "echo mine", "timeout": 5}]}
o["gate-sdd"]["Stop"].insert(0, {"type": "command", "command": "echo first", "timeout": 5})
d = project(o); rc, out = run(d)
check("kept-current", rc == 0 and "nothing to upgrade" in out, f"{rc} {out[-300:]}")
o2 = render("v0.37", "true"); o2["gate-sdd-fast-check"]["PostToolUse"][0]["matcher"] = "write_file"
o2["gate-sdd-fast-check"]["enabled"] = False; o2["my-hooks"] = o["my-hooks"]; o2["gate-sdd"]["Stop"].insert(0, o["gate-sdd"]["Stop"][0])
d = project(o2); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
check("kept", rc == 0 and h == o and switches_ok(d), f"{rc} {out[-300:]} {json.dumps(h)[:300]}")

# A one-group enabled false switched the gates and the fast check off together: unplaced, not
# written, then written through --fast-check-enabled with the gates on and the fast check off.
o = render("v0.33", "true"); o["gate-sdd"]["enabled"] = False
d = project(o); before = (d / ".agents/hooks.json").read_text()
rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "off together" in out and (d / ".agents/hooks.json").read_text() == before
rc, out = run(d, "--write", "--hooks-json", "--fast-check-enabled", "false"); h = hooks(d)
check("one-group-off", ok1 and rc == 0 and h["gate-sdd"]["enabled"] is True and h["gate-sdd-fast-check"]["enabled"] is False and switches_ok(d), f"{ok1} {rc} {out[-300:]}")
# A later gate-sdd enabled false: unplaced, and the proposal turns the gates on.
o = render("v0.38", "true"); o["gate-sdd"]["enabled"] = False
d = project(o); rc, out = run(d)
ok1 = rc == 3 and "gate-sdd group is switched off" in out
rc, out = run(d, "--write", "--hooks-json")
check("later-off", ok1 and rc == 0 and hooks(d)["gate-sdd"]["enabled"] is True and switches_ok(d), f"{ok1} {rc} {out[-300:]}")

# An edited gate command is asked about, and written only with --replace .agents/hooks.json.
o = render("v0.38", "true"); o["gate-sdd"]["Stop"][0]["command"] = o["gate-sdd"]["Stop"][0]["command"].replace("GATE_SDD_HARNESS=", "MY=1 GATE_SDD_HARNESS=")
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "edited gate entry" in out and hooks(d) == o
rc, out = run(d, "--write", "--hooks-json", "--replace", ".agents/hooks.json")
check("edited-gate", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# A fast check outside the envelope cannot be captured: unplaced, then written through --fast-check.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"][0]["hooks"][0]["command"] = "my-own-check"
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "fast check does not fit" in out and FAST_ENV.format("my-own-check") in out
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "my-own-check")
check("fast-uncaptured", ok1 and rc == 0 and hooks(d) == render("v0.38", "my-own-check"), f"{ok1} {rc} {out[-300:]}")

# A deleted template entry is unplaced; accepting the proposal restores it. (Deleting v0.33's
# PreInvocation would not do: that file is also the cd-only template with raised timeouts.)
o = render("v0.38", "true"); del o["gate-sdd-fast-check"]
d = project(o); rc, out = run(d)
ok1 = rc == 3 and "deleted" in out
rc, out = run(d, "--write", "--hooks-json")
check("deleted", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# An empty capture becomes true, and the report says so.
d = project(render("v0.33", "")); rc, out = run(d)
ok1 = "rendered as `true`" in out
rc, out = run(d, "--write", "--hooks-json")
check("empty", ok1 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {rc} {out[-300:]}")

# A v0.2.0 render, whose quality gate is the validator commands inlined, fits no template; a file
# that is not JSON is unplaced too. Both are written only once --fast-check answers.
o = {"gate-sdd": {"enabled": True, "PostToolUse": [{"matcher": ".*", "hooks": [{"type": "command", "command": "true", "timeout": 60}]}],
     "Stop": [{"type": "command", "command": "ruff check . && pytest", "timeout": 180}, {"type": "command", "command": "sh .agents/hooks/review-gate.sh", "timeout": 30}]}}
d = project(o); rc, out = run(d, "--write", "--hooks-json")
ok1 = rc == 3 and "fits no template" in out and hooks(d) == o
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "true")
ok2 = rc == 0 and hooks(d) == render("v0.38", "true")
d = project(None, text="{ not json\n"); rc, out = run(d, "--write", "--hooks-json")
ok3 = rc == 3 and "is not JSON" in out
rc, out = run(d, "--write", "--hooks-json", "--fast-check", "true")
check("nofit-nonjson", ok1 and ok2 and ok3 and rc == 0 and hooks(d) == render("v0.38", "true"), f"{ok1} {ok2} {ok3} {rc} {out[-300:]}")

# Copies pending and the hooks proposal not accepted: nothing is written.
d = project(render("v0.33", "true")); (d / ".agents/hooks/harness-checks.sh").unlink()
rc, out = run(d, "--write")
check("declined", rc == 3 and not (d / ".agents/hooks/harness-checks.sh").exists() and "nothing written" in out, f"{rc} {out[-300:]}")

# Another whitespace and key order is current, and nothing is written.
o = render("v0.38", "true"); o = {k: dict(reversed(list(v.items()))) for k, v in reversed(list(o.items()))}
d = project(None, text=json.dumps(o, indent=4)); before = (d / ".agents/hooks.json").read_text()
rc, out = run(d, "--write")
check("whitespace", rc == 0 and (d / ".agents/hooks.json").read_text() == before, f"{rc} {out[-300:]}")
# A fast check that holds braces of its own is the project's, not a placeholder left behind.
d = project(render("v0.33", "jq '{{.a}}' x.json")); rc, out = run(d, "--write", "--hooks-json")
check("braces", rc == 0 and hooks(d) == render("v0.38", "jq '{{.a}}' x.json"), f"{rc} {out[-300:]}")
# An entry that is not an object would invalidate Antigravity's whole hooks file if carried into
# the proposal, and it crashed the reader before: it is a refusal naming the file, and a batch
# carries on to the next project.
o = render("v0.38", "true"); o["gate-sdd-fast-check"]["PostToolUse"].append("x")
d = project(o); d2 = project(render("v0.33", "true"))
r = subprocess.run(["python3", str(UP), "--project", str(d), "--project", str(d2)], capture_output=True, text=True)
out = r.stdout + r.stderr
check("malformed", r.returncode == 1 and "is not an object" in out and "Traceback" not in out and f"behind: {d2}" in out, f"{r.returncode} {out[-400:]}")
# So is every other shape Antigravity rejects: a tool event takes the nested {matcher, hooks: [...]}
# form and every other event the flat form (docs/verified.md, scripts/check-manifests.py), and one
# entry of the wrong form makes it drop the whole file.
bad = []
nested = {"matcher": "", "hooks": [{"type": "command", "command": "sh mine.sh"}]}
flat = {"type": "command", "command": "sh mine.sh", "timeout": 5}
for name, mutate in [
    ("nested-stop", lambda o: o["gate-sdd"]["Stop"].append(nested)),
    ("flat-posttooluse", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append(flat)),
    ("hooks-not-objects", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": ["y"]})),
    ("group-not-object", lambda o: o.__setitem__("my-hooks", "x")),
    ("event-not-list", lambda o: o["gate-sdd"].__setitem__("Stop", {"type": "command"})),
    # The rejection docs/verified.md records word for word: a command hook must specify 'command'.
    ("missing-command-flat", lambda o: o.__setitem__("my-hooks", {"enabled": True, "Stop": [{"type": "command", "timeout": 5}]})),
    ("missing-command-nested", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": [{"type": "command"}]})),
    # Refused conservatively: shapes whose handling docs/verified.md does not record.
    ("type-not-command", lambda o: o.__setitem__("my-hooks", {"enabled": True, "Stop": [{"type": "http", "command": "x"}]})),
    ("empty-hooks", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"matcher": "x", "hooks": []})),
    ("no-matcher", lambda o: o["gate-sdd-fast-check"]["PostToolUse"].append({"hooks": [{"type": "command", "command": "x"}]})),
]:
    o = render("v0.38", "true"); mutate(o); d = project(o); rc, out = run(d)
    if rc != 1 or "Traceback" in out or "Antigravity rejects" not in out: bad.append(f"{name}: {rc} {out[-200:]}")
check("malformed-shapes", not bad, "; ".join(bad))
# Text that is not JSON though Python's reader takes it: NaN, Infinity, a number that overflows to
# infinity, and a key given twice (which gate_hook_switches reads differently). Each would be
# called current or written back as a file Antigravity drops whole. A lone surrogate cannot be
# written at all. All are refusals that name the file, never a traceback.
cur_text = json.dumps(render("v0.38", "true"), indent=2)
bad = []
for name, text in [
    ("nan", cur_text.replace('"timeout": 600', '"timeout": NaN', 1)),
    ("infinity", cur_text.replace('"timeout": 600', '"timeout": Infinity', 1)),
    ("overflow", cur_text.replace('"timeout": 600', '"timeout": 1e400', 1)),
    ("duplicate-key", cur_text.replace('"enabled": true', '"enabled": false, "enabled": true', 1)),
    ("lone-surrogate", cur_text[:-2] + ', "my-hooks": {"enabled": true, "Stop": [{"type": "command", "command": "echo \\ud800"}]}\n}'),
]:
    d = project(None, text=text); rc, out = run(d, "--write", "--hooks-json")
    if rc != 1 or "Traceback" in out or ".agents/hooks.json" not in out: bad.append(f"{name}: {rc} {out[-200:]}")
check("not-json", not bad, "; ".join(bad))
# What the project added in or beside a template-owned entry is kept: a second inner hook, a key
# beside the matcher. A project group bearing the fast-check group's name on a file older than that
# group cannot be told from the plugin's: refused. A fast-check group with no enabled stays on.
o = render("v0.37", "true"); fe = o["gate-sdd-fast-check"]["PostToolUse"][0]
fe["hooks"].append({"type": "command", "command": "echo second", "timeout": 5}); fe["note"] = "ours"
del o["gate-sdd-fast-check"]["enabled"]
d = project(o); rc, out = run(d, "--write", "--hooks-json"); h = hooks(d)
he = h["gate-sdd-fast-check"]["PostToolUse"][0]
check("kept-inner", rc == 0 and len(he["hooks"]) == 2 and he["hooks"][1]["command"] == "echo second" and he.get("note") == "ours" and h["gate-sdd-fast-check"]["enabled"] is True, f"{rc} {out[-300:]} {json.dumps(he)[:200]}")
o = render("v0.21", "true"); o["gate-sdd-fast-check"] = {"enabled": True, "PreToolUse": [{"matcher": "x", "hooks": [{"type": "command", "command": "sh mine.sh"}]}]}
d = project(o); rc, out = run(d, "--write", "--hooks-json")
check("own-fast-group", rc == 1 and "gate-sdd-fast-check" in out and hooks(d) == o, f"{rc} {out[-300:]}")
# A symlinked hooks file with copies pending: nothing written, and the reason is the link.
d = project(render("v0.38", "true")); (d / ".agents/hooks/harness-checks.sh").unlink()
real = d / "real-hooks.json"; (d / ".agents/hooks.json").rename(real); (d / ".agents/hooks.json").symlink_to(real)
rc, out = run(d, "--write", "--hooks-json")
check("symlink-hooks", rc == 3 and "symlink" in out and "accept its proposal" not in out and not (d / ".agents/hooks/harness-checks.sh").exists(), f"{rc} {out[-300:]}")
print(" ".join(f"{k}={v}" for k, v in res.items()))
