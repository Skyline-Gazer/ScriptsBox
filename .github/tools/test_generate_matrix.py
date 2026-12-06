import contextlib
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import generate_matrix
import validate


def group(**overrides):
    value = {
        "os": "alpine",
        "versions": ["3.22.6"],
        "architectures": ["amd64"],
        "environment": {"type": "vm", "provider": "qemu"},
        "entrypoint": "tests/test.sh",
        "timeout_seconds": 120,
    }
    value.update(overrides)
    return value


class ExpandTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        directory = self.root / "scripts" / "cat" / "tests"
        directory.mkdir(parents=True)
        (directory / "test.sh").write_text("#!/bin/sh\n", encoding="utf-8")
        self.tracked = {"scripts/cat/tests/test.sh"}
        self.patch = patch.object(generate_matrix, "ROOT", self.root)
        self.patch.start()
        self.addCleanup(self.patch.stop)
        self.addCleanup(self.tmp.cleanup)

    def metadata(self, groups=None):
        return {"testing": {"required": True, "type": "e2e", "test_matrix": groups or [group()]}}

    def test_expands_cartesian_product(self):
        rows = generate_matrix.expand(
            "scripts/cat/a.sh",
            self.metadata([group(versions=["3.22.6", "3.23.6"], architectures=["amd64", "arm64"])]),
            self.tracked,
        )
        self.assertEqual(len(rows), 4)
        self.assertEqual({row["runner"] for row in rows}, {"ubuntu-24.04", "ubuntu-24.04-arm"})
        self.assertEqual({row["test"] for row in rows}, {"scripts/cat/tests/test.sh"})

    def test_rejects_unknown_os_version(self):
        with self.assertRaisesRegex(ValueError, "QEMU image"):
            generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(os="debian")]), self.tracked)

    def test_rejects_unknown_architecture(self):
        with self.assertRaisesRegex(ValueError, "architecture"):
            generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(architectures=["riscv64"])]), self.tracked)

    def test_rejects_unsupported_provider(self):
        with self.assertRaisesRegex(ValueError, "unsupported environment"):
            generate_matrix.expand(
                "scripts/cat/a.sh",
                self.metadata([group(environment={"type": "vm", "provider": "bare-metal"})]),
                self.tracked,
            )

    def test_rejects_invalid_versions_and_architectures(self):
        for value in ([], ["3.22.6", 3], "3.22.6"):
            with self.subTest(versions=value), self.assertRaisesRegex(ValueError, "version and architecture"):
                generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(versions=value)]), self.tracked)
        with self.subTest(architectures=[]), self.assertRaisesRegex(ValueError, "version and architecture"):
            generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(architectures=[])]), self.tracked)

    def test_rejects_oversized_group_before_expansion(self):
        with self.assertRaisesRegex(ValueError, "exceeds 256"):
            generate_matrix.expand(
                "scripts/cat/a.sh",
                self.metadata([group(versions=[f"3.{i}" for i in range(17)],
                                    architectures=["amd64"] * 16)]),
                self.tracked,
            )

    def test_error_includes_script_name(self):
        with self.assertRaisesRegex(ValueError, r"^scripts/cat/a\.sh: unsupported environment"):
            generate_matrix.expand(
                "scripts/cat/a.sh",
                self.metadata([group(environment={"type": "vm", "provider": "bare-metal"})]),
                self.tracked,
            )

    def test_rejects_duplicate_environment(self):
        with self.assertRaisesRegex(ValueError, "duplicate"):
            generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(), group()]), self.tracked)

    def test_requires_tracked_entrypoint(self):
        with self.assertRaisesRegex(ValueError, "missing tracked test"):
            generate_matrix.expand("scripts/cat/a.sh", self.metadata(), set())
        (self.root / "scripts/cat/tests/untracked.sh").write_text("#!/bin/sh\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "missing tracked test"):
            generate_matrix.expand(
                "scripts/cat/a.sh",
                self.metadata([group(entrypoint="tests/untracked.sh")]),
                self.tracked,
            )

    def test_rejects_non_posix_entrypoint(self):
        path = self.root / "scripts/cat/tests/bash.sh"
        path.write_text("#!/bin/bash\n", encoding="utf-8")
        self.tracked.add("scripts/cat/tests/bash.sh")
        with self.assertRaisesRegex(ValueError, "POSIX sh"):
            generate_matrix.expand(
                "scripts/cat/a.sh", self.metadata([group(entrypoint="tests/bash.sh")]), self.tracked
            )

    def test_rejects_crlf_entrypoint(self):
        path = self.root / "scripts/cat/tests/crlf.sh"
        path.write_bytes(b"#!/bin/sh\r\n")
        self.tracked.add("scripts/cat/tests/crlf.sh")
        with self.assertRaisesRegex(ValueError, "LF"):
            generate_matrix.expand(
                "scripts/cat/a.sh", self.metadata([group(entrypoint="tests/crlf.sh")]), self.tracked
            )

    def test_rejects_malformed_entrypoint(self):
        path = self.root / "scripts/cat/tests/malformed.sh"
        path.write_text("exit 0\n", encoding="utf-8")
        self.tracked.add("scripts/cat/tests/malformed.sh")
        with self.assertRaisesRegex(ValueError, "POSIX sh shebang"):
            generate_matrix.expand(
                "scripts/cat/a.sh", self.metadata([group(entrypoint="tests/malformed.sh")]), self.tracked
            )

    def test_rejects_illegal_entrypoint(self):
        for entrypoint in ("tests/../test.sh", "/tests/test.sh", "tests/test.py", "other/test.sh"):
            with self.subTest(entrypoint=entrypoint), self.assertRaisesRegex(ValueError, "entrypoint"):
                generate_matrix.expand("scripts/cat/a.sh", self.metadata([group(entrypoint=entrypoint)]), self.tracked)

    def test_rejects_invalid_timeout(self):
        for seconds in (9, 1201, True, "120"):
            with self.subTest(seconds=seconds), self.assertRaisesRegex(ValueError, "timeout_seconds"):
                generate_matrix.expand(
                    "scripts/cat/a.sh", self.metadata([group(timeout_seconds=seconds)]), self.tracked
                )

    def test_rejects_invalid_testing_metadata(self):
        for testing in ({}, {"required": True, "type": "e2e"}, {"required": False, "type": "e2e", "test_matrix": [group()]},
                        {"required": True, "type": "static", "test_matrix": [group()]},
                        {"required": True, "type": "e2e", "test_matrix": []}):
            with self.subTest(testing=testing), self.assertRaises(ValueError):
                generate_matrix.expand("scripts/cat/a.sh", {"testing": testing}, self.tracked)


class MainTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "scripts" / "cat" / "tests").mkdir(parents=True)
        for name in ("scripts/cat/a.sh", "scripts/cat/a.md", "scripts/cat/tests/helper.sh",
                     "scripts/cat/tests/helper.md"):
            (self.root / name).write_text("x\n", encoding="utf-8")
        self.tracked = b"scripts/cat/a.sh\0scripts/cat/a.md\0scripts/cat/tests/helper.sh\0scripts/cat/tests/helper.md\0"
        for patcher in (
            patch.object(generate_matrix, "ROOT", self.root),
            patch.object(generate_matrix.subprocess, "check_output", return_value=self.tracked),
            patch.object(generate_matrix.validate, "validate_doc", return_value=None),
            patch.object(generate_matrix.validate, "front_matter", return_value=(None, "")),
            patch.object(generate_matrix.yaml, "load", return_value={}),
        ):
            patcher.start()
            self.addCleanup(patcher.stop)

    def test_rejects_empty_matrix(self):
        with patch.object(generate_matrix, "expand", return_value=[]):
            with self.assertRaisesRegex(ValueError, "empty compatibility matrix"), \
                    contextlib.redirect_stdout(io.StringIO()):
                generate_matrix.main()

    def test_rejects_matrix_over_limit(self):
        with patch.object(generate_matrix, "expand", return_value=[{}] * 257):
            with self.assertRaisesRegex(ValueError, "exceeds 256"), \
                    contextlib.redirect_stdout(io.StringIO()):
                generate_matrix.main()

    def test_skips_test_helpers(self):
        calls = []

        def expand(script, metadata, tracked):
            calls.append(script)
            return [{}]

        with patch.object(generate_matrix, "expand", side_effect=expand), \
                contextlib.redirect_stdout(io.StringIO()):
            generate_matrix.main()
        self.assertEqual(calls, ["scripts/cat/a.sh"])


class FrontMatterTests(unittest.TestCase):
    def test_duplicate_yaml_key_rejected(self):
        with self.assertRaises(ValueError):
            generate_matrix.yaml.load("script: a.sh\nscript: b.sh\n", Loader=validate.UniqueLoader)

    def test_missing_front_matter(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "note.md"
            path.write_text("# Heading\n", encoding="utf-8")
            self.assertIsNone(validate.front_matter(path))


if __name__ == "__main__":
    unittest.main()