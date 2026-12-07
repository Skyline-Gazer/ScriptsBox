#!/usr/bin/env python3
"""Generate a bounded compatibility matrix from tracked script documentation."""
import itertools
import json
import re
import subprocess
from pathlib import Path

import yaml
import validate

ROOT = validate.ROOT
RUNNERS = {"amd64": "ubuntu-24.04", "arm64": "ubuntu-24.04-arm"}
ALPINE_VM = {"3.22.6", "3.23.6"}
CONTAINERS = {"alpine": {"3.22", "3.23", "3.22.6", "3.23.6"},
              "ubuntu": {"22.04", "24.04"}, "debian": {"12", "13"}}


def expand(script, metadata, tracked):
    def fail(message):
        raise ValueError(f"{script}: {message}")

    testing = metadata.get("testing")
    if not isinstance(testing, dict) or set(testing) != {"required", "type", "test_matrix"}:
        fail("testing metadata missing or invalid")
    if testing["required"] is not True or testing["type"] != "e2e":
        fail("E2E tests required")
    groups = testing["test_matrix"]
    if not isinstance(groups, list) or not groups:
        fail("empty test matrix")
    result = []
    seen = set()
    for group in groups:
        if not isinstance(group, dict) or set(group) != {"os", "versions", "architectures", "environment", "entrypoint", "timeout_seconds"}:
            fail("invalid matrix fields")
        os_name, versions, arches = group["os"], group["versions"], group["architectures"]
        env, seconds, entry = group["environment"], group["timeout_seconds"], group["entrypoint"]
        if not isinstance(os_name, str) or not isinstance(env, dict) or set(env) != {"type", "provider"}:
            fail("invalid OS/environment")
        if not all(isinstance(env[k], str) for k in env):
            fail("environment values must be strings")
        if not validate.strings(versions) or not versions or not validate.strings(arches) or not arches:
            fail("nonempty version and architecture lists required")
        if len(result) + len(versions) * len(arches) > 256:
            fail("compatibility matrix exceeds 256 jobs")
        if type(seconds) is not int or not 10 <= seconds <= 1200:
            fail("timeout_seconds must be 10–1200")
        if not isinstance(entry, str) or not re.fullmatch(r"tests/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.sh", entry):
            fail("entrypoint must be a relative tests/*.sh path")
        test = (Path(script).parent / entry).as_posix()
        if test not in tracked or not (ROOT / test).is_file() or (ROOT / test).is_symlink():
            fail(f"missing tracked test: {test}")
        with (ROOT / test).open("rb") as handle:
            shebang = handle.readline()
        if shebang not in {b"#!/bin/sh\n", b"#!/usr/bin/env sh\n"}:
            fail("test entrypoint must use a POSIX sh shebang terminated by LF")
        if not re.fullmatch(r"[A-Za-z0-9_./-]+", script):
            fail("unsupported script path")
        for version, arch in itertools.product(versions, arches):
            if arch not in RUNNERS:
                fail(f"unsupported architecture: {arch}")
            runner = RUNNERS[arch]
            kind = env["type"], env["provider"]
            image = ""
            if kind == ("container", "docker"):
                if version not in CONTAINERS.get(os_name, set()):
                    fail("unsupported container OS/version")
                image = f"{os_name}:{version}"
            elif kind == ("vm", "qemu"):
                if os_name != "alpine" or version not in ALPINE_VM:
                    fail("unsupported QEMU image")
            elif kind == ("vm", "github-hosted"):
                if os_name != "ubuntu" or (arch, version) not in {("amd64", "22.04"), ("amd64", "24.04"), ("arm64", "24.04")}:
                    fail("unsupported hosted VM")
                runner = f"ubuntu-{version}" + ("-arm" if arch == "arm64" else "")
            else:
                fail("unsupported environment; bare-metal disabled")
            identity = (os_name, version, arch, *kind)
            if identity in seen:
                fail("duplicate test environment")
            seen.add(identity)
            result.append(dict(script=script, os=os_name, version=version, arch=arch,
                               environment=kind[0], provider=kind[1], runner=runner,
                               image=image, test=test, timeout=seconds))
    return result


def main():
    raw = subprocess.check_output(["git", "-C", str(ROOT), "ls-files", "-z"])
    tracked = set(raw.decode("utf-8").split("\0")) - {""}
    rows = []
    for name in sorted(tracked):
        p = ROOT / name
        if not name.startswith("scripts/") or not validate.is_script(p):
            continue
        if "tests" in p.relative_to(ROOT / "scripts").parts[:-1]:
            continue
        doc = p.with_name(p.stem + ".md")
        if doc.relative_to(ROOT).as_posix() not in tracked:
            raise ValueError(f"missing tracked document: {doc}")
        validate.validate_doc(p, doc)
        data = yaml.load(validate.front_matter(doc)[1], Loader=validate.UniqueLoader)
        rows.extend(expand(name, data, tracked))
        if len(rows) > 256:
            raise ValueError("matrix exceeds 256 jobs")
    if not rows:
        raise ValueError("empty compatibility matrix")
    for i, row in enumerate(rows):
        row["id"] = i + 1
    print(json.dumps({"include": rows}, separators=(",", ":")))


if __name__ == "__main__":
    main()
