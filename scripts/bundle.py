#!/usr/bin/env python3
"""Build dist/HackerZ.app for this Mac. Signed locally only, nothing is sent anywhere.

To share the game later, hand the app to app_zip() in macos_release.py.
"""

import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
VERSION = "0.1.0"


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def output(*args, **kwargs):
    return subprocess.check_output(args, text=True, **kwargs).strip()


def xcode():
    """Uses the same Xcode as check-local.sh."""
    found = output("bash", "-c", 'source scripts/use-xcode.sh && printf %s "${DEVELOPER_DIR:-}"', cwd=ROOT)
    return {**os.environ, **({"DEVELOPER_DIR": found} if found else {})}


def bundle(product, folder):
    app = folder / "HackerZ.app"
    contents = app / "Contents"
    resources = contents / "Resources"
    exe = contents / "MacOS/HackerZ"
    exe.parent.mkdir(parents=True)
    resources.mkdir()
    shutil.copyfile(product / "HackerZ", exe)
    exe.chmod(0o755)
    shutil.copyfile(ROOT / "Branding/HackerZ.icns", resources / "HackerZ.icns")
    for name in ("HackerZ_HackerZ.bundle", "HackerZ_HackerZContent.bundle"):
        shutil.copytree(product / name, resources / name, copy_function=shutil.copyfile)
    (contents / "Info.plist").write_bytes(plistlib.dumps(dict(
        CFBundleExecutable="HackerZ", CFBundleName="HackerZ", CFBundleDisplayName="HackerZ",
        CFBundleIdentifier="com.hendrikreh.hackerz", CFBundlePackageType="APPL", CFBundleIconFile="HackerZ",
        CFBundleInfoDictionaryVersion="6.0", CFBundleVersion=VERSION, CFBundleShortVersionString=VERSION,
        CFBundleDevelopmentRegion="en", CFBundleSupportedPlatforms=["MacOSX"],
        LSApplicationCategoryType="public.app-category.puzzle-games", LSMinimumSystemVersion="27.0",
        NSHighResolutionCapable=True, NSPrincipalClass="NSApplication", NSHumanReadableCopyright="© 2026 Hendrik Reh",
    )))

    # SwiftPM can embed search paths unique to the build machine.
    run("codesign", "--remove-signature", exe)
    run("strip", "-S", "-x", exe)
    for path in re.findall(r"^\s*path (.+) \(offset \d+\)", output("otool", "-l", exe), re.M):
        if path.startswith("/") and not path.startswith(("/usr/lib/", "/System/Library/")):
            run("install_name_tool", "-delete_rpath", path, exe)
    run("codesign", "--sign", "-", "--timestamp=none", "--options", "runtime", app)
    run("codesign", "--verify", "--deep", "--strict", app)
    return app


def main():
    env = xcode()
    run("swift", "build", "-c", "release", "--product", "HackerZ", cwd=ROOT, env=env)
    product = Path(output("swift", "build", "-c", "release", "--show-bin-path", cwd=ROOT, env=env))
    DIST.mkdir(exist_ok=True)
    # Build next to the old one and swap at the end, so a failure leaves the old one alone.
    with tempfile.TemporaryDirectory(dir=DIST) as stage:
        fresh = bundle(product, Path(stage))
        target = DIST / fresh.name
        if target.exists():
            shutil.rmtree(target)
        fresh.rename(target)
    print("Built", target)


if __name__ == "__main__":
    main()
