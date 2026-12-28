import json, os, pathlib, shutil, subprocess
ROOT = pathlib.Path(os.environ["ROOT"]); TMP = pathlib.Path(os.environ["TMP"])
UP = ROOT / "assets" / "upgrade-install.py"
table = json.loads((ROOT / "assets" / "shipped-texts.json").read_text())
tpl_text = (ROOT / "hooks" / "templates" / "antigravity.hooks.json").read_text()
def render_hooks():
    def walk(v):
        if isinstance(v, dict): return {k: walk(x) for k, x in v.items()}
        if isinstance(v, list): return [walk(x) for x in v]
        if isinstance(v, str): return v.replace("{{HOOKS_DIR}}", ".agents/hooks").replace("{{FAST_CHECK}}", "true")
        return v
    return json.dumps(walk(json.loads(tpl_text)), indent=2) + "\n"
seq = [0]
def ag_project(with_hooks=True):
    seq[0] += 1; d = TMP / f"rv-{seq[0]}"; d.mkdir(parents=True)
    if with_hooks:
        (d / ".agents" / "hooks").mkdir(parents=True)
        for rel, src in table["copy_set"].items():
            p = d / rel; p.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(ROOT / src, p)
        (d / ".agents" / "hooks.json").write_text(render_hooks())
    subprocess.run(["git", "init", "-q", "-b", "main", str(d)], check=True)
    return d
def run(d, *a):
    r = subprocess.run(["python3", "-O", str(UP), "--project", str(d), *a], capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr
def split_after_close(raw):
    pos = 5 if raw.startswith(b"---\r\n") else 4
    while pos < len(raw):
        nl = raw.find(b"\n", pos)
        end = len(raw) if nl == -1 else nl + 1
        line = raw[pos:end]
        s = line[:-2] if line.endswith(b"\r\n") else (line[:-1] if line.endswith(b"\n") else line)
        if s == b"---":
            return raw[:pos], raw[end:]
        pos = end
    raise AssertionError("no closing ---")
res = {}
skips = []
def check(name, cond, why=""):
    res[name] = "ok" if cond else f"no({why})"

# 1. Shipped reference reviewer + custom body + rules/lock + mode + unrelated agent + Claude Code copy.
d = ag_project()
ag_agents = d / ".agents" / "agents"; cc_agents = d / ".claude" / "agents"
ag_agents.mkdir(parents=True, exist_ok=True); cc_agents.mkdir(parents=True, exist_ok=True)
shutil.copytree(ROOT / "reviewers" / "python-reviewer", ag_agents / "python-reviewer")
custom_note = b"\n## Project notes\n\n- Custom rule note with UTF-8 \xe2\x80\x94 untouched.\n"
orig_rev = (ROOT / "reviewers" / "python-reviewer.md").read_bytes() + custom_note
rev_path = ag_agents / "python-reviewer.md"; rev_path.write_bytes(orig_rev); os.chmod(rev_path, 0o640)
_, orig_body = split_after_close(orig_rev)
other_bytes = b"---\nname: other-helper\ndescription: Unrelated helper\nnested:\n  keep: true\n---\n# helper\n"
(ag_agents / "other-helper.md").write_bytes(other_bytes)
(cc_agents / "python-reviewer.md").write_bytes(orig_rev)
lock_before = (ag_agents / "python-reviewer" / "rules-lock.json").read_bytes()
rc, out, err = run(d)
ok_dry = rc == 3 and "shipped  .agents/agents/python-reviewer.md" in out and rev_path.read_bytes() == orig_rev
rc2, out2, err2 = run(d, "--write")
after_rev = rev_path.read_bytes()
fm_bytes, body_after = split_after_close(after_rev)
fm_text = fm_bytes.decode("utf-8")
rc3, out3, err3 = run(d)
check(
    "shipped-ref",
    ok_dry
    and rc2 == 0
    and "subagent: true\n" in fm_text
    and "mainAgent: false\n" in fm_text
    and "tools: [read_file, run_command, manage_task]\n" in fm_text
    and "model:" not in fm_text
    and body_after == orig_body
    and (rev_path.stat().st_mode & 0o777) == 0o640
    and (ag_agents / "python-reviewer" / "rules-lock.json").read_bytes() == lock_before
    and (ag_agents / "other-helper.md").read_bytes() == other_bytes
    and (cc_agents / "python-reviewer.md").read_bytes() == orig_rev
    and rc3 == 0
    and "current  .agents/agents/python-reviewer.md" in out3
    and "nothing to upgrade" in out3,
    f"dry={ok_dry} rc2={rc2} out2={out2[-250:]} err2={err2[-200:]} rc3={rc3} out3={out3[-200:]}",
)
# Save rewritten agent for optional `agy plugin validate --strict` check in shell below.
(TMP / "rv-rendered-agent.md").write_bytes(after_rev)

# 2. Rendered _template without `model: inherit`, CRLF, discovered via `- Reviewer:` alone with no hooks.
d2 = ag_project(with_hooks=False)
(d2 / ".steering").mkdir(); (d2 / ".steering" / "tech.md").write_text("- Reviewer: rust-reviewer\n")
(d2 / ".agents" / "agents").mkdir(parents=True)
tpl_raw = (ROOT / "reviewers" / "_template" / "reviewer.md").read_text()
tpl_rendered = (
    tpl_raw.replace("{{REVIEWER_NAME}}", "rust-reviewer")
    .replace("{{LANGUAGE}}", "Rust")
    .replace("model: inherit\n", "")
    .replace("\n", "\r\n")
).encode("utf-8")
_, tpl_body = split_after_close(tpl_rendered)
r2 = d2 / ".agents" / "agents" / "rust-reviewer.md"; r2.write_bytes(tpl_rendered)
rc, out, err = run(d2, "--write")
fm2, body2 = split_after_close(r2.read_bytes())
check(
    "template-crlf-reviewer-only",
    rc == 0
    and b'name: "rust-reviewer"\r\n' in fm2
    and b"subagent: true\r\nmainAgent: false\r\ntools: [read_file, run_command, manage_task]\r\n" in fm2
    and body2 == tpl_body,
    f"rc={rc} out={out[-200:]} err={err[-200:]}",
)

# 3. Block-sequence `tools:` and optional `model: inherit` already compliant -> `current`.
d3 = ag_project()
(d3 / ".steering").mkdir(); (d3 / ".steering" / "tech.md").write_text("- Reviewer: block-rev\n")
(d3 / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
block_bytes = (
    b"---\nname: block-rev\ndescription: Block list reviewer\nsubagent: true\nmainAgent: false\n"
    b"model: inherit\ntools:\n  - read_file\n  - run_command\n  - manage_task\n---\n\n# block-rev\n"
)
(d3 / ".agents" / "agents" / "block-rev.md").write_bytes(block_bytes)
rc, out, err = run(d3)
check(
    "current-block-seq",
    rc == 0 and "current  .agents/agents/block-rev.md" in out and "nothing to upgrade" in out
    and (d3 / ".agents" / "agents" / "block-rev.md").read_bytes() == block_bytes,
    f"rc={rc} out={out[-200:]}",
)

# 4. Claude Code-only with `- Reviewer:` and unrelated-only `.agents/agents/other.md` -> no `.agents` write / exit 4.
dcc = ag_project(with_hooks=False)
(dcc / ".steering").mkdir(); (dcc / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(dcc / ".claude" / "agents" / "python-reviewer" / "rules").mkdir(parents=True)
(dcc / ".claude" / "agents" / "python-reviewer.md").write_bytes(orig_rev)
rc_cc, out_cc, _ = run(dcc, "--write")
dunrel = ag_project(with_hooks=False)
(dunrel / ".agents" / "agents").mkdir(parents=True)
(dunrel / ".agents" / "agents" / "other-helper.md").write_bytes(other_bytes)
rc_un, out_un, _ = run(dunrel, "--write")
check(
    "isolation",
    rc_cc == 4 and not (dcc / ".agents").exists()
    and (dcc / ".claude" / "agents" / "python-reviewer.md").read_bytes() == orig_rev
    and rc_un == 4 and (dunrel / ".agents" / "agents" / "other-helper.md").read_bytes() == other_bytes,
    f"cc={rc_cc}:{out_cc[-120:]} un={rc_un}:{out_un[-120:]}",
)

# 5. Edited frontmatter: unified diff in report, kept on `--write`, frontmatter-only rewritten on `--replace`.
ded = ag_project()
(ded / ".steering").mkdir(); (ded / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(ded / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
edited_rev = (
    b"---\nname: python-reviewer\ndescription: Custom edited tools\n"
    b"tools: [read_file, view_file, run_command]\ncommandExecutionPolicy: sandbox\n---\n"
    + orig_body
)
ep = ded / ".agents" / "agents" / "python-reviewer.md"; ep.write_bytes(edited_rev)
rc_r, out_r, _ = run(ded)
rc_w, out_w, _ = run(ded, "--write")
kept_unchanged = ep.read_bytes() == edited_rev
rc_rep, out_rep, err_rep = run(ded, "--write", "--replace", ".agents/agents/python-reviewer.md")
fm_ep, body_ep = split_after_close(ep.read_bytes())
check(
    "edited-and-replace",
    rc_r == 3
    and "edited   .agents/agents/python-reviewer.md" in out_r
    and "-tools: [read_file, view_file, run_command]" in out_r
    and "+tools: [read_file, run_command, manage_task]" in out_r
    and rc_w == 3
    and "1 edit(s) kept, set mixed" in out_w
    and "--replace .agents/agents/python-reviewer.md" in out_w
    and kept_unchanged
    and rc_rep == 0
    and b"tools: [read_file, run_command, manage_task]\n" in fm_ep
    and b"commandExecutionPolicy" not in fm_ep
    and body_ep == orig_body,
    f"r={rc_r} w={rc_w} kept={kept_unchanged} rep={rc_rep} err={err_rep[-150:]} out_w={out_w[-200:]}",
)

# 6. Symlinks on `.agents/agents/<name>.md` and `.agents/agents`: reported as questions, never written through.
dsl = ag_project()
(dsl / ".steering").mkdir(); (dsl / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(dsl / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
real_f = TMP / "rv-real-file.md"; real_f.write_bytes(orig_rev)
(dsl / ".agents" / "agents" / "python-reviewer.md").symlink_to(real_f)
rc_sl1, out_sl1, _ = run(dsl, "--write")
dsl2 = ag_project()
(dsl2 / ".steering").mkdir(); (dsl2 / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
real_dir = TMP / "rv-real-agents"; real_dir.mkdir()
(real_dir / "python-reviewer.md").write_bytes(orig_rev)
(dsl2 / ".agents" / "agents").symlink_to(real_dir)
rc_sl2, out_sl2, _ = run(dsl2, "--write")
check(
    "symlinks",
    rc_sl1 == 3 and "python-reviewer.md is a symlink" in out_sl1 and real_f.read_bytes() == orig_rev
    and rc_sl2 == 3 and ".agents/agents is a symlink" in out_sl2 and (real_dir / "python-reviewer.md").read_bytes() == orig_rev,
    f"sl1={rc_sl1}:{out_sl1[-150:]} sl2={rc_sl2}:{out_sl2[-150:]}",
)

# 7. Refusals: unsafe `- Reviewer:`, non-regular path, malformed/unrendered frontmatters, unreadable paths.
bad_ref = []
for label, rval in [
    ("slash", "sub/python-reviewer"),
    ("backslash", "sub\\python-reviewer"),
    ("dotdot", ".."),
    ("dotdot-sub", "../escape"),
    ("shared", "_shared"),
    ("template", "_template"),
]:
    dr = ag_project(); (dr / ".steering").mkdir()
    (dr / ".steering" / "tech.md").write_text(f"- Reviewer: {rval}\n")
    rc, o, e = run(dr)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"rev-{label}:{rc}")
# Non-regular `.agents/agents/python-reviewer.md` (directory).
ddir = ag_project(); (ddir / ".steering").mkdir()
(ddir / ".steering" / "tech.md").write_text("- Reviewer: python-reviewer\n")
(ddir / ".agents" / "agents" / "python-reviewer.md").mkdir(parents=True)
rc, o, e = run(ddir)
if rc != 1 or "Traceback" in o + e:
    bad_ref.append(f"non-regular:{rc}")
for label, content in [
    ("no-open", b"name: x\ndescription: y\n---\n"),
    ("no-close", b"---\nname: x\ndescription: y\ntools: Read, Grep, Glob, Bash\n"),
    ("missing-name", b"---\ndescription: y\ntools: Read, Grep, Glob, Bash\n---\n"),
    ("empty-desc", b'---\nname: x\ndescription: ""\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("unrendered-name", b'---\nname: "{{REVIEWER_NAME}}"\ndescription: "ok"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("unrendered-desc", b'---\nname: "rust-reviewer"\ndescription: "Strict {{LANGUAGE}} reviewer"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("dup-key", b"---\nname: x\ndescription: y\ntools: a\ntools: b\n---\n"),
    ("tab-indent", b"---\nname: x\ndescription: y\ntools:\n\t- read_file\n---\n"),
    ("nested-map", b"---\nname: x\ndescription: y\nextra:\n  nested: 1\n---\n"),
    ("flow-map", b"---\nname: x\ndescription: y\ntools: {a: 1}\n---\n"),
    ("bad-line", b"---\nname: x\ndescription: y\nnot a key value line\n---\n"),
    ("bad-unicode-max", b'---\nname: x\ndescription: "\\Uffffffff"\ntools: Read, Grep, Glob, Bash\n---\n'),
    ("bad-surrogate", b'---\nname: x\ndescription: "\\ud800"\ntools: Read, Grep, Glob, Bash\n---\n'),
]:
    dm = ag_project(); (dm / ".steering").mkdir()
    (dm / ".steering" / "tech.md").write_text("- Reviewer: x\n")
    (dm / ".agents" / "agents").mkdir(parents=True, exist_ok=True)
    (dm / ".agents" / "agents" / "x.md").write_bytes(content)
    rc, o, e = run(dm)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"fm-{label}:{rc}:{e[-80:]}")
# Unreadable `.steering/tech.md` and `.agents/agents/`.
du1 = ag_project(); (du1 / ".steering").mkdir()
tpath = du1 / ".steering" / "tech.md"; tpath.write_text("- Reviewer: x\n"); os.chmod(tpath, 0)
if os.access(tpath, os.R_OK):
    skips.append("upgrade-reviewer/unreadable-tech-md|permissions not enforced here (running as root?)")
else:
    rc, o, e = run(du1)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"unread-tech:{rc}")
os.chmod(tpath, 0o644)
du2 = ag_project(); adir = du2 / ".agents" / "agents"; adir.mkdir(parents=True, exist_ok=True); os.chmod(adir, 0)
if os.access(adir, os.R_OK):
    skips.append("upgrade-reviewer/unreadable-agents-dir|permissions not enforced here (running as root?)")
else:
    rc, o, e = run(du2)
    if rc != 1 or "Traceback" in o + e:
        bad_ref.append(f"unread-agents:{rc}")
os.chmod(adir, 0o755)
check("refusals", not bad_ref, "; ".join(bad_ref))
(TMP / "rv-skips").write_text("\n".join(skips) + ("\n" if skips else ""))
print(" ".join(f"{k}={v}" for k, v in res.items()))
