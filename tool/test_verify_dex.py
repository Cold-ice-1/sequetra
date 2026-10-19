"""Regression tests for the Release DEX gate; no Android SDK required."""

import contextlib
import io
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

from tool import verify_dex


VALID_OUTPUT = """Class descriptor  : 'Lkotlin/coroutines/Continuation;'
Class descriptor  : 'Lio/flutter/plugins/sharedpreferences/SharedPreferencesApiRegistrar;'
    name          : 'getAll'
    type          : '(Ljava/lang/String;Ljava/util/List;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;'
    name          : 'setString'
    type          : '(Ljava/lang/String;Ljava/lang/String;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;'
"""


def dump_result(output=VALID_OUTPUT, code=0, stderr=""):
    return subprocess.CompletedProcess(["dexdump"], code, output, stderr)


class VerifyDexTest(unittest.TestCase):
    def run_gate(self, results):
        with tempfile.TemporaryDirectory() as directory:
            apk = Path(directory) / "fixture.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                for index in range(len(results)):
                    name = "classes.dex" if index == 0 else f"classes{index + 1}.dex"
                    archive.writestr(name, b"mock dex")

            output = io.StringIO()
            # Mock only this module's extraction writes; leave ZIP reads real
            # and avoid touching the gate's shared /tmp extraction paths.
            with (
                mock.patch.object(verify_dex.sys, "argv", ["verify_dex.py", str(apk)]),
                mock.patch.object(verify_dex, "open", mock.mock_open(), create=True),
                mock.patch.object(verify_dex.subprocess, "run", side_effect=results) as run,
                contextlib.redirect_stdout(output),
            ):
                code = 0
                try:
                    verify_dex.main()
                except SystemExit as error:
                    code = error.code
                self.assertEqual(run.call_count, len(results))
            return code, output.getvalue()

    def test_valid_signatures_pass(self):
        code, output = self.run_gate([dump_result()])
        self.assertEqual(code, 0)
        self.assertIn("DEX GATE OK:", output)

    def test_failed_dump_with_valid_partial_output_fails(self):
        code, output = self.run_gate([
            dump_result(code=7, stderr="untrusted diagnostic content"),
        ])
        self.assertEqual(code, 1)
        self.assertIn("classes.dex: dexdump failed (exit 7)", output)
        self.assertNotIn("registrar method table", output)
        self.assertNotIn("DEX GATE OK:", output)
        self.assertNotIn("untrusted diagnostic content", output)

    def test_failure_in_other_dex_still_fails(self):
        code, output = self.run_gate([dump_result(), dump_result(output="", code=2)])
        self.assertEqual(code, 1)
        self.assertIn("classes2.dex: dexdump failed (exit 2)", output)
        self.assertNotIn("DEX GATE OK:", output)

    def test_missing_or_invalid_jni_evidence_still_fails(self):
        cases = {
            "no dex": [],
            "missing registrar": [dump_result(output=VALID_OUTPUT.splitlines()[0])],
            "missing continuation": [dump_result(output="\n".join(VALID_OUTPUT.splitlines()[1:]))],
            "wrong descriptor": [dump_result(output=VALID_OUTPUT.replace(
                "Ljava/util/List;", "Ljava/lang/Object;"))],
        }
        for label, results in cases.items():
            with self.subTest(label=label):
                code, output = self.run_gate(results)
                self.assertEqual(code, 1)
                self.assertIn("DEX GATE FAIL:", output)
                self.assertNotIn("DEX GATE OK:", output)


if __name__ == "__main__":
    unittest.main()
