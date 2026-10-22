"""Synthetic startup evidence regressions; no Android tools or APK needed."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET


SCRIPT = Path(__file__).with_name("verify_startup.py")
PACKAGE = "com.coldice.xushi"


def ui(text="重要日", package=PACKAGE, attribute="text"):
    root = ET.Element("hierarchy")
    ET.SubElement(root, "node", {"package": package, attribute: text})
    return ET.tostring(root, encoding="unicode")


def prefs(value=None, key="flutter.seq.days.v1"):
    if value is None:
        value = json.dumps([{"id": "fixture-day", "title": "新年",
                             "date": "2027-01-01T00:00:00.000"}])
    root = ET.Element("map")
    ET.SubElement(root, "string", {"name": key}).text = value
    return ET.tostring(root, encoding="unicode")


class VerifyStartupTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)
        self.fixtures = {
            "old.ui.xml": ui("Launcher", package="fixture.launcher"),
            "old.logcat.txt": "fixture: NoSuchMethodError\n",
            "installed.prefs.xml": prefs(),
            "upgraded.prefs.xml": prefs(),
        }
        for leg in ("new", "upgraded", "restarted"):
            self.fixtures[f"{leg}.ui.xml"] = ui()
            self.fixtures[f"{leg}.logcat.txt"] = "fixture: application running\n"
        for name, content in self.fixtures.items():
            (self.directory / name).write_text(content, encoding="utf-8")

    def run_gate(self, passing=False):
        result = subprocess.run([sys.executable, "-B", str(SCRIPT), str(self.directory)],
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 0 if passing else 1, result.stdout)
        self.assertEqual(result.stderr, "")
        self.assertIn("STARTUP GATE OK:" if passing else "STARTUP GATE FAIL:", result.stdout)
        if not passing:
            self.assertNotIn("STARTUP GATE OK:", result.stdout)
        return result.stdout

    def test_valid_evidence_passes_including_content_descriptions(self):
        (self.directory / "new.ui.xml").write_text(ui(attribute="content-desc"))
        self.run_gate(passing=True)

    def test_old_error_screen_can_reproduce_defect_without_jni_marker(self):
        (self.directory / "old.ui.xml").write_text(ui("启动时遇到问题"))
        (self.directory / "old.logcat.txt").write_text("fixture: process alive\n")
        self.run_gate(passing=True)

    def test_each_required_artifact_must_exist_and_be_nonempty(self):
        for name, content in self.fixtures.items():
            for state in ("missing", "empty", "unreadable"):
                with self.subTest(name=name, state=state):
                    path = self.directory / name
                    path.unlink()
                    if state == "empty":
                        path.write_text(" \n")
                    elif state == "unreadable":
                        path.mkdir()
                    self.assertIn(name, self.run_gate())
                    if path.is_dir():
                        path.rmdir()
                    path.write_text(content)

    def test_malformed_xml_with_expected_markers_cannot_pass(self):
        for name, content in self.fixtures.items():
            if name.endswith(".xml"):
                with self.subTest(name=name):
                    path = self.directory / name
                    path.write_text("<broken 重要日 新年 启动时遇到问题")
                    self.assertIn("malformed XML", self.run_gate())
                    path.write_text(content)

    def test_wrong_xml_roots_and_invalid_encoding_fail(self):
        for name, content in self.fixtures.items():
            with self.subTest(name=name):
                path = self.directory / name
                path.write_bytes(b"\xff")
                self.assertIn("unreadable evidence", self.run_gate())
                if name.endswith(".xml"):
                    path.write_text("<wrong>重要日 新年</wrong>")
                    self.assertIn("unexpected XML root", self.run_gate())
                path.write_text(content)

    def test_each_fixed_leg_rejects_error_screen_and_log_crashes(self):
        for leg in ("new", "upgraded", "restarted"):
            with self.subTest(leg=leg):
                path = self.directory / f"{leg}.ui.xml"
                path.write_text(ui("重要日 启动时遇到问题"))
                self.assertIn(f"{leg} leg: app startup error", self.run_gate())
                path.write_text(ui())
                log = self.directory / f"{leg}.logcat.txt"
                for marker in ("FATAL EXCEPTION", "NoSuchMethodError"):
                    log.write_text(marker + ": synthetic-private-detail\n")
                    output = self.run_gate()
                    self.assertIn(f"{leg} leg: crash/JNI marker", output)
                    self.assertNotIn("synthetic-private-detail", output)
                log.write_text(self.fixtures[log.name])

    def test_markers_outside_app_labels_cannot_pass(self):
        cases = [ui(package="fixture.other.app"),
                 '<hierarchy><!--重要日--><node package="com.coldice.xushi" /></hierarchy>',
                 ui(attribute="resource-id")]
        for content in cases:
            with self.subTest(content=content):
                (self.directory / "new.ui.xml").write_text(content)
                self.assertIn("app content is missing", self.run_gate())

    def test_invalid_or_unrelated_preferences_cannot_pass(self):
        cases = [prefs(key="unrelated"), prefs(value="<broken 新年"),
                 prefs(value='{"title":"新年"}'), prefs(value='["新年"]'),
                 prefs(value='[{"id":"fixture-day","title":"other"}]'),
                 prefs(value='[{"title":"新年"}]'),
                 '<map><!--新年--></map>']
        for name in ("installed.prefs.xml", "upgraded.prefs.xml"):
            for content in cases:
                with self.subTest(name=name, content=content):
                    (self.directory / name).write_text(content)
                    self.run_gate()
            (self.directory / name).write_text(self.fixtures[name])

    def test_overlay_reseeding_or_data_change_is_rejected(self):
        (self.directory / "upgraded.prefs.xml").write_text(
            prefs().replace("fixture-day", "replacement-day"))
        self.assertIn("saved days changed", self.run_gate())

    def test_old_defect_must_be_reproduced(self):
        (self.directory / "old.logcat.txt").write_text("fixture: healthy old app\n")
        self.assertIn("startup defect was not reproduced", self.run_gate())

    def test_diagnostics_never_include_captured_values_or_directory(self):
        marker = "synthetic-private-detail"
        (self.directory / "installed.prefs.xml").write_text("<broken " + marker)
        (self.directory / "new.ui.xml").write_text(ui(marker))
        (self.directory / "restarted.logcat.txt").write_text("FATAL EXCEPTION " + marker)
        output = self.run_gate()
        self.assertNotIn(marker, output)
        self.assertNotIn(str(self.directory), output)


if __name__ == "__main__":
    unittest.main()
