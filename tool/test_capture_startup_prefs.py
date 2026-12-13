"""Exercise the real capture script with a fake adb, without an Android build."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).with_name("capture_startup_prefs.sh")
XML = '<map><string name="test">fixture</string></map>\n'
FAKE_ADB = r'''
import os, sys
args = sys.argv[1:]
with open(os.environ["ADB_TRACE"], "a") as trace:
    trace.write(" ".join(args) + "\n")
mode = os.environ["ADB_CASE"]
if args == ["shell", "getprop", "ro.kernel.qemu"]:
    print("0" if mode == "physical" else "1", end="\r\n")
elif args == ["root"]:
    print("adbd cannot run as root" if mode == "unrooted" else "restarting adbd as root")
elif args == ["wait-for-device"]:
    pass
elif args == ["shell", "id", "-u"]:
    print("2000" if mode == "unrooted" else "0", end="\r\n")
elif args == ["shell", "-T", "cat", "/data/user/0/com.coldice.xushi/shared_prefs/FlutterSharedPreferences.xml"]:
    if mode == "read_failure":
        print("<partial")
        print("fixture read error", file=sys.stderr)
        sys.exit(1)
    print('<map><string name="test">fixture</string></map>')
else:
    sys.exit(99)
'''


class CaptureStartupPrefsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = Path(directory.name)
        self.output = self.directory / "captured.xml"
        self.trace = self.directory / "adb.trace"
        adb = self.directory / "adb"
        adb.write_text(f"#!{sys.executable}\n" + FAKE_ADB)
        adb.chmod(0o755)

    def capture(self, mode):
        env = dict(os.environ, PATH=f"{self.directory}:{os.environ['PATH']}",
                   ADB_TRACE=str(self.trace), ADB_CASE=mode)
        result = subprocess.run(["bash", str(SCRIPT), str(self.output)],
                                env=env, capture_output=True, text=True, timeout=5)
        self.assertEqual(list(self.directory.glob("captured.xml.*")), [])
        return result, self.trace.read_text().splitlines()

    def test_rooted_emulator_captures_preferences(self):
        result, calls = self.capture("success")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.output.read_text(), XML)
        self.assertEqual(result.stdout, "")
        self.assertEqual(result.stderr, "")
        self.assertEqual(calls[:4], ["shell getprop ro.kernel.qemu", "root",
                                     "wait-for-device", "shell id -u"])

    def test_root_request_success_does_not_prove_root_access(self):
        result, calls = self.capture("unrooted")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("emulator adbd is not root", result.stderr)
        self.assertFalse(self.output.exists())
        self.assertFalse(any("cat" in call.split() for call in calls))

    def test_read_failure_preserves_previous_snapshot(self):
        self.output.write_text("previous snapshot")
        result, _ = self.capture("read_failure")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("fixture read error", result.stderr)
        self.assertIn("no preferences snapshot published", result.stderr)
        self.assertEqual(self.output.read_text(), "previous snapshot")
        self.assertEqual(result.stdout, "")

    def test_physical_device_is_rejected_before_root_or_read(self):
        result, calls = self.capture("physical")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("outside an Android emulator", result.stderr)
        self.assertEqual(calls, ["shell getprop ro.kernel.qemu"])
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
