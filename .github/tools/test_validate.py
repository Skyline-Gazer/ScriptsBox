import contextlib
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import validate


class ValidatorTests(unittest.TestCase):
    def file(self, directory, name, content):
        p = Path(directory) / name
        p.write_text(content, encoding="utf-8")
        return p

    def test_syntax(self):
        with tempfile.TemporaryDirectory() as d:
            for name, text in [("bad.PY", "return\n"), ("python-tool", "#!/usr/bin/env python3\nreturn\n")]:
                with self.subTest(name=name), self.assertRaises(SyntaxError):
                    validate.syntax(self.file(d, name, text))
            for name, text in [("bad.SH", "if\n"), ("shell-tool", "#!/bin/sh\nif\n"), ("bash-tool", "#!/usr/bin/env -S bash\nif\n"), ("env-tool", "#!/usr/bin/env -S LC_ALL=C bash\nif\n"), ("env-option-tool", "#!/usr/bin/env -S -u FOO bash\nif\n"), ("env-attached-tool", "#!/usr/bin/env -S -uFOO bash\nif\n"), ("env-terminator-tool", "#!/usr/bin/env -S -- LC_ALL=C bash\nif\n"), ("extglob-disabled", "#!/usr/bin/env -S bash -e -O extglob +O extglob\ncase x in +([a-z])) :;; esac\n"), ("extglob-attached", "#!/usr/bin/env -S bash -Oextglob\ncase x in +([a-z])) :;; esac\n")]:
                with self.subTest(name=name), self.assertRaises(validate.subprocess.CalledProcessError):
                    validate.syntax(self.file(d, name, text))

    def test_shell_options_and_markdown(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.file(d, "ash-tool", "#!/bin/ash\nfunction status() { :; }\n")
            with patch.object(validate.subprocess, "run") as run:
                validate.syntax(p)
                run.assert_called_once_with(["busybox", "ash", "-n", str(p)], check=True)
            validate.syntax(self.file(d, "extglob", "#!/usr/bin/env -S bash -O extglob\ncase x in +([a-z])) :;; esac\n"))
            validate.syntax(self.file(d, "extglob-after-option", "#!/usr/bin/env -S bash -e -O extglob\ncase x in +([a-z])) :;; esac\n"))
            validate.syntax(self.file(d, "env-option", "#!/usr/bin/env -S -u FOO bash\n: \n"))
            validate.syntax(self.file(d, "env-unset", "#!/usr/bin/env -u FOO bash\n: \n"))
            validate.syntax(self.file(d, "env-attached", "#!/usr/bin/env -S -uFOO bash\n: \n"))
            validate.syntax(self.file(d, "env-terminator", "#!/usr/bin/env -S -- bash\n: \n"))
            validate.syntax(self.file(d, "env-terminator-assignment", "#!/usr/bin/env -S -- LC_ALL=C bash\n: \n"))
            for name, text in [
                ("env-unsupported", "#!/usr/bin/env -S -Z bash\n: \n"),
                ("env-extra-without-S", "#!/usr/bin/env bash -e\n: \n"),
                ("env-null", "#!/usr/bin/env -S -0 bash\n: \n"),
                ("env-empty", "#!/usr/bin/env -S\n: \n"),
            ]:
                with self.subTest(name=name), self.assertRaises(ValueError):
                    validate.syntax(self.file(d, name, text))
            self.assertFalse(validate.orphan_document(self.file(d, "README.md", "---\n\n# Notes\n")))

    def test_untracked_document(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "scripts" / "test").mkdir(parents=True)
            self.file(root / "scripts" / "test", "a.sh", "echo ok\n")
            self.file(root / "scripts" / "test", "a.md", "doc\n")
            with patch.object(validate, "ROOT", root), patch.object(validate.subprocess, "check_output", return_value=b"scripts/test/a.sh\0"), patch.object(validate, "validate_doc") as check:
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    self.assertEqual(validate.main(), 1)
                self.assertIn("companion document must be tracked", err.getvalue())
                check.assert_not_called()

    def test_orphan_yaml(self):
        with tempfile.TemporaryDirectory() as d:
            for metadata in ['"script": a.sh', "{script: a.sh}", "script: a.sh"]:
                with self.subTest(metadata=metadata):
                    p = self.file(d, "a.md", "---\n" + metadata + "\n---\n# Doc\n")
                    self.assertTrue(validate.orphan_document(p))
            self.assertTrue(validate.orphan_document(self.file(d, "eof.md", "---\nscript: a.sh\n---")))

    def test_uncategorized_script(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / "scripts").mkdir()
            self.file(root / "scripts", "a.sh", "echo ok\n")
            self.file(root / "scripts", "a.md", "doc\n")
            with patch.object(validate, "ROOT", root), patch.object(validate.subprocess, "check_output", return_value=b"scripts/a.sh\0scripts/a.md\0"), patch.object(validate, "validate_doc"), patch.object(validate, "syntax"):
                err = io.StringIO()
                with contextlib.redirect_stderr(err):
                    self.assertEqual(validate.main(), 1)
                self.assertIn("script requires a category directory", err.getvalue())


if __name__ == "__main__":
    unittest.main()
