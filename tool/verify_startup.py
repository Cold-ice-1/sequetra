"""Validate disposable-emulator evidence without printing captured data."""

import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET


PACKAGE = "com.coldice.xushi"
UI_MARKERS = ("重要日", "序时", "番茄钟")
STARTUP_ERROR = "启动时遇到问题"


class EvidenceError(ValueError):
    pass


def read_evidence(directory, name):
    try:
        text = (directory / name).read_text(encoding="utf-8")
    except (OSError, UnicodeError):
        raise EvidenceError(f"{name}: missing or unreadable evidence") from None
    if not text.strip():
        raise EvidenceError(f"{name}: empty evidence")
    return text


def read_xml(directory, name, root_tag):
    try:
        root = ET.fromstring(read_evidence(directory, name))
    except ET.ParseError:
        raise EvidenceError(f"{name}: malformed XML evidence") from None
    if root.tag != root_tag:
        raise EvidenceError(f"{name}: unexpected XML root")
    return root


def app_labels(directory, name):
    root = read_xml(directory, name, "hierarchy")
    return "\n".join(
        node.get(attribute, "")
        for node in root.iter("node") if node.get("package") == PACKAGE
        for attribute in ("text", "content-desc")
    )


def seeded_days(directory, name):
    root = read_xml(directory, name, "map")
    values = [node.text for node in root.findall("string")
              if node.get("name") == "flutter.seq.days.v1"]
    if len(values) != 1 or values[0] is None:
        raise EvidenceError(f"{name}: expected days preference is missing or ambiguous")
    try:
        days = json.loads(values[0])
    except (ValueError, RecursionError):
        raise EvidenceError(f"{name}: invalid days JSON evidence") from None
    if (not isinstance(days, list)
            or not all(isinstance(day, dict) for day in days)
            or not any(day.get("title") == "新年"
                       and isinstance(day.get("id"), str) and day["id"]
                       for day in days)):
        raise EvidenceError(f"{name}: seeded day evidence is missing")
    return days


def verify(directory):
    problems = []
    try:
        old_ui = app_labels(directory, "old.ui.xml")
        old_log = read_evidence(directory, "old.logcat.txt")
        if "NoSuchMethodError" not in old_log and STARTUP_ERROR not in old_ui:
            problems.append("old leg: startup defect was not reproduced")
    except EvidenceError as error:
        problems.append(str(error))

    for leg in ("new", "upgraded", "restarted"):
        try:
            labels = app_labels(directory, f"{leg}.ui.xml")
            log = read_evidence(directory, f"{leg}.logcat.txt")
            if STARTUP_ERROR in labels:
                problems.append(f"{leg} leg: app startup error screen detected")
            elif not any(marker in labels for marker in UI_MARKERS):
                problems.append(f"{leg} leg: app content is missing from UI evidence")
            # A marker rejects the run; attribution still requires log review.
            if "FATAL EXCEPTION" in log or "NoSuchMethodError" in log:
                problems.append(f"{leg} leg: crash/JNI marker in captured log")
        except EvidenceError as error:
            problems.append(str(error))

    try:
        installed = seeded_days(directory, "installed.prefs.xml")
        upgraded = seeded_days(directory, "upgraded.prefs.xml")
        if installed != upgraded:
            problems.append("overlay upgrade: saved days changed")
    except EvidenceError as error:
        problems.append(str(error))
    return problems


def main():
    directory = Path(sys.argv[1] if len(sys.argv) > 1 else "check_out")
    problems = verify(directory)
    for problem in problems:
        print(f"STARTUP GATE FAIL: {problem}")
    if problems:
        return 1
    print("STARTUP GATE OK: old defect reproduced; fixed legs and saved days verified")
    return 0


if __name__ == "__main__":
    sys.exit(main())
