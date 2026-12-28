"""Restore the two distinct provider authorities after Godot 4.7.2 APK export.

Run on the unsigned export, then zipalign and sign the new APK. The Godot
template contains .fileprovider and .androidx-startup, but the non-Gradle
export writes .fileprovider to *both* entries. Match the component by name,
never by manifest order or a hard-coded offset.
"""
import argparse
from pathlib import Path
import struct
import zipfile

PACKAGE = "com.pozyvnoy.valley"
FILES = "androidx.core.content.FileProvider"
STARTUP = "androidx.startup.InitializationProvider"


def check(condition, message):
    if not condition:
        raise ValueError(message)


def prepare_manifest(xml):
    # Godot 4.7.2 writes an unstyled UTF-16 Android binary XML string pool.
    kind, header, size = struct.unpack_from("<HHI", xml)
    check((kind, header, size) == (3, 8, len(xml)), "Unexpected Android XML header")
    kind, head, length, count, styles, flags, start, style_start = struct.unpack_from(
        "<HHIIIIII", xml, header)
    check((kind, head, styles, flags, style_start) == (1, 28, 0, 0, 0),
          "Unexpected Android string pool format")
    check(start == head + count * 4 and start < length <= size - header, "Invalid pool size")
    offsets = struct.unpack_from(f"<{count}I", xml, header + head)
    base = header + start
    pool = []
    for offset in offsets:
        pos = base + offset
        units, = struct.unpack_from("<H", xml, pos)
        end = pos + 2 + units * 2
        check(units < 32768 and end + 2 <= header + length and xml[end:end+2] == b"\0\0",
              "Unexpected XML string encoding")
        pool.append(xml[pos+2:end].decode("utf-16-le"))

    providers = {}
    package = None
    cursor = header + length
    while cursor < size:
        tag, node_header, span = struct.unpack_from("<HHI", xml, cursor)
        check(8 <= node_header <= span <= size - cursor, "Invalid XML node")
        if tag == 0x0102:  # RES_XML_START_ELEMENT_TYPE
            element = cursor + node_header
            _, name, first, stride, n = struct.unpack_from("<IIHHH", xml, element)
            check(stride == 20 and element + first + n * stride <= cursor + span,
                  "Invalid attribute table")
            attrs = {}
            for i in range(n):
                p = element + first + i * stride
                _, key, raw, _, _, value_type, value = struct.unpack_from("<IIIHBBI", xml, p)
                if value_type == 3:  # TYPE_STRING
                    check(raw in (value, 0xffffffff), "Ambiguous XML string attribute")
                    attrs[pool[key]] = value
            if pool[name] == "manifest":
                package = pool[attrs["package"]]
            elif pool[name] == "provider":
                component = pool[attrs["name"]]
                check(component not in providers, "Duplicate provider class")
                providers[component] = attrs["authorities"]
        cursor += span

    check(package == PACKAGE and FILES in providers and STARTUP in providers,
          "Unexpected package or providers")
    old, new = PACKAGE + ".fileprovider", PACKAGE + ".androidx-startup"
    index = providers[STARTUP]
    check(pool[providers[FILES]] == old and pool[index] in (old, new), "Unexpected authorities")
    if pool[index] == new:
        return xml
    check(list(providers.values()).count(index) == 1 and offsets.count(offsets[index]) == 1,
          "Startup authority must occupy its own string slot")
    # Only this slot grows by eight bytes. No string indices or node contents change.
    pos = base + offsets[index]
    extra = 2 * (len(new) - len(old))
    result = bytearray(xml)
    result[pos:pos+2+2*len(old)] = struct.pack("<H", len(new)) + new.encode("utf-16-le")
    struct.pack_into("<I", result, 4, len(result))
    struct.pack_into("<I", result, header + 4, length + extra)
    for i, offset in enumerate(offsets):
        if offset > offsets[index]:
            struct.pack_into("<I", result, header + head + 4 * i, offset + extra)
    return bytes(result)


def prepare_apk(source, output):
    with zipfile.ZipFile(source) as src:
        check(len(set(src.namelist())) == len(src.namelist()), "Duplicate ZIP path")
        with source.open("rb") as f:
            f.seek(src.start_dir - 16)
            check(f.read(16) != b"APK Sig Block 42", "Export an unsigned APK first")
        check(not any(name.startswith("META-INF/") and name.endswith((".SF", ".RSA", ".DSA", ".EC"))
                      for name in src.namelist()), "Remove signing from the export preset first")
        manifest = prepare_manifest(src.read("AndroidManifest.xml"))
        check(prepare_manifest(manifest) == manifest, "Manifest did not round-trip")
        with zipfile.ZipFile(output, "x") as dst:
            for entry in src.infolist():
                data = manifest if entry.filename == "AndroidManifest.xml" else src.read(entry)
                dst.writestr(entry, data)
    print("Prepared file and startup providers. Run zipalign, then sign:", output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("unsigned_apk", type=Path)
    parser.add_argument("prepared_apk", type=Path)
    args = parser.parse_args()
    prepare_apk(args.unsigned_apk, args.prepared_apk)
