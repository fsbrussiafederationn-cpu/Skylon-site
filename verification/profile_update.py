"""Check 1.4.3, 1.5.0 or 1.6.0–1.6.7 -> 1.7.0 profile compatibility using two trusted game APKs.

Linux, Python 3, Godot 4.7.2 and Android build tools. Nothing is installed.
Only the resource pack is loaded by Godot. Device startup is a separate test.
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile

from android_update import apk, require


def repack(source, path):
    with zipfile.ZipFile(source) as source_zip, zipfile.ZipFile(path, "w") as pack:
        for name in source_zip.namelist():
            if name.startswith("assets/") and name not in ("assets/assets.sparsepck", "assets/_cl_"):
                pack.writestr(name.removeprefix("assets/"), source_zip.read(name))
        pack.write(Path(__file__).with_name("profile_roundtrip.gd"), "profile_roundtrip.gd")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    old, signer = apk(args.previous)
    new, current = apk(args.candidate, release=True)
    require(signer == current and old in (17, 18, 19, 20, 21, 22, 23, 24, 25, 26) and new == 27, "Expected build 17 through 26 and signed build 27")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work).resolve()
        repack(args.previous, root / "old.zip")
        repack(args.candidate, root / "new.zip")
        for build, stage in (("old", "write"), ("new", "migrate"), ("new", "reopen")):
            env = dict(os.environ, XDG_DATA_HOME=str(root), PZ_ROUNDTRIP_DIR=str(root), CHECK_STAGE=stage, CHECK_SOURCE_CODE=str(old))
            run = subprocess.run(
                ["godot", "--headless", "--main-pack", build + ".zip", "--script", "res://profile_roundtrip.gd"],
                cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=150,
            )
            print(run.stdout, end="")
            require(run.returncode == 0 and "ERROR:" not in run.stdout and "0 failures" in run.stdout,
                    "Profile verification failed at " + stage)


if __name__ == "__main__":
    main()
