#!/usr/bin/env python3
"""Release APK dex consistency gate.

shared_preferences_android resolves its Kotlin suspend APIs from Dart
via JNI using exact (class, method name, JVM descriptor) triples. If
R8 renames any class named in those descriptors — above all
kotlin.coroutines.Continuation — the lookup throws NoSuchMethodError
at runtime while debug builds and widget tests stay green.

This gate parses dexdump's class/member listing of every dex in the
APK and asserts:
  1. class Lkotlin/coroutines/Continuation; exists under its real name;
  2. SharedPreferencesApiRegistrar.getAll is declared with the exact
     descriptor the Dart JNI layer looks up;
  3. a second suspend API (setString) matches too, so a partially
     renamed registrar cannot slip through.

It prints the registrar's full method table either way, so the CI log
itself carries the evidence. Validated both directions: FAIL on the
shipped beta.3 / beta.3.1 APKs (descriptor parameter was Lm5;), PASS
required on the fixed build before any release.

getAll accepts two descriptors: the pre-2.5.5 List form
(shared_preferences_android <= 2.5.4) and the 2.5.5+ byte[] form
(Pigeon 30 JNI backend encodes args as a single ByteArray). See
shared_preferences_android 2.5.5 changelog / messages.g.jni.dart.
"""
import subprocess, sys, zipfile

EXPECTED = {
    # getAll: pre-2.5.5 List form, or 2.5.5+ byte[] form (Pigeon 30 JNI).
    "getAll": (
        "(Ljava/lang/String;Ljava/util/List;"
        "Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
        "(Ljava/lang/String;[B"
        "Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
    ),
    "setString": "(Ljava/lang/String;Ljava/lang/String;"
                 "Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
}
REGISTRAR = "Lio/flutter/plugins/sharedpreferences/SharedPreferencesApiRegistrar;"


def class_block(lines, descriptor):
    """Return the lines of the class block declaring `descriptor`."""
    start = None
    for i, line in enumerate(lines):
        if "Class descriptor" in line and descriptor in line:
            start = i
            break
    if start is None:
        return []
    block = []
    for line in lines[start + 1:]:
        if "Class descriptor" in line:
            break
        block.append(line)
    return block


def method_table(block):
    """Extract {method_name: descriptor} from a dexdump class block."""
    table = {}
    pending_name = None
    for line in block:
        stripped = line.strip()
        if stripped.startswith("name") and ":" in stripped and "'" in stripped:
            pending_name = stripped.split("'")[1]
        elif stripped.startswith("type") and pending_name is not None:
            descriptor = stripped.split("'")[1] if "'" in stripped else ""
            if descriptor.startswith("("):
                table[pending_name] = descriptor
            pending_name = None
    return table


def main():
    apk = sys.argv[1]
    dexdump = sys.argv[2] if len(sys.argv) > 2 else "dexdump"
    problems = []
    continuation_found = False
    registrar_tables = []
    with zipfile.ZipFile(apk) as z:
        dex_names = [n for n in z.namelist() if n.endswith(".dex")]
        if not dex_names:
            problems.append("no dex files in APK")
        for name in dex_names:
            path = f"/tmp/_gate_{name}"
            with open(path, "wb") as f:
                f.write(z.read(name))
            result = subprocess.run([dexdump, path], capture_output=True,
                                    text=True)
            if result.returncode != 0:
                problems.append(
                    f"{name}: dexdump failed (exit {result.returncode})")
                continue
            lines = result.stdout.splitlines()
            if any("Class descriptor" in l and
                   "Lkotlin/coroutines/Continuation;" in l for l in lines):
                continuation_found = True
            block = class_block(lines, REGISTRAR)
            if block:
                registrar_tables.append((name, method_table(block)))
    if not continuation_found:
        problems.append(
            "kotlin/coroutines/Continuation missing or obfuscated in dex")
    if not registrar_tables:
        problems.append("SharedPreferencesApiRegistrar class not found")
    for dex_name, table in registrar_tables:
        print(f"---- registrar method table ({dex_name}) ----")
        for m, d in sorted(table.items()):
            print(f"  {m} : {d}")
        for method, expected in EXPECTED.items():
            actual = table.get(method)
            allowed = expected if isinstance(expected, tuple) else (expected,)
            if actual not in allowed:
                problems.append(
                    f"registrar.{method} descriptor is {actual!r}, "
                    f"expected one of {list(allowed)!r}")
    for p in problems:
        print("DEX GATE FAIL:", p)
    if problems:
        sys.exit(1)
    print("DEX GATE OK: Continuation + registrar signatures are "
          "JNI-resolvable")


if __name__ == "__main__":
    main()
