"""Check a signed release against the last APK. No phone or keystore required.

With --emulator emulator-N, also install both APKs on an initially empty
Android emulator. Never remove an app, clear its storage or allow downgrades.
With --menu-png, also launch the installed game and save a frame for review.
Requires aapt, zipalign and apksigner on PATH. The emulator test also needs adb.
"""
import argparse
from contextlib import contextmanager
import hashlib
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import time
import zipfile

PACKAGE = "com.pozyvnoy.valley"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def command(*args, timeout=160):
    r = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=timeout)
    require(r.returncode == 0, f"{args[0]} failed\n{r.stdout}")
    return r.stdout


def check_arm64_library(stream, name):
    """Check loadable ELF segments even for libs extracted from compressed entries."""
    header = stream.read(64)
    require(len(header) == 64 and header[:6] == b"\x7fELF\x02\x01"
            and struct.unpack_from("<H", header, 18)[0] == 183,
            f"{name}: expected a little-endian AArch64 ELF")
    offset, = struct.unpack_from("<Q", header, 32)
    stride, count = struct.unpack_from("<HH", header, 54)
    require(stride == 56 and count > 0, f"{name}: invalid ELF program header")
    stream.seek(offset)
    seen_load = False
    for _ in range(count):
        entry = stream.read(stride)
        require(len(entry) == stride, f"{name}: truncated ELF program header")
        kind, _, pos, address, _, _, _, alignment = struct.unpack("<IIQQQQQQ", entry)
        if kind != 1:  # PT_LOAD
            continue
        seen_load = True
        require(alignment >= 16384 and alignment & (alignment - 1) == 0
                and (address - pos) % alignment == 0,
                f"{name}: incompatible with 16 KiB pages")
    require(seen_load, f"{name}: missing ELF load segments")


def apk(path, release=False):
    manifest = command("aapt", "dump", "badging", path)
    match = re.search(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", manifest, re.M)
    require(match and match[1] == PACKAGE, f"{path} has unexpected identity")
    require("native-code: 'arm64-v8a'" in manifest, "ARM64 library missing")
    if release:
        xml = command("aapt", "dump", "xmltree", path, "AndroidManifest.xml")
        require("application-debuggable" not in manifest, "Debug build")
        require(not re.search(r"android:(testOnly|debuggable)\(.*?\)=\(type 0x12\)0xffffffff", xml), "Test-only manifest")
        # Verify the serialized APK independently of the manifest preparation script.
        authorities = re.findall(r'android:authorities\([^)]*\)="([^"]+)"', xml)
        require(len(authorities) == len(set(authorities)), "Duplicate Android provider authority")
        for component, suffix in (("androidx.core.content.FileProvider", ".fileprovider"),
                                  ("androidx.startup.InitializationProvider", ".androidx-startup")):
            owner = re.search(r'android:name\([^)]*\)="' + re.escape(component) +
                              r'"[^\n]*\n(?:[ \t]+A:[^\n]*\n)*?[ \t]+A: android:authorities\([^)]*\)="([^"]+)"', xml)
            require(owner and owner[1] == PACKAGE + suffix, f"Unexpected authority for {component}")
        print("Distinct Android provider authorities OK")
        preset = (Path(__file__).resolve().parents[1] / "export_presets.cfg").read_text()
        require(f"version/code={match[2]}" in preset.splitlines(), "Unexpected build code")
        require(f'version/name="{match[3]}"' in preset.splitlines(), "Unexpected build name")
    report = command("apksigner", "verify", "--verbose", "--print-certs", path)
    for scheme in (2, 3):
        require(re.search(rf"Verified using v{scheme} scheme .*: true", report), f"Invalid v{scheme} signature")
    certs = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([0-9a-f]{64})", report, re.M)
    require(len(certs) == 1, "Expected exactly one signer")
    command("zipalign", "-c", "-P", "16", "4", path)
    with path.open("rb") as f:
        sha = hashlib.file_digest(f, "sha256").hexdigest()
    with zipfile.ZipFile(path) as z:
        require(z.testzip() is None, "Damaged ZIP entry")
        require(len(set(z.namelist())) == len(z.namelist()), "Duplicate ZIP path")
        for entry in ("lib/arm64-v8a/libgodot_android.so", "assets/project.binary", "classes.dex"):
            require(entry in z.namelist(), f"Missing {entry}")
        if release:
            for entry in z.namelist():
                if entry.startswith("lib/arm64-v8a/") and entry.endswith(".so"):
                    with z.open(entry) as library:
                        check_arm64_library(library, entry)
                    print(entry, "ARM64 ELF alignment OK (16 KiB)")
    print(path.name, match[3], match[2], sha)
    return int(match[2]), certs[0]


@contextmanager
def game_log(prefix, process):
    """Keep the matching log lines on the host while the Android log buffer rotates."""
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "game.log"
        # adb reads the existing buffer and follows the process. A periodic logcat
        # dump may lose the one-time startup event on a busy Android system.
        with path.open("wb") as stream, subprocess.Popen(
            [*prefix, "logcat", "--pid=" + process, "-v", "brief",
             "Godot:V", "godot:I", "libc:F", "AndroidRuntime:E", "*:S"],
            stdout=stream, stderr=subprocess.STDOUT,
        ) as monitor:
            def read():
                log = path.read_text(errors="replace")
                require(monitor.poll() is None, "Lost Android log capture\n" + log[-1500:])
                require(not re.search(r"Fatal signal|FATAL EXCEPTION|SCRIPT ERROR:", log), log[-1500:])
                return log
            try:
                yield read
            finally:
                monitor.terminate()
                try:
                    monitor.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    monitor.kill()


def check_menu(serial, output):
    """Run on a test emulator. Wait past the first music loops, even on slow TCG."""
    require(re.fullmatch(r"emulator-\d+", serial), "Use an Android emulator")
    require(not output.exists() and output.parent.is_dir(), "Choose a new PNG path")
    prefix = ("adb", "-s", serial)
    def shell(*args, timeout=360):
        return command(*prefix, "shell", *args, timeout=timeout).strip()
    require(shell("getprop", "ro.kernel.qemu") == "1", "Expected an Android emulator")
    def pid():
        return shell(f"pidof {PACKAGE} || true")
    if not pid():
        shell("am", "start", "-a", "android.intent.action.MAIN", "-c",
              "android.intent.category.LAUNCHER", "-n", PACKAGE + "/com.godot.game.GodotAppLauncher")
    deadline = time.monotonic() + 180
    process = pid()
    while not process and time.monotonic() < deadline:
        time.sleep(2)
        process = pid()
    require(process.isdecimal(), "No unique game process")
    print("Watching Godot process", process, flush=True)
    with game_log(prefix, process) as read_log:
        # A cold ARM64 run with software CPU and GPU translation on Android 15
        # can take over an hour of host time before Godot starts the main loop.
        deadline = time.monotonic() + 7200
        while "OnGodotMainLoopStarted" not in read_log():
            require(time.monotonic() < deadline, "Godot startup timed out")
            require(pid() == process, "Game process exited during startup")
            time.sleep(12)
        print("Main loop started. Checking stability for 60 Android seconds.", flush=True)
        # A successful Activity start can still be followed by an audio-thread
        # crash. Measure on the guest, independently of how fast the host runs.
        shell("sleep", "60", timeout=1800)
        deadline = time.monotonic() + 3600
        while True:
            require(pid() == process, "Game process exited or restarted during menu playback")
            focus = shell("dumpsys -t 90 window displays | grep mCurrentFocus")
            require(PACKAGE + "/" in focus, "Game window is not in the foreground")
            png = subprocess.check_output([*prefix, "exec-out", "screencap", "-p"], timeout=480)
            require(png.startswith(b"\x89PNG\r\n\x1a\n") and png.endswith(b"IEND\xaeB\x60\x82"),
                    "Incomplete Android screenshot")
            width, height = struct.unpack_from(">II", png, 16)
            require(width > height and pid() == process, "Game closed or lost landscape orientation")
            log = read_log()
            # Shader compilation under software rendering may initially leave
            # just a flat clear colour. Reject tiny frames, then review by eye.
            if len(png) > width * height // 16:
                break
            require(time.monotonic() < deadline, "Still waiting for the first detailed frame")
            time.sleep(12)
        for line in log.splitlines():
            if "OpenGL API" in line or "Vulkan API" in line:
                print("Renderer:", line, flush=True)
    with output.open("xb") as f:
        f.write(png)
    print("Process stable. Review the menu screenshot:", output, width, height)


def verify_emulator(serial, files):
    require(re.fullmatch(r"emulator-\d+", serial), "Use a fresh Android emulator")
    def adb(*args, timeout=160):
        return command("adb", "-s", serial, *args, timeout=timeout)
    def prop(name):
        return adb("shell", "getprop", name).strip()
    require(prop("ro.kernel.qemu") == "1", "Expected an Android emulator")
    require(prop("sys.boot_completed") == "1", "Emulator is still booting")
    require("arm64-v8a" in prop("ro.product.cpu.abilist").split(","), "Emulator must support ARM64")
    def package():
        result = adb("shell", "pm", "list", "packages", "--show-versioncode", "-U", PACKAGE)
        require(not result.strip() or "package:" in result, result)
        return next((line for line in result.splitlines() if line.startswith("package:"+PACKAGE+" ")), "")
    require(not package(), "Use a clean test emulator. No data will be removed.")
    uid = None
    first_install = None
    for path, code in files:
        # Match opening a completed download. Software-only Android emulation
        # may spend more than 30 minutes on the first package after a cold boot.
        print("Installing", path.name, "on", serial, flush=True)
        result = adb("install", "--no-incremental", "--no-streaming", "-r", path, timeout=7200)
        require("Success" in result, result)
        item = package()
        require(f"versionCode:{code}" in item.split(), item)
        value = re.search(r"uid:(\d+)", item)
        require(value and uid in (None, value[1]), "Package UID changed")
        uid = value[1]
        details = adb("shell", "dumpsys", "-t", "180", "package", PACKAGE, timeout=1800)
        first = re.search(r"firstInstallTime=([^\r\n]+)", details)
        require(first and first_install in (None, first[1]), "Missing or changed first install time")
        first_install = first[1]
        require("primaryCpuAbi=arm64-v8a" in details, "Unexpected installed ABI")
        print(item, "firstInstallTime=" + first_install, "ARM64 OK", flush=True)
    for suffix in (".fileprovider", ".androidx-startup"):
        require(f"[{PACKAGE}{suffix}]" in details, f"Provider {suffix} not registered")
    print("Both providers registered by Android", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--emulator", metavar="emulator-N")
    parser.add_argument("--menu-png", type=Path, help="After the emulator upgrade, check startup and save a screenshot")
    args = parser.parse_args()
    if args.menu_png:
        require(args.emulator and not args.menu_png.exists() and args.menu_png.parent.is_dir(),
                "--menu-png requires --emulator and a new file in an existing directory")
    old, signer = apk(args.previous)
    new, current = apk(args.candidate, release=True)
    require(signer == current, "Signing certificate changed")
    require(new > old, "versionCode must increase")
    print("Preflight passed. Signing certificate SHA-256", current)
    if args.emulator:
        verify_emulator(args.emulator, [(args.previous, old), (args.candidate, new)])
        if args.menu_png:
            check_menu(args.emulator, args.menu_png)
    else:
        print("Static checks only. Android install was not requested.")


if __name__ == "__main__":
    main()
