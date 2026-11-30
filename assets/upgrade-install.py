#!/usr/bin/env python3
"""Report, and on request write, what a re-run of `init` changes in an Antigravity install (#343).

On Antigravity `init` copies the gates and the harness checks into `.agents/hooks/` and renders
`.agents/hooks.json` from the plugin's template, so a fix the plugin ships reaches an existing
install only when `init` runs again. This script is that re-run's deterministic half. It reads
`assets/shipped-texts.json`, the plugin's table of every text each copied file has had on the
default branch, and sorts each copy into one of four classes:

  current   its text is the plugin's current text
  shipped   its text is an earlier text of this plugin, so it is replaced
  missing   it is absent, so it is added
  edited    its text is one this plugin never shipped: the project's edit, replaced only when named

It reports and writes nothing unless `--write` is given, and it writes only what the report
proposes and the answers allow: an `edited` copy only with `--replace <path>`, the hooks file
only with `--hooks-json`. The copies and the hooks file are one unit: the copies are written
only when the hooks file will be current after the run, because a refreshed gate under an older
hooks file runs with that file's `timeout`s (`skills/init/SKILL.md:77`).

Targets are read from the disk, never assumed. Antigravity is a target when `.agents/hooks.json`
or `.agents/hooks/` exists. A reviewer contract copy is classified wherever `init` put one, and an
SDD reviewer in `.agents/agents/` has its YAML frontmatter checked and rewritten for Antigravity
with its body and rulebook untouched (#362). A pre-0.41.0 install's `scripts/` guards are
classified and reported, and never written: #340's migration removes them. With no target the
script says `no install` (exit 4), unless `--install` asks it to make an Antigravity install.

Exit codes: 0 nothing to upgrade or all applied; 3 changes or questions pending; 4 no install;
1 a refusal (not a repository, the plugin's own tree, an unreadable file, a stale table, a write
that failed part-way). A refusal is never 0. With more than one `--project` it reports on each,
writes nothing, and exits with the worst code: 1 over 3 over 4 over 0.

Python 3 stdlib only. It runs from the plugin directory `init` installs from.
"""

import argparse
import difflib
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

PLUGIN = pathlib.Path(__file__).resolve().parent.parent
TABLE = PLUGIN / "assets" / "shipped-texts.json"
TEMPLATE = PLUGIN / "hooks" / "templates" / "antigravity.hooks.json"
HOOKS_JSON = ".agents/hooks.json"
HOOKS_DIR = ".agents/hooks"
AGENTS_DIR = ".agents/agents"
STEERING_TECH = ".steering/tech.md"
QUALITY_GATE = ".agents/hooks/quality-gate.sh"
CLAUDE_REVIEWER_TOOLS = "Read, Grep, Glob, Bash"
ANTIGRAVITY_REVIEWER_TOOLS = ("read_file", "run_command", "manage_task")
HARNESS_CHECKS = (
    "check-steering-anchors.sh",
    "check-locks.py",
    "check-document-set.py",
    "check-document-cascade.py",
)
EXIT_OK, EXIT_REFUSED, EXIT_PENDING, EXIT_NO_INSTALL = 0, 1, 3, 4
WORST = (EXIT_REFUSED, EXIT_PENDING, EXIT_NO_INSTALL, EXIT_OK)


class Refusal(Exception):
    """A state the script will not judge: it names the path and why, and exits 1."""


def sha(data):
    return hashlib.sha256(data).hexdigest()


def load_table():
    try:
        table = json.loads(TABLE.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise Refusal(f"the plugin's table {TABLE} cannot be read: {e}") from e
    current = {}
    sources = (
        set(table["copy_set"].values())
        | {table["contract"]["source"]}
        | set(table["legacy_guards"].values())
    )
    for src in sorted(sources):
        try:
            h = sha((PLUGIN / src).read_bytes())
        except OSError as e:
            raise Refusal(f"the plugin's {src} cannot be read: {e}") from e
        if h not in table["texts"].get(src, []):
            raise Refusal(
                f"the plugin's table is stale: {src}'s text is not in {TABLE.name}, "
                "so it cannot tell a text this plugin shipped from an edit. "
                "Reinstall the plugin from a release or a clean clone."
            )
        current[src] = h
    try:
        tpl = sha(TEMPLATE.read_bytes())
    except OSError as e:
        raise Refusal(f"the plugin's template {TEMPLATE} cannot be read: {e}") from e
    if tpl not in table["templates"]:
        raise Refusal(
            "the plugin's table is stale: hooks/templates/antigravity.hooks.json's text is not in "
            f"{TABLE.name}. Reinstall the plugin from a release or a clean clone."
        )
    return table, current


def project_root(arg):
    path = pathlib.Path(arg)
    if not path.is_dir():
        raise Refusal(f"{arg} is not a directory")
    r = subprocess.run(
        ["git", "-C", str(path), "rev-parse", "--show-toplevel"], capture_output=True, text=True
    )
    if r.returncode != 0:
        raise Refusal(f"{arg} is not inside a git repository, so there is no project to upgrade")
    root = pathlib.Path(r.stdout.strip()).resolve()
    if root == PLUGIN or PLUGIN in root.parents:
        raise Refusal(f"{root} is the plugin's own tree, not a project it installed into")
    return root


def classify(root, rel, src, table, current):
    """One copy's class: (class, detail). Raises Refusal for a state it will not judge."""
    path = root / rel
    link = link_on_path(root, rel)
    if link:
        return "symlink", link[1] if link[0] == rel else f"{link[0]} -> {link[1]}"
    if not os.path.lexists(path):
        return "missing", None
    if not path.is_file():
        raise Refusal(f"{rel} is not a regular file, so its text cannot be read")
    try:
        data = path.read_bytes()
    except OSError as e:
        raise Refusal(f"{rel} cannot be read: {e}") from e
    h = sha(data)
    if h == current[src]:
        return "current", None
    if h in table["texts"].get(src, []):
        return "shipped", None
    return "edited", data


def render(template_text, fast_check):
    """The template with its two placeholders substituted in the parsed structure, never in text."""

    def walk(v):
        if isinstance(v, dict):
            return {k: walk(x) for k, x in v.items()}
        if isinstance(v, list):
            return [walk(x) for x in v]
        if isinstance(v, str):
            return v.replace("{{HOOKS_DIR}}", HOOKS_DIR).replace("{{FAST_CHECK}}", fast_check)
        return v

    return walk(json.loads(template_text))


def dump(obj):
    return json.dumps(obj, indent=2, ensure_ascii=False, allow_nan=False) + "\n"


class NotStrictJSON(ValueError):
    """Text Python's reader takes and JSON does not: NaN, an infinite number, a repeated key."""


def strict_loads(text):
    """Parse as JSON proper. Python's reader also takes NaN and Infinity, turns 1e400 into an
    infinity it would write back, and keeps the last of two equal keys where gate_hook_switches
    reads both; a hooks file holding any of them is not one Antigravity loads."""

    def constant(name):
        raise NotStrictJSON(f"{name}, which is not JSON")

    def number(literal):
        v = float(literal)
        if v != v or v in (float("inf"), float("-inf")):
            raise NotStrictJSON(f"{literal}, which overflows to infinity and is not JSON")
        return v

    def pairs(items):
        out = {}
        for k, v in items:
            if k in out:
                raise NotStrictJSON(f'the key "{k}" twice in one object')
            out[k] = v
        return out

    return json.loads(text, parse_constant=constant, parse_float=number, object_pairs_hook=pairs)


def link_on_path(root, rel):
    """The first symlink on the way from the project root to `rel`, the file itself included, as
    (its path, its target), or None. Anything under a link would be written somewhere else."""
    p = root
    for part in pathlib.PurePosixPath(rel).parts:
        p = p / part
        if p.is_symlink():
            return str(p.relative_to(root)), os.readlink(p)
    return None


GATES = {
    "quality-gate.sh": "quality",
    "review-gate.sh": "review",
    "steering-digest-antigravity.sh": "digest",
}
FAST_GROUP = "gate-sdd-fast-check"


def hooks_of(entry):
    """An entry's hook dicts: a tool event nests them under `hooks`, the others are flat."""
    if not isinstance(entry, dict):
        return []
    inner = entry.get("hooks")
    return [h for h in inner if isinstance(h, dict)] if isinstance(inner, list) else [entry]


def entry_key(event, entry):
    """What an entry runs: a gate or the digest by the script its command names, else the fast
    check by being a PostToolUse entry. Entries are aligned by this, never by position."""
    for h in hooks_of(entry):
        cmd = h.get("command", "")
        for script, key in GATES.items():
            if isinstance(cmd, str) and script in cmd:
                return key
    return "fast" if event == "PostToolUse" else None


def slots(obj):
    """(group, event, key) to (index, entry), for the first entry of each key in each list."""
    out = {}
    for g, group in obj.items():
        if not isinstance(group, dict):
            continue
        for ev, entries in group.items():
            if not isinstance(entries, list):
                continue
            for i, e in enumerate(entries):
                k = entry_key(ev, e)
                if k and (g, ev, k) not in out:
                    out[(g, ev, k)] = (i, e)
    return out


def capture(pattern, cmd):
    """The fast check inside `cmd`, read through the template's envelope `pattern`, or None."""
    if not isinstance(cmd, str):
        return None
    head, _, tail = pattern.replace("{{HOOKS_DIR}}", HOOKS_DIR).partition("{{FAST_CHECK}}")
    m = re.fullmatch(re.escape(head) + "(.*)" + re.escape(tail), cmd, re.S)
    return m.group(1) if m else None


def fit(template, project):
    """How `template` explains `project`: a dict, or None when a gate's entry has no place in it.

    Every value the template owns is compared: equal, captured by `{{FAST_CHECK}}`, or recorded
    as a difference. A template-owned entry the project lacks is recorded as deleted. The score
    is what the fit leaves unexplained, so the template that wrote a file scores lowest."""
    tslots, pslots = slots(template), slots(project)
    deleted = [s for s in tslots if s not in pslots]
    if any(s[2] in ("quality", "review") for s in deleted):
        return None
    diffs, fast, fast_cmd, edited_gates = [], None, None, []
    for s, (_ti, te) in tslots.items():
        if s not in pslots:
            continue
        _pi, pe = pslots[s]
        if "matcher" in te and pe.get("matcher") != te["matcher"]:
            diffs.append((s, "matcher"))
        th, ph = hooks_of(te), hooks_of(pe)
        if not ph:
            diffs.append((s, "shape"))
            continue
        for key, tval in th[0].items():
            pval = ph[0].get(key)
            if key == "command" and s[2] == "fast":
                fast_cmd = pval
                fast = capture(tval.replace("{{HOOKS_DIR}}", HOOKS_DIR), pval)
                if fast is None:
                    diffs.append((s, "command"))
            elif key == "command":
                if pval != tval.replace("{{HOOKS_DIR}}", HOOKS_DIR):
                    diffs.append((s, "command"))
                    edited_gates.append(s[2])
            elif pval != tval:
                diffs.append((s, key))
    for g, group in template.items():
        pg = project.get(g)
        if isinstance(pg, dict) and pg.get("enabled") is not group.get("enabled"):
            diffs.append(((g, None, None), "enabled"))
    # An entry the project runs under a key the template owns, in a place the template does not
    # carry, is unexplained by it: the untagged cd-only template has no PreInvocation, so without
    # this a v0.21.0 render's digest entry would read as the project's and the two would tie.
    unexplained = [s for s in pslots if s not in tslots and s[0] in template]
    return {
        "score": len(diffs) + len(unexplained) + 100 * len(deleted),
        "diffs": diffs,
        "deleted": deleted,
        "fast": fast,
        "fast_cmd": fast_cmd,
        "edited_gates": edited_gates,
        "tslots": tslots,
        "pslots": pslots,
    }


def identify(project, templates):
    """The (sha, template, fit) that wrote `project`, or None when no single template fits best."""
    fits = []
    for k, text in templates.items():
        tpl = json.loads(text)
        f = fit(tpl, project)
        if f is not None:
            fits.append((f["score"], k, tpl, f))
    if not fits:
        return None, "fits no template this plugin shipped since v0.2.3"
    fits.sort(key=lambda x: x[0])
    if len(fits) > 1 and fits[0][0] == fits[1][0]:
        return None, f"fits two templates equally ({fits[0][1][:12]} and {fits[1][1][:12]})"
    _score, k, tpl, f = fits[0]
    return (k, tpl, f), None


def merge_project_values(cur, project, tpl, f, args, out):
    """Carry what the project chose onto the current template's rendering `cur`."""
    # A project group bearing a name the current template uses, on a file whose template did not
    # use it, cannot be told from the plugin's own group: merging would replace it.
    for g in cur:
        if g not in tpl and g in project:
            raise Refusal(
                f"{HOOKS_JSON} has a group of its own named {g!r}, a name this plugin's current "
                "template now uses; rename that group, then run again"
            )
    cslots = slots(cur)
    # The fast check's matcher, where it differs from the identifying template's own.
    tfast = [s for s in f["tslots"] if s[2] == "fast"]
    cfast = [s for s in cslots if s[2] == "fast"]
    if tfast and cfast and tfast[0] in f["pslots"]:
        pm = f["pslots"][tfast[0]][1].get("matcher")
        tm = f["tslots"][tfast[0]][1].get("matcher")
        if pm is not None and pm != tm:
            cslots[cfast[0]][1]["matcher"] = pm
    # Keys the project added to a template-owned hook are kept.
    for s, (_ti, te) in f["tslots"].items():
        if s not in f["pslots"]:
            continue
        cs = [c for c in cslots if c[2] == s[2] and (c[1] == s[1])]
        if not cs:
            continue
        pe, ce = f["pslots"][s][1], cslots[cs[0]][1]
        th, ph, ch = hooks_of(te), hooks_of(pe), hooks_of(ce)
        if th and ph and ch:
            for key, val in ph[0].items():
                if key not in th[0]:
                    ch[0][key] = val
        # And keys beside the matcher, and hooks after the first in a nested entry.
        if "hooks" in te and "hooks" in pe and "hooks" in ce:
            for key, val in pe.items():
                if key not in te:
                    ce[key] = val
            ce["hooks"].extend(ph[1:])
    # Every entry the template does not own is the project's, kept where it stood.
    owned = {(s[0], s[1], f["pslots"][s][0]) for s in f["tslots"] if s in f["pslots"]}
    for g, group in project.items():
        if not isinstance(group, dict):
            continue
        if g not in tpl:
            cur.setdefault(g, group)
            continue
        for ev, entries in group.items():
            if not isinstance(entries, list):
                if ev != "enabled" and ev not in tpl[g]:
                    cur.setdefault(g, {})[ev] = entries
                continue
            first_owned = min([i for (og, oe, i) in owned if og == g and oe == ev], default=None)
            for i, e in enumerate(entries):
                if (g, ev, i) in owned:
                    continue
                target = cur.setdefault(g, {"enabled": True}).setdefault(ev, [])
                if first_owned is not None and i < first_owned:
                    target.insert(i, e)
                else:
                    target.append(e)
    # The fast-check group's `enabled`, where the identifying template had that group.
    pfast = project.get(FAST_GROUP)
    if FAST_GROUP in tpl and isinstance(pfast, dict) and FAST_GROUP in cur and "enabled" in pfast:
        cur[FAST_GROUP]["enabled"] = pfast["enabled"]
    gate_group = "gate-sdd"
    off = gate_group in project and project[gate_group].get("enabled") is not True
    if off and FAST_GROUP not in tpl:
        if args.fast_check_enabled is None:
            out["blocking"].append(
                f"{HOOKS_JSON}: its one `gate-sdd` group has `enabled` false, which switched the "
                "gates and the fast check off together. The proposal turns the gates on and the "
                "fast check off; answer with --fast-check-enabled true|false"
            )
        if FAST_GROUP in cur:
            cur[FAST_GROUP]["enabled"] = args.fast_check_enabled == "true"
    elif off:
        out["asks"].append(
            f"{HOOKS_JSON}: the gate-sdd group is switched off, so neither gate runs; "
            "the proposal switches it back on"
        )
    if args.fast_check_enabled is not None and FAST_GROUP in cur:
        cur[FAST_GROUP]["enabled"] = args.fast_check_enabled == "true"


def check_proposal(obj):
    """No group running a gate or the digest is off, both gates run, and no placeholder is left."""
    running = set()
    for g, group in obj.items():
        if not isinstance(group, dict):
            continue
        keys = {
            entry_key(ev, e)
            for ev, entries in group.items()
            if isinstance(entries, list)
            for e in entries
        } & {"quality", "review", "digest"}
        if keys and group.get("enabled") is not True:
            raise Refusal(f"the proposal for {HOOKS_JSON} would leave the group {g!r} switched off")
        running |= keys
    if not {"quality", "review"} <= running:
        raise Refusal(f"the proposal for {HOOKS_JSON} would not run both gates")
    text = dump(obj)
    if "{{FAST_CHECK}}" in text or "{{HOOKS_DIR}}" in text:
        raise Refusal(f"the proposal for {HOOKS_JSON} still holds a placeholder")


TOOL_EVENTS = {"PreToolUse", "PostToolUse"}


def malformed(project):
    """Refuse a hooks file in a shape Antigravity rejects. Its schema is mixed: a tool event
    nests its entries as {matcher, hooks: [...]}, every other event is flat {type, command}
    (`docs/verified.md`, `scripts/check-manifests.py`), and one entry of the wrong form makes it
    drop the whole file, so carrying one into a proposal, or calling such a file current, would
    leave every gate off while this script reported success."""

    def refuse(where, what):
        raise Refusal(
            f"{HOOKS_JSON} holds {what} at {where}, and Antigravity rejects the whole file "
            "for one; fix it by hand first"
        )

    for g, group in project.items():
        if not isinstance(group, dict):
            refuse(g, "a group that is not an object")
        for ev, entries in group.items():
            if ev == "enabled":
                continue
            if not isinstance(entries, list):
                refuse(f"{g}.{ev}", "an event whose value is not a list")
            for i, e in enumerate(entries):
                where = f"{g}.{ev}[{i}]"
                if not isinstance(e, dict):
                    refuse(where, "an entry that is not an object")
                inner = e.get("hooks")
                if ev in TOOL_EVENTS:
                    if not (
                        isinstance(inner, list)
                        and inner
                        and all(isinstance(h, dict) for h in inner)
                    ):
                        refuse(where, "a tool-event entry without a nested list of hook objects")
                    if not isinstance(e.get("matcher"), str):
                        refuse(where, "a tool-event entry without a matcher")
                    hooks = inner
                elif "hooks" in e:
                    refuse(where, "a nested entry under an event that takes the flat form")
                else:
                    hooks = [e]
                # The rejection docs/verified.md records: a command hook must specify 'command'.
                # Shapes whose handling is not recorded are refused rather than guessed at: a
                # type other than command, an empty hooks list and a missing matcher (#343).
                for h in hooks:
                    cmd = h.get("command")
                    if not (isinstance(cmd, str) and cmd.strip()):
                        refuse(where, "a hook with no command")
                    if h.get("type") != "command":
                        refuse(where, "a hook whose type is not command")


def hooks_plan(root, args, table):
    """The hooks file's state, its proposal, and what must be answered before it is written.

    `blocking` questions need a flag's answer; `asks` are settled by accepting the proposal; an
    edited gate entry also needs --replace .agents/hooks.json."""
    template_text = TEMPLATE.read_text(encoding="utf-8")
    path = root / HOOKS_JSON
    out = {"blocking": [], "asks": [], "notes": [], "needs_replace": False, "old": None}
    link = link_on_path(root, HOOKS_JSON)
    if link:
        target = link[1] if link[0] == HOOKS_JSON else f"{link[0]} -> {link[1]}"
        out.update(state="symlink", target=target)
        return out
    if not os.path.lexists(path):
        if args.fast_check is None:
            out["blocking"].append(
                f"{HOOKS_JSON} is missing: name its fast check with --fast-check"
            )
        out.update(state="missing", proposal=render(template_text, args.fast_check or "true"))
        check_proposal(out["proposal"])
        return out
    try:
        old_text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError) as e:
        raise Refusal(f"{HOOKS_JSON} cannot be read: {e}") from e
    out["old"] = old_text
    try:
        project = strict_loads(old_text)
        if not isinstance(project, dict):
            raise ValueError("not an object")
    except NotStrictJSON as e:
        raise Refusal(
            f"{HOOKS_JSON} holds {e}, and Antigravity rejects the whole file for it; "
            "fix it by hand first"
        ) from e
    except ValueError:
        project = None
    if project is not None:
        malformed(project)
        try:
            json.dumps(project, ensure_ascii=False).encode("utf-8")
        except UnicodeEncodeError as e:
            raise Refusal(
                f"{HOOKS_JSON} holds a string that cannot be written as UTF-8 (a lone surrogate); "
                "fix it by hand first"
            ) from e
    found, why = (
        (None, f"{HOOKS_JSON} is not JSON")
        if project is None
        else identify(project, table["templates"])
    )
    if found is None:
        if args.fast_check is None:
            out["blocking"].append(
                f"{why}, so no value of the project's can be placed in the current shape. "
                "The proposal is the current template; name the fast check with --fast-check"
            )
        cur = render(template_text, args.fast_check or "true")
        for g, group in (project or {}).items():
            if g not in ("gate-sdd", FAST_GROUP):
                cur.setdefault(g, group)
        out.update(state="proposal", proposal=cur, template=None)
        check_proposal(cur)
        return out
    k, tpl, f = found
    fast = f["fast"]
    if args.fast_check is not None:
        fast = args.fast_check
    elif fast is None and f["fast_cmd"] is not None:
        wrapped = [
            h["command"]
            for _s, (_i, e) in slots(render(template_text, f["fast_cmd"])).items()
            if _s[2] == "fast"
            for h in hooks_of(e)
        ]
        out["blocking"].append(
            f"{HOOKS_JSON}: its fast check does not fit the envelope of the template that wrote "
            f"the file, so it cannot be read out of it. Yours: {f['fast_cmd']}  Proposed: "
            f"{wrapped[0] if wrapped else f['fast_cmd']}  Answer with --fast-check <command>"
        )
        fast = f["fast_cmd"]
    elif fast is None:
        fast = "true"
    elif not fast.strip():
        out["notes"].append(f"{HOOKS_JSON}: an empty fast check, rendered as `true`")
        fast = "true"
    cur = render(template_text, fast)
    if f["edited_gates"]:
        out["needs_replace"] = True
        out["asks"].append(
            f"{HOOKS_JSON}: an edited gate entry ({', '.join(sorted(set(f['edited_gates'])))}): "
            "the proposal takes the template's command; "
            f"replace it only with --replace {HOOKS_JSON}"
        )
    for s in f["deleted"]:
        out["asks"].append(
            f"{HOOKS_JSON}: the template's {s[2]} entry in {s[0]}.{s[1]} was deleted; the proposal "
            "restores it (to keep the fast check off, answer --fast-check-enabled false)"
        )
    merge_project_values(cur, project, tpl, f, args, out)
    check_proposal(cur)
    if cur == project and not (out["blocking"] or out["asks"]):
        out.update(state="current")
        return out
    out.update(state="proposal", proposal=cur, template=k)
    return out


_YAML_ESCAPES = {
    "\\": "\\",
    '"': '"',
    "n": "\n",
    "r": "\r",
    "t": "\t",
    "/": "/",
    "0": "\0",
    "b": "\b",
    "f": "\f",
}


def _parse_yaml_scalar(raw_val, rel, lineno):
    """Parse one flat YAML scalar (quoted or plain) without PyYAML; refuse mappings/indicators."""
    if not raw_val:
        raise Refusal(f"{rel}: empty value in frontmatter on line {lineno}")
    if raw_val.startswith('"'):
        chars, i = [], 1
        while i < len(raw_val):
            ch = raw_val[i]
            if ch == "\\":
                i += 1
                if i >= len(raw_val):
                    raise Refusal(f"{rel}: unterminated string in frontmatter on line {lineno}")
                esc = raw_val[i]
                if esc in _YAML_ESCAPES:
                    chars.append(_YAML_ESCAPES[esc])
                elif esc in ("x", "u", "U"):
                    width = {"x": 2, "u": 4, "U": 8}[esc]
                    hex_part = raw_val[i + 1 : i + 1 + width]
                    code = (
                        int(hex_part, 16)
                        if len(hex_part) == width
                        and all(c in "0123456789abcdefABCDEF" for c in hex_part)
                        else -1
                    )
                    if code < 0 or code > 0x10FFFF or 0xD800 <= code <= 0xDFFF:
                        raise Refusal(
                            f"{rel}: invalid \\{esc} escape in frontmatter on line {lineno}"
                        )
                    chars.append(chr(code))
                    i += width
                else:
                    raise Refusal(
                        f"{rel}: unsupported escape \\{esc} in frontmatter on line {lineno}"
                    )
            elif ch == '"':
                tail = raw_val[i + 1 :].strip()
                if tail and not tail.startswith("#"):
                    raise Refusal(
                        f"{rel}: trailing text after string in frontmatter on line {lineno}"
                    )
                return "".join(chars)
            else:
                chars.append(ch)
            i += 1
        raise Refusal(f"{rel}: unterminated string in frontmatter on line {lineno}")
    if raw_val.startswith("'"):
        chars, i = [], 1
        while i < len(raw_val):
            if raw_val[i] == "'":
                if i + 1 < len(raw_val) and raw_val[i + 1] == "'":
                    chars.append("'")
                    i += 2
                    continue
                tail = raw_val[i + 1 :].strip()
                if tail and not tail.startswith("#"):
                    raise Refusal(
                        f"{rel}: trailing text after string in frontmatter on line {lineno}"
                    )
                return "".join(chars)
            chars.append(raw_val[i])
            i += 1
        raise Refusal(f"{rel}: unterminated string in frontmatter on line {lineno}")
    if raw_val[0] == "{":
        raise Refusal(
            f"{rel}: flow mapping or unquoted placeholder in frontmatter on line {lineno}"
        )
    if raw_val[0] in "|>*&!@`%":
        raise Refusal(
            f"{rel}: unsupported YAML indicator {raw_val[0]!r} in frontmatter on line {lineno}"
        )
    val = re.split(r"\s+#", raw_val, maxsplit=1)[0].rstrip()
    if re.search(r":(?:\s|$)", val):
        raise Refusal(f"{rel}: unquoted colon in frontmatter scalar on line {lineno}")
    if val in ("true", "True", "TRUE"):
        return True
    if val in ("false", "False", "FALSE"):
        return False
    if val in ("null", "Null", "NULL", "~"):
        return None
    return val


def _parse_yaml_flow_list(raw_val, rel, lineno):
    """Parse a flat YAML flow sequence `[a, b, c]`."""
    items_raw, cur = [], []
    in_single = in_double = escaped = False
    i = 1
    while i < len(raw_val):
        ch = raw_val[i]
        if in_double:
            cur.append(ch)
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_double = False
        elif in_single:
            cur.append(ch)
            if ch == "'":
                if i + 1 < len(raw_val) and raw_val[i + 1] == "'":
                    cur.append("'")
                    i += 1
                else:
                    in_single = False
        elif ch == '"':
            in_double = True
            cur.append(ch)
        elif ch == "'":
            in_single = True
            cur.append(ch)
        elif ch in "[{":
            raise Refusal(f"{rel}: nested collection in frontmatter list on line {lineno}")
        elif ch == "]":
            tail = raw_val[i + 1 :].strip()
            if tail and not tail.startswith("#"):
                raise Refusal(f"{rel}: trailing text after list in frontmatter on line {lineno}")
            last = "".join(cur).strip()
            if not items_raw and not last:
                return []
            if last:
                items_raw.append(last)
            return [_parse_yaml_scalar(item, rel, lineno) for item in items_raw]
        elif ch == ",":
            part = "".join(cur).strip()
            if not part:
                raise Refusal(f"{rel}: empty item in frontmatter list on line {lineno}")
            items_raw.append(part)
            cur = []
        else:
            cur.append(ch)
        i += 1
    raise Refusal(f"{rel}: unterminated '[' in frontmatter on line {lineno}")


def parse_reviewer_frontmatter(data, rel="<reviewer>"):
    """Split `data` at line 1's `---` and closing `---`, keeping the body as untouched bytes."""
    if data.startswith(b"---\r\n"):
        eol, pos = b"\r\n", 5
    elif data.startswith(b"---\n"):
        eol, pos = b"\n", 4
    else:
        raise Refusal(f"{rel}: missing YAML frontmatter opening '---' on line 1")
    idx = pos
    fm_end = body_start = None
    while idx < len(data):
        nl = data.find(b"\n", idx)
        next_idx = len(data) if nl == -1 else nl + 1
        line_bytes = data[idx:next_idx]
        stripped_b = (
            line_bytes[:-2]
            if line_bytes.endswith(b"\r\n")
            else (line_bytes[:-1] if line_bytes.endswith(b"\n") else line_bytes)
        )
        if stripped_b == b"---":
            fm_end, body_start = idx, next_idx
            break
        idx = next_idx
    if fm_end is None:
        raise Refusal(f"{rel}: unclosed YAML frontmatter (missing closing '---')")
    try:
        fm_text = data[pos:fm_end].decode("utf-8")
    except UnicodeDecodeError as e:
        raise Refusal(f"{rel}: frontmatter is not valid UTF-8: {e}") from e
    parsed, raw_lines = {}, {}
    seq_key = seq_indent = None
    for offset, raw_line in enumerate(fm_text.splitlines()):
        lineno = offset + 2
        ws = raw_line[: len(raw_line) - len(raw_line.lstrip(" \t"))]
        if "\t" in ws:
            raise Refusal(f"{rel}: tab indentation in YAML frontmatter on line {lineno}")
        stripped = raw_line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(ws)
        if stripped == "-" or stripped.startswith("- "):
            if seq_key is None:
                raise Refusal(f"{rel}: unexpected list item in frontmatter on line {lineno}")
            if seq_indent is None:
                seq_indent = indent
            elif indent != seq_indent:
                raise Refusal(
                    f"{rel}: inconsistent list indentation in frontmatter on line {lineno}"
                )
            if stripped == "-":
                raise Refusal(f"{rel}: empty list item in frontmatter on line {lineno}")
            item_str = stripped[2:].strip()
            if item_str.startswith("["):
                raise Refusal(f"{rel}: nested list in frontmatter on line {lineno}")
            if parsed[seq_key] is None:
                parsed[seq_key] = []
            parsed[seq_key].append(_parse_yaml_scalar(item_str, rel, lineno))
            continue
        if indent > 0:
            raise Refusal(
                f"{rel}: nested mapping or indented scalar in frontmatter on line {lineno}"
            )
        seq_key = seq_indent = None
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_-]*)\s*:(?:\s+(.*)|\s*)$", raw_line)
        if not m:
            raise Refusal(f"{rel}: unparseable frontmatter line {lineno}: {raw_line!r}")
        key = m.group(1)
        rest = (m.group(2) or "").strip()
        if key in parsed:
            raise Refusal(f"{rel}: duplicate frontmatter key {key!r} on line {lineno}")
        raw_lines[key] = raw_line
        if not rest or rest.startswith("#"):
            parsed[key] = None
            seq_key = key
        elif rest.startswith("["):
            parsed[key] = _parse_yaml_flow_list(rest, rel, lineno)
        else:
            parsed[key] = _parse_yaml_scalar(rest, rel, lineno)
    for req in ("name", "description"):
        val = parsed.get(req)
        if not isinstance(val, str) or not val.strip():
            raise Refusal(f"{rel}: frontmatter must have a non-empty string {req!r}")
        if re.search(r"\{\{.*?\}\}", val):
            raise Refusal(f"{rel}: frontmatter still holds an unrendered placeholder in {req!r}")
    return {
        "parsed": parsed,
        "raw_lines": raw_lines,
        "eol": eol,
        "tail": data[fm_end:],
        "body": data[body_start:],
    }


def classify_reviewer_frontmatter(parsed):
    """Classify a parsed reviewer frontmatter dict as `current`, `shipped`, or `edited`."""
    keys = set(parsed)
    if (
        keys <= {"name", "description", "subagent", "mainAgent", "tools", "model"}
        and parsed.get("subagent") is True
        and parsed.get("mainAgent") is False
        and parsed.get("tools") == list(ANTIGRAVITY_REVIEWER_TOOLS)
        and parsed.get("model", "inherit") == "inherit"
    ):
        return "current"
    if (
        keys in ({"name", "description", "tools"}, {"name", "description", "tools", "model"})
        and parsed.get("tools") == CLAUDE_REVIEWER_TOOLS
        and parsed.get("model", "inherit") == "inherit"
    ):
        return "shipped"
    return "edited"


def render_antigravity_reviewer(data, rel="<reviewer>", _info=None):
    """Rewrite only the YAML frontmatter block for Antigravity, keeping every body byte intact."""
    info = _info if _info is not None else parse_reviewer_frontmatter(data, rel)
    eol = info["eol"]
    raw = info["raw_lines"]
    header = [
        "---",
        raw["name"],
        raw["description"],
        "subagent: true",
        "mainAgent: false",
        f"tools: [{', '.join(ANTIGRAVITY_REVIEWER_TOOLS)}]",
    ]
    return eol.join(line.encode("utf-8") for line in header) + eol + info["tail"]


def discover_reviewers(root):
    """Find SDD reviewer `.md` path(s) in `.agents/agents/` via `- Reviewer:` or `<stem>/rules/`."""
    tech = root / STEERING_TECH
    reviewer = None
    if os.path.lexists(tech):
        if not tech.is_file():
            raise Refusal(
                f"{STEERING_TECH} is not a regular file, so its Reviewer line cannot be read"
            )
        try:
            tech_text = tech.read_text(encoding="utf-8", errors="replace")
        except OSError as e:
            raise Refusal(f"{STEERING_TECH} cannot be read: {e}") from e
        for line in tech_text.splitlines():
            m = re.match(r"^ *- *Reviewer: *(.*)$", line)
            if m:
                reviewer = m.group(1).strip()
                break
        if reviewer and (
            "/" in reviewer
            or "\\" in reviewer
            or ".." in reviewer
            or reviewer in (".", "_shared", "_template")
        ):
            raise Refusal(f"{STEERING_TECH} names an invalid Reviewer {reviewer!r}")
    found = set()
    agents_dir = root / AGENTS_DIR
    agents_link = link_on_path(root, AGENTS_DIR)
    if agents_link is None:
        if os.path.lexists(agents_dir):
            if not agents_dir.is_dir():
                raise Refusal(
                    f"{AGENTS_DIR} is not a directory, so reviewers under it cannot be read"
                )
            try:
                entries = sorted(os.listdir(agents_dir))
            except OSError as e:
                raise Refusal(f"{AGENTS_DIR} cannot be read: {e}") from e
            for entry in entries:
                if entry.endswith(".md"):
                    stem = entry[:-3]
                    if (
                        stem not in ("_shared", "_template")
                        and (agents_dir / stem / "rules").is_dir()
                    ):
                        found.add(f"{AGENTS_DIR}/{entry}")
            if reviewer and os.path.lexists(agents_dir / f"{reviewer}.md"):
                found.add(f"{AGENTS_DIR}/{reviewer}.md")
    else:
        if agents_dir.is_dir():
            try:
                entries = sorted(os.listdir(agents_dir))
            except OSError:
                entries = []
            for entry in entries:
                if entry.endswith(".md"):
                    stem = entry[:-3]
                    if (
                        stem not in ("_shared", "_template")
                        and (agents_dir / stem / "rules").is_dir()
                    ):
                        found.add(f"{AGENTS_DIR}/{entry}")
        if reviewer and (os.path.lexists(agents_dir / f"{reviewer}.md") or not agents_dir.exists()):
            found.add(f"{AGENTS_DIR}/{reviewer}.md")
    return sorted(found), agents_link


def classify_reviewer(root, rel):
    """One SDD reviewer's frontmatter class: (class, detail, rendered)."""
    path = root / rel
    link = link_on_path(root, rel)
    if link:
        return "symlink", (link[1] if link[0] == rel else f"{link[0]} -> {link[1]}"), None
    if not path.is_file():
        raise Refusal(f"{rel} is not a regular file, so its frontmatter cannot be read")
    try:
        data = path.read_bytes()
    except OSError as e:
        raise Refusal(f"{rel} cannot be read: {e}") from e
    info = parse_reviewer_frontmatter(data, rel)
    cls = classify_reviewer_frontmatter(info["parsed"])
    if cls == "current":
        return "current", None, None
    rendered = render_antigravity_reviewer(data, rel, _info=info)
    return cls, (data if cls == "edited" else None), rendered


def plan_project(root, args, table, current):
    """Everything one project's re-run would do, as a dict the report and the writer read."""
    ag = os.path.lexists(root / HOOKS_JSON) or os.path.lexists(root / HOOKS_DIR)
    contracts = [c for c in table["contract"]["copies"] if os.path.lexists(root / c)]
    reviewers, agents_link = discover_reviewers(root)
    guards = [g for g in table["legacy_guards"] if os.path.lexists(root / g)]
    if args.install and not ag:
        ag = True
    if not (ag or contracts or reviewers or guards):
        return {"no_install": True}
    plan = {
        "no_install": False,
        "copies": [],
        "contracts": [],
        "reviewers": [],
        "guards": [],
        "hooks": None,
        "questions": [],
    }
    if ag:
        for rel, src in sorted(table["copy_set"].items()):
            cls, detail = classify(root, rel, src, table, current)
            plan["copies"].append((rel, src, cls, detail))
        plan["hooks"] = hooks_plan(root, args, table)
    for rel in contracts:
        cls, detail = classify(root, rel, table["contract"]["source"], table, current)
        plan["contracts"].append((rel, table["contract"]["source"], cls, detail))
    for rel in reviewers:
        cls, detail, rendered = classify_reviewer(root, rel)
        plan["reviewers"].append((rel, cls, detail, rendered))
    for rel in guards:
        cls, detail = classify(root, rel, table["legacy_guards"][rel], table, current)
        plan["guards"].append((rel, table["legacy_guards"][rel], cls, detail))
    # Every write under a symlinked directory would land somewhere else: each such directory is
    # named once, and nothing under it is written (each file under it is reported as a symlink).
    seen = set()
    rels = (
        [c[0] for c in plan["copies"] + plan["contracts"]]
        + [r[0] for r in plan["reviewers"]]
        + [g[0] for g in plan["guards"]]
    )
    for rel in [*rels, HOOKS_JSON] if plan["hooks"] else rels:
        link = link_on_path(root, rel)
        if link and link[0] != rel and link[0] not in seen:
            seen.add(link[0])
            plan["questions"].append(
                f"{link[0]} is a symlink to {link[1]}; nothing is written through it"
            )
    if agents_link and agents_link[0] not in seen:
        seen.add(agents_link[0])
        plan["questions"].append(
            f"{agents_link[0]} is a symlink to {agents_link[1]}; nothing is written through it"
        )
    # The set is judged whole: a kept quality gate that predates the runner stops the checks.
    for rel, _src, cls, detail in plan["copies"]:
        if (
            rel == QUALITY_GATE
            and cls == "edited"
            and rel not in args.replace
            and not runs_the_runner(detail)
        ):
            plan["questions"].append(
                f"{rel} is your edit and does not run harness-checks.sh: kept, the gate stops "
                f"running {', '.join(HARNESS_CHECKS)}. "
                "Keep them on the `- Validators:` line while it stays."
            )
    return plan


def runs_the_runner(text):
    """Whether a quality gate's text calls harness-checks.sh on a line that is not a comment."""
    for line in text.decode("utf-8", errors="replace").splitlines():
        if "harness-checks.sh" in line and not line.lstrip().startswith("#"):
            return True
    return False


def pending(plan, args):
    """The changes this plan proposes, and the questions it leaves, after the answers given."""
    changes, questions, kept = [], list(plan["questions"]), []
    # A pre-0.41.0 guard is outstanding work: #340's migration removes it, so an install that
    # holds one is not current, and a batch names it as behind.
    for rel, _src, cls, detail in plan["guards"]:
        ask = ", and asks first because it is your edit" if cls == "edited" else ""
        if cls == "symlink":
            ask = f", and asks first: it is a symlink to {detail}"
        questions.append(
            f"{rel} is a pre-0.41.0 guard ({cls}): init's guard migration (#340) removes it{ask}"
        )
    for rel, src, cls, _detail in plan["copies"] + plan["contracts"]:
        if cls in ("shipped", "missing"):
            changes.append((rel, (PLUGIN / src).read_bytes(), PLUGIN / src))
        elif cls == "edited":
            if rel in args.replace:
                changes.append((rel, (PLUGIN / src).read_bytes(), PLUGIN / src))
            else:
                kept.append(rel)
                questions.append(f"{rel} is your edit: it is replaced only with --replace {rel}")
        elif cls == "symlink":
            questions.append(f"{rel} is a symlink to {_detail}; nothing is written through it")
    for rel, cls, detail, rendered in plan["reviewers"]:
        if cls == "shipped":
            changes.append((rel, rendered, None))
        elif cls == "edited":
            if rel in args.replace:
                changes.append((rel, rendered, None))
            else:
                kept.append(rel)
                questions.append(
                    f"{rel} has edited frontmatter: rewritten only with --replace {rel}"
                )
        elif cls == "symlink":
            questions.append(f"{rel} is a symlink to {detail}; nothing is written through it")
    h = plan["hooks"]
    hooks_write = False
    if h and h["state"] == "symlink":
        questions.append(
            f"{HOOKS_JSON} is a symlink to {h['target']}; nothing is written through it"
        )
    elif h and h["state"] != "current":
        replaced = not h["needs_replace"] or HOOKS_JSON in args.replace
        accepted = args.hooks_json or (h["state"] == "missing" and args.install)
        if accepted and not h["blocking"] and replaced:
            hooks_write = True
        else:
            questions.extend(h["blocking"] + h["asks"])
            if not accepted and not h["blocking"]:
                questions.append(f"{HOOKS_JSON} has a proposal: accept it with --hooks-json")
    return changes, questions, kept, hooks_write


def write_file(root, rel, data, mode):
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=f".{path.name}.")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        if os.path.lexists(tmp):
            os.unlink(tmp)
        raise


def apply(root, plan, args):
    changes, questions, kept, hooks_write = pending(plan, args)
    h = plan["hooks"]
    copy_changes = [c for c in changes if c[0].startswith(HOOKS_DIR + "/")]
    hooks_current_after = h is None or h["state"] == "current" or hooks_write
    if copy_changes and not hooks_current_after:
        if h["state"] == "symlink":
            why = (
                f"{HOOKS_JSON} is a symlink to {h['target']}, and nothing is written through it, "
                "so the gates are not refreshed without it. "
                "Replace the link with a file and run again."
            )
        else:
            why = (
                f"{HOOKS_JSON} would stay older than the gates. "
                "Accept its proposal with --hooks-json, or answer its question, and run again."
            )
        print(f"upgrade-install: nothing written: {why}")
        for q in questions:
            print(f"  question {q}")
        return EXIT_PENDING
    writes = list(changes)
    if hooks_write:
        writes.append((HOOKS_JSON, dump(h["proposal"]).encode("utf-8"), None))
    # Every destination is checked before any file is written, so a directory that refuses a
    # write stops the run with nothing written. A write can still fail later, as a sandbox that
    # refuses the temporary file does; that exits 1 and names what was already written.
    for rel, _data, _source in writes:
        d = (root / rel).parent
        while not d.exists() and d != root:
            d = d.parent
        if not os.access(d, os.W_OK):
            print(
                f"upgrade-install: refused: {d.relative_to(root)} cannot be written, "
                "so nothing was written.",
                file=sys.stderr,
            )
            return EXIT_REFUSED
    done = []
    for rel, data, source in writes:
        dest = root / rel
        try:
            if dest.is_file():
                mode = dest.stat().st_mode & 0o7777
            else:
                mode = source.stat().st_mode & 0o7777 if source else 0o644
            write_file(root, rel, data, mode)
        except OSError as e:
            print(
                f"upgrade-install: write failed at {rel}: {e}. "
                f"Already written: {', '.join(done) or 'nothing'}.",
                file=sys.stderr,
            )
            return EXIT_REFUSED
        done.append(rel)
    for rel in done:
        print(f"  wrote    {rel}")
    for q in questions:
        print(f"  question {q}")
    remaining = questions
    if kept or remaining:
        print(
            f"upgrade-install: applied {len(done)}; {len(kept)} edit(s) kept, set mixed"
            if kept
            else f"upgrade-install: applied {len(done)}; {len(remaining)} question(s) left"
        )
        return EXIT_PENDING
    print(f"upgrade-install: applied {len(done)} change(s)")
    return EXIT_OK


def report(root, plan, args):
    print(f"upgrade-install: project {root}")
    if plan["no_install"]:
        print("upgrade-install: no install")
        return EXIT_NO_INSTALL
    notes = {
        "current": "",
        "shipped": "an earlier text of this plugin; replaced on --write",
        "missing": "added on --write",
        "symlink": "a symlink to {detail}; nothing is written through it",
    }
    for rel, src, cls, detail in plan["copies"] + plan["contracts"]:
        if cls == "edited":
            print(f"  edited   {rel}  (your edit; replaced only with --replace {rel})")
            cur = (
                (PLUGIN / src)
                .read_text(encoding="utf-8", errors="replace")
                .splitlines(keepends=True)
            )
            mine = detail.decode("utf-8", errors="replace").splitlines(keepends=True)
            sys.stdout.writelines(
                difflib.unified_diff(mine, cur, f"{rel} (yours)", f"{rel} (plugin)")
            )
        else:
            note = notes[cls].format(detail=detail) if cls == "symlink" else notes[cls]
            print(f"  {cls:<8} {rel}" + (f"  ({note})" if note else ""))
    for rel, cls, detail, rendered in plan["reviewers"]:
        if cls == "edited":
            print(f"  edited   {rel}  (your frontmatter edit; rewritten only with --replace {rel})")
            cur = rendered.decode("utf-8", errors="replace").splitlines(keepends=True)
            mine = detail.decode("utf-8", errors="replace").splitlines(keepends=True)
            sys.stdout.writelines(
                difflib.unified_diff(mine, cur, f"{rel} (yours)", f"{rel} (proposed)")
            )
        elif cls == "shipped":
            print(
                f"  shipped  {rel}  (Claude Code frontmatter; rewritten for Antigravity on --write)"
            )
        elif cls == "symlink":
            print(f"  symlink  {rel}  (a symlink to {detail}; nothing is written through it)")
        else:
            print(f"  {cls:<8} {rel}")
    for rel, src, cls, detail in plan["guards"]:
        print(
            f"  guard    {rel}: {cls}"
            + (f" to {detail}" if cls == "symlink" else "")
            + "; #340's migration removes it, and this script never writes it"
        )
        if cls == "edited":
            cur = (PLUGIN / src).read_text(encoding="utf-8", errors="replace")
            mine = detail.decode("utf-8", errors="replace")
            sys.stdout.writelines(
                difflib.unified_diff(
                    mine.splitlines(keepends=True),
                    cur.splitlines(keepends=True),
                    f"{rel} (yours)",
                    f"{rel} (plugin)",
                )
            )
    h = plan["hooks"]
    if h:
        if h["state"] == "current":
            print(f"  current  {HOOKS_JSON}")
        elif "proposal" in h:
            if h["state"] == "missing":
                origin = "missing"
            elif h.get("template"):
                origin = f"written by the template {h['template'][:12]}"
            else:
                origin = "no template identified"
            print(f"  proposed {HOOKS_JSON}  ({origin}; accept with --hooks-json)")
            for note in h["notes"]:
                print(f"  note     {note}")
            old = (h.get("old") or "").splitlines(keepends=True)
            sys.stdout.writelines(
                difflib.unified_diff(
                    old,
                    dump(h["proposal"]).splitlines(keepends=True),
                    f"{HOOKS_JSON} (yours)",
                    f"{HOOKS_JSON} (proposed)",
                )
            )
    changes, questions, kept, _hooks_write = pending(plan, args)
    for q in questions:
        print(f"  question {q}")
    n_changes = len(changes) + (1 if (h and h["state"] != "current" and "proposal" in h) else 0)
    if not n_changes and not questions:
        print("upgrade-install: nothing to upgrade")
        return EXIT_OK
    if kept and not changes and len(questions) == len(kept):
        print(f"upgrade-install: {len(kept)} edit(s) kept, set mixed")
    else:
        print(f"upgrade-install: {n_changes} change(s) proposed, {len(questions)} question(s)")
    return EXIT_PENDING


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument(
        "--project",
        action="append",
        required=True,
        help="a project directory; repeat for a batch report",
    )
    ap.add_argument(
        "--write", action="store_true", help="apply what the report proposes and the answers allow"
    )
    ap.add_argument(
        "--replace",
        action="append",
        default=[],
        help="replace this edited file (a project-relative path)",
    )
    ap.add_argument(
        "--hooks-json", action="store_true", help="accept the proposal for .agents/hooks.json"
    )
    ap.add_argument("--fast-check", help="the fast check command the hooks file runs")
    ap.add_argument(
        "--fast-check-enabled", choices=("true", "false"), help="the fast-check group's `enabled`"
    )
    ap.add_argument(
        "--install", action="store_true", help="make an Antigravity install where there is none"
    )
    args = ap.parse_args()
    try:
        table, current = load_table()
    except Refusal as e:
        print(f"upgrade-install: refused: {e}", file=sys.stderr)
        return EXIT_REFUSED
    if args.write and len(args.project) > 1:
        print("upgrade-install: refused: --write takes exactly one --project", file=sys.stderr)
        return EXIT_REFUSED
    codes, behind, refused = [], [], []
    for p in args.project:
        try:
            root = project_root(p)
            plan = plan_project(root, args, table, current)
            if args.write and not plan["no_install"]:
                code = apply(root, plan, args)
            else:
                code = report(root, plan, args)
        except Refusal as e:
            print(f"upgrade-install: refused: {p}: {e}", file=sys.stderr)
            code = EXIT_REFUSED
        codes.append(code)
        (refused if code == EXIT_REFUSED else behind if code == EXIT_PENDING else []).append(p)
    if len(args.project) > 1:
        print(
            f"upgrade-install: {len(args.project)} project(s): "
            f"behind: {', '.join(behind) or 'none'}; "
            f"refused: {', '.join(refused) or 'none'}"
        )
    return min(codes, key=WORST.index)


if __name__ == "__main__":
    sys.exit(main())
