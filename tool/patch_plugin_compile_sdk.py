#!/usr/bin/env python3
"""Raise a plugin's Android compileSdk when it pins an old one.

`flutter_native_splash` 2.4.4 is a Flutter plugin: its own Android module sets
`compileSdkVersion 31`. The app compiles against 36, and the AndroidX libraries
the app resolves (`androidx.fragment` 1.7, `androidx.window` 1.2, ...) require
every library that depends on them to compile against 34 or later, so Gradle
fails the AAR metadata check with:

    Dependency 'androidx.fragment:fragment:1.7.1' requires libraries and
    applications that depend on it to compile against version 34 or later.
    :flutter_native_splash is currently compiled against android-31.

The plugin only ships a generator and a launch background, so compiling it
against the app's SDK level is safe. This script patches the copy in the pub
cache inside CI, which is never committed.

Usage:  python tool/patch_plugin_compile_sdk.py [compileSdk]
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

PACKAGE = "flutter_native_splash"
TARGET_SDK = 36


def pub_cache() -> Path:
    env = os.environ.get("PUB_CACHE")
    if env:
        return Path(env)
    return Path.home() / ".pub-cache"


def main(argv: list[str]) -> int:
    target = int(argv[1]) if len(argv) > 1 else TARGET_SDK
    root = pub_cache() / "hosted" / "pub.dev"
    manifests = sorted(root.glob(f"{PACKAGE}-*/android/build.gradle"))
    if not manifests:
        print(f"ERROR: no {PACKAGE} build.gradle under {root}")
        return 1

    for manifest in manifests:
        text = manifest.read_text(encoding="utf-8")
        patched, count = re.subn(
            r"compileSdk(?:Version)?\s+\d+",
            f"compileSdkVersion {target}",
            text,
        )
        if count == 0:
            print(f"{manifest.parent.parent.name}: no pinned compileSdk, skipped")
            continue
        manifest.write_text(patched, encoding="utf-8")
        print(f"{manifest.parent.parent.name}: compileSdk -> {target}")

    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
