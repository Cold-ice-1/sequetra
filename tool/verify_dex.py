#!/usr/bin/env python3
"""Release APK dex consistency gate.

Fails (exit 1) if R8 obfuscated kotlin.coroutines.Continuation or if
the packaged SharedPreferencesApiRegistrar.getAll descriptor does not
use the real Continuation class name that the Dart JNI layer looks
up at runtime. Run in CI against every release APK before publish.
"""
import subprocess, sys, zipfile, io, os

apk = sys.argv[1]
dexdump = sys.argv[2] if len(sys.argv) > 2 else "dexdump"
problems = []
evidence = []
found_registrar_getall = False
found_continuation = False
with zipfile.ZipFile(apk) as z:
    dex_names = [n for n in z.namelist() if n.endswith(".dex")]
    if not dex_names:
        problems.append("no dex files in APK")
    for name in dex_names:
        data = z.read(name)
        with open("/tmp/_gate.dex", "wb") as f:
            f.write(data)
        out = subprocess.run([dexdump, "/tmp/_gate.dex"], capture_output=True,
                             text=True).stdout
        if "Lkotlin/coroutines/Continuation;" in out:
            found_continuation = True
        if "SharedPreferencesApiRegistrar" in out and \
           "getAll:(Ljava/lang/String;Ljava/util/List;Lkotlin/coroutines/Continuation;)" in out.replace(" ", ""):
            found_registrar_getall = True
        for line in out.splitlines():
            ls = line.strip()
            if "SharedPreferencesApiRegistrar" in ls or \
               ("getAll" in ls and ("(" in ls or "type" in ls)) or \
               ("Lkotlin/coroutines/Continuation" in ls and "Class" in ls):
                evidence.append(f"{name}: {ls}")
if not found_continuation:
    problems.append("kotlin/coroutines/Continuation missing or obfuscated in dex")
if not found_registrar_getall:
    problems.append("SharedPreferencesApiRegistrar.getAll does not use the real Continuation descriptor")
for p in problems:
    print("DEX GATE FAIL:", p)
if problems and evidence:
    print("---- registrar / getAll evidence lines ----")
    for e in evidence[:25]:
        print(e)
if problems:
    sys.exit(1)
print("DEX GATE OK: Continuation + registrar.getAll signatures are JNI-resolvable")
