"""Exercise the emulator action's per-line shell contract with synthetic adb."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest


ROOT = Path(__file__).resolve().parent.parent
FAKE_ADB = r'''
import os, sys
from pathlib import Path
args = sys.argv[1:]
root = Path(os.environ["FIXTURE_ROOT"])
with (root / "trace").open("a") as trace:
    trace.write(" ".join(args) + "\n")
state = root / "leg"
leg = int(state.read_text()) if state.exists() else -1
mode = os.environ["FIXTURE_MODE"]
if args[:3] == ["shell", "am", "start"]:
    leg += 1
    state.write_text(str(leg))
    sys.exit(1 if leg == 0 else 0)  # The OLD app may fail to start.
elif args[:2] == ["install", "-r"]:
    if mode == "install_failure" and args[-1] == "/tmp/new.apk":
        sys.exit(31)
elif args == ["logcat", "-d"]:
    if mode == "logcat_failure" and leg == 1:
        print("partial fixture log")
        sys.exit(32)
    print("NoSuchMethodError" if leg == 0 else "fixture: running")
elif args == ["logcat", "-c"]:
    pass
elif args[:3] == ["shell", "uiautomator", "dump"]:
    if mode == "dump_failure" and leg == 1:
        sys.exit(33)
elif args[0] == "pull":
    Path(args[2]).write_text('<hierarchy><node package="com.coldice.xushi" text="重要日" /></hierarchy>')
elif args[:2] == ["exec-out", "screencap"]:
    print("synthetic screenshot")
elif args[:2] == ["shell", "pidof"]:
    if leg == 0:
        sys.exit(1)
    print("123")
elif args == ["shell", "getprop", "ro.kernel.qemu"]:
    print("1")
elif args in (["root"], ["wait-for-device"]):
    pass
elif args == ["shell", "id", "-u"]:
    print("0")
elif args[:3] == ["shell", "-T", "cat"]:
    if mode == "prefs_failure":
        print("<partial")
        sys.exit(34)
    print('<map><string name="flutter.seq.days.v1">[{"id":"fixture-day","title":"新年"}]</string></map>')
elif args[:2] in (["shell", "rm"], ["shell", "input"]):
    pass
elif args[:3] == ["shell", "am", "force-stop"]:
    pass
else:
    sys.exit(99)
'''


def workflow_commands():
    # Read this workflow's scalar or literal script input without a YAML dependency.
    lines = (ROOT / ".github/workflows/startup-check.yml").read_text().splitlines()
    index = next(i for i, line in enumerate(lines) if line.startswith("          script:"))
    script = lines[index].split(":", 1)[1].strip()
    if script == "|":
        block = []
        for line in lines[index + 1:]:
            if line.strip() and not line.startswith("            "):
                break
            block.append(line)
        script = textwrap.dedent("\n".join(block))
    # Match android-emulator-runner v2 parseScript, followed by independent sh -c.
    return [line.strip() for line in re.split(r"\r\n|\n|\r", script.strip())
            if line.strip() and not line.strip().startswith("#")]


class RunStartupLegsTest(unittest.TestCase):
    def run_action(self, mode):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name)
        (root / "tool").mkdir()
        for name in ("run_startup_legs.sh", "capture_startup_prefs.sh"):
            shutil.copy(ROOT / "tool" / name, root / "tool" / name)
        (root / "adb").write_text(f"#!{sys.executable}\n" + FAKE_ADB)
        (root / "adb").chmod(0o755)
        (root / "sleep").write_text("#!/bin/sh\nexit 0\n")
        (root / "sleep").chmod(0o755)
        env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}",
                   FIXTURE_ROOT=str(root), FIXTURE_MODE=mode,
                   ANDROID_SERIAL="emulator-5554", EMULATOR_PORT="5554")
        for command in workflow_commands():
            result = subprocess.run(["sh", "-c", command], cwd=root, env=env,
                                    capture_output=True, text=True, timeout=10)
            if result.returncode:
                break
        trace = (root / "trace").read_text() if (root / "trace").exists() else ""
        return root, result.returncode, trace

    def test_action_runs_all_legs_in_one_shell_and_evidence_passes(self):
        root, code, trace = self.run_action("success")
        self.assertEqual(code, 0)
        self.assertEqual(trace.count("shell am start "), 4)
        self.assertEqual((root / "check_out/old.pid").read_text(), "")
        result = subprocess.run([sys.executable, "-B", str(ROOT / "tool/verify_startup.py"),
                                 str(root / "check_out")], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0)
        self.assertIn("STARTUP GATE OK:", result.stdout)

    def test_required_command_failure_stops_later_legs(self):
        cases = {"install_failure": 31, "logcat_failure": 32,
                 "dump_failure": 33, "prefs_failure": 1}
        for mode, expected in cases.items():
            with self.subTest(mode=mode):
                root, code, trace = self.run_action(mode)
                self.assertEqual(code, expected)
                self.assertNotIn("shell input keyevent KEYCODE_HOME", trace)
                self.assertFalse((root / "check_out/restarted.ui.xml").exists())


if __name__ == "__main__":
    unittest.main()
