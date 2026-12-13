"""Fail the build if the iOS binary needs a framework that iOS 15 does not have.

Usage: python3 tools/check_ios_links.py path/to/App.app/App
"""
import struct
import sys
from pathlib import Path

# Frameworks that do not exist on iOS 15, with the first iOS that has them.
TOO_NEW = {
    "SwiftUICore": "18.0",
    "SwiftData": "17.0",
    "SwiftUI_Common": "18.0",
    "FoundationModels": "26.0",
}

LC_LOAD_DYLIB = 0xC
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_BUILD_VERSION = 0x32


def main(path: Path) -> int:
    data = path.read_bytes()
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off = 32
    weak, strong, minos = set(), set(), None
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == LC_BUILD_VERSION:
            platform, version = struct.unpack_from("<II", data, off + 8)[:2]
            minos = f"{(version >> 16) & 0xffff}.{(version >> 8) & 0xff}.{version & 0xff}"
        elif cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            name_off = struct.unpack_from("<I", data, off + 8)[0]
            name = data[off + name_off:off + cmdsize].split(b"\x00")[0].decode()
            (weak if cmd == LC_LOAD_WEAK_DYLIB else strong).add(name)
        off += cmdsize

    print(f"iOS deployment target (minos): {minos}")
    failed = False
    for label, libs in (("weak", weak), ("strong", strong)):
        for lib in sorted(libs):
            base = lib.rsplit("/", 1)[-1].replace(".framework", "")
            if base in TOO_NEW:
                print(f"{label}: {lib} (needs iOS {TOO_NEW[base]})")
                if label == "strong":
                    failed = True
    if minos != "15.0.0":
        print(f"ERROR: expected deployment target 15.0.0, got {minos}")
        failed = True
    if failed:
        print("ERROR: this build would crash on iOS 15.")
        return 1
    print("OK: no strong links to frameworks newer than iOS 15.")
    return 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1])))
