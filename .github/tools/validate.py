#!/usr/bin/env python3
"""Read-only validation for script/document pairs."""
import re
import shlex
import subprocess
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
EXT = {".sh", ".bash", ".zsh", ".fish", ".py", ".ps1", ".bat", ".cmd", ".rb", ".pl", ".js", ".mjs", ".ts", ".lua"}
KEYS = set("schema_version script summary language platforms entrypoint arguments interaction non_interactive silent dependencies privileges side_effects validation".split())


class UniqueLoader(yaml.SafeLoader):
    pass


def mapping(loader, node):
    result = {}
    for k, v in node.value:
        key = loader.construct_object(k)
        if not isinstance(key, str) or key in result:
            raise ValueError("duplicate or non-string YAML key")
        result[key] = loader.construct_object(v)
    return result


UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, mapping)


def string(x):
    return isinstance(x, str) and bool(x.strip()) and x.strip().lower() not in {"tbd", "todo", "placeholder"}


def strings(x):
    return isinstance(x, list) and all(string(v) for v in x)


def objects(x, keys, bool_keys=()):
    return isinstance(x, list) and all(
        isinstance(v, dict) and set(v) == set(keys)
        and all(type(v[k]) is bool if k in bool_keys else string(v[k]) for k in keys)
        for v in x
    )


def is_script(p):
    if p.suffix.lower() in EXT:
        return True
    with p.open("rb") as f:
        return f.read(2) == b"#!"


def front_matter(doc):
    return re.fullmatch(r"---\r?\n(.*?)\r?\n---(?:\r?\n(.*))?", doc.read_text(encoding="utf-8"), re.S)


def validate_doc(p, doc):
    match = front_matter(doc)
    if not match or not (match[2] or "").strip():
        raise ValueError("expected YAML front matter and nonempty Markdown body")
    d = yaml.load(match[1], Loader=UniqueLoader)
    if not isinstance(d, dict) or not (KEYS <= set(d) <= KEYS | {"testing"}):
        raise ValueError("front matter keys must match schema version 1 (optional testing)")
    rules = {
        "schema_version": type(d["schema_version"]) is int and d["schema_version"] == 1,
        "script": d["script"] == p.name,
        "platforms": strings(d["platforms"]) and bool(d["platforms"]),
        "arguments": objects(d["arguments"], ("name", "description", "interactive"), ("interactive",)),
        "interaction": d["interaction"] in ("none", "required", "optional", "mixed"),
        "non_interactive": type(d["non_interactive"]) is bool or d["non_interactive"] == "partial",
        "silent": type(d["silent"]) is bool,
        "dependencies": objects(d["dependencies"], ("name", "version", "required_for")),
        "side_effects": strings(d["side_effects"]),
    }
    for k in ("summary", "language", "entrypoint", "privileges"):
        rules[k] = string(d[k])
    v = d["validation"]
    rules["validation"] = (
        isinstance(v, dict) and set(v) == {"status", "tested_versions", "evidence"}
        and v["status"] in ("unverified", "static", "runtime", "e2e")
        and strings(v["tested_versions"]) and strings(v["evidence"])
        and (not v["tested_versions"] and not v["evidence"] if v["status"] == "unverified"
             else bool(v["evidence"]) and (v["status"] == "static" or bool(v["tested_versions"])))
    )
    failed = [k for k, ok in rules.items() if not ok]
    if failed:
        raise ValueError("invalid fields: " + ", ".join(failed))


def interpreter(p):
    suffix = p.suffix.lower()
    with p.open("rb") as f:
        first = f.readline(4096)
    if first.startswith(b"#!"):
        words = shlex.split(first[2:].decode("utf-8").strip())
        if words:
            name = Path(words[0]).name
            if name == "env":
                args = words[1:]
                split_string = False
                if args and args[0] == "-S":
                    split_string = True
                    args = args[1:]
                while args:
                    if args[0] == "--":
                        args = args[1:]
                        while args and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", args[0]):
                            args = args[1:]
                        break
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*=.*", args[0]):
                        args = args[1:]
                        continue
                    if args[0] in {"-u", "--unset"} and len(args) >= 2:
                        args = args[2:]
                        continue
                    if args[0].startswith("-u") and len(args[0]) > 2:
                        args = args[1:]
                        continue
                    if args[0] in {"-0", "--null"}:
                        return "unsupported"
                    if args[0].startswith("--unset=") or args[0] in {
                        "-i", "--ignore-environment", "-v", "--debug"
                    }:
                        args = args[1:]
                        continue
                    break
                if args and args[0].startswith("-"):
                    return "unsupported"
                if not args or (not split_string and len(args) > 1):
                    return "unsupported"
                words = args
                name = Path(args[0]).name if args else ""
            if re.fullmatch(r"python(?:[23](?:\.[0-9]+)?)?", name):
                return "python"
            if name in {"sh", "ash", "dash", "bash"}:
                if name == "bash":
                    opts = words[1:]
                    extglob = False
                    i = 0
                    while i < len(opts):
                        if opts[i] == "--":
                            break
                        if opts[i] in {"-O", "+O"} and i + 1 < len(opts) and opts[i + 1] == "extglob":
                            extglob = opts[i] == "-O"
                            i += 2
                            continue
                        i += 1
                    return "bash-extglob" if extglob else "bash"
                return name
            # Do not parse a different explicitly declared language as shell/Python.
            return None
    return {".py": "python", ".sh": "sh", ".bash": "bash"}.get(suffix)


def syntax(p):
    kind = interpreter(p)
    if kind == "python":
        compile(p.read_bytes(), str(p), "exec")
    elif kind == "sh":
        subprocess.run(["sh", "-n", str(p)], check=True)
    elif kind == "bash":
        subprocess.run(["bash", "-n", str(p)], check=True)
    elif kind == "bash-extglob":
        subprocess.run(["bash", "-O", "extglob", "-n", str(p)], check=True)
    elif kind == "ash":
        subprocess.run(["busybox", "ash", "-n", str(p)], check=True)
    elif kind == "dash":
        subprocess.run(["dash", "-n", str(p)], check=True)
    elif kind == "unsupported":
        raise ValueError("unsupported env shebang options for a recognized interpreter")


def orphan_document(p):
    match = front_matter(p)
    if match is None:
        return False
    data = yaml.load(match[1], Loader=UniqueLoader)
    return isinstance(data, dict) and "script" in data


def main():
    paths = []
    errors = []
    tracked = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "-z"])
    for name in tracked.decode("utf-8").split("\0"):
        if not name:
            continue
        p = ROOT / name
        if p.is_symlink():
            errors.append(f"{name}: symlinks are not allowed")
            continue
        if not p.is_file():
            errors.append(f"{name}: tracked file missing or unsupported")
            continue
        allowed = p.is_relative_to(ROOT / "scripts") or p.is_relative_to(ROOT / ".github/tools")
        if allowed:
            paths.append(p)
        elif is_script(p):
            errors.append(f"{name}: scripts must live under scripts/ or .github/tools/")
    scripts = [p for p in paths if is_script(p)]
    expected = {}
    for p in scripts:
        if p.parent == ROOT / "scripts":
            errors.append(f"{p.relative_to(ROOT)}: script requires a category directory")
        doc = p.with_name(p.stem + ".md")
        if doc in expected:
            errors.append(f"{doc.relative_to(ROOT)}: ambiguous script stem")
        expected[doc] = p
        try:
            if doc not in paths:
                raise ValueError("companion document must be tracked")
            validate_doc(p, doc)
            syntax(p)
        except (OSError, ValueError, SyntaxError, TypeError, yaml.YAMLError, subprocess.CalledProcessError) as exc:
            errors.append(f"{p.relative_to(ROOT)}: {exc}")
    for p in paths:
        if p.suffix.lower() == ".md" and p not in expected:
            try:
                if orphan_document(p):
                    errors.append(f"{p.relative_to(ROOT)}: orphan script documentation")
            except (OSError, ValueError, TypeError, yaml.YAMLError) as exc:
                errors.append(f"{p.relative_to(ROOT)}: {exc}")
    if not scripts:
        errors.append("no scripts found")
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        return 1
    print(f"Validated {len(scripts)} script/document pairs")
    return 0


if __name__ == "__main__":
    sys.exit(main())
