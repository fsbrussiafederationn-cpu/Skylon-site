"""Generate an ARM64 Godot 4.7.2 Android export template with a smaller embedded GLSL array.
Pass the original android_release.apk (or android_debug.apk for development) and an unused output path. Never edits the SDK.
The stock open source renderer uses a fixed '#define MAX_GLOBAL_SHADER_UNIFORMS 256'
in drivers/gles3. This game uses only one global (flight_quality). The same change
can be built from source by changing the corresponding defines and rebuilding Godot.
"""
import pathlib
import sys
import zipfile

src, dst = map(pathlib.Path, sys.argv[1:])
assert src.resolve()!=dst.resolve()
old = b"#define MAX_GLOBAL_SHADER_UNIFORMS 256\n"
new = b"#define MAX_GLOBAL_SHADER_UNIFORMS  16\n"
assert len(old)==len(new)
engine = "lib/arm64-v8a/libgodot_android.so"
with zipfile.ZipFile(src) as source:
    binary = source.read(engine)
    if binary.count(old)!=1:
        raise ValueError("Unexpected template or renderer version")
    with zipfile.ZipFile(dst, "x") as target:
        for entry in source.infolist():
            name=entry.filename
            if name.startswith("lib/") and not name.startswith("lib/arm64-v8a/"):
                continue
            data=binary.replace(old,new) if name==engine else source.read(entry)
            target.writestr(entry,data)
with zipfile.ZipFile(dst) as target:
    assert target.read(engine).replace(new,old)==binary
    assert target.testzip() is None
print("ARM64 template verified. One GLSL array limit changed. SDK untouched.")
