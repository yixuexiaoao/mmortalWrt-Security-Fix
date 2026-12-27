"""Validate the exact two IPKs and payload architecture without extracting files."""
import io
import sys
import tarfile
from pathlib import Path

VERSION = "2026.11.05~93b05e0b-r1"
ARCH = "aarch64_cortex-a53"
PACKAGES = {"uhttpd": "usr/sbin/uhttpd", "uhttpd-mod-ubus": "usr/lib/uhttpd_ubus.so"}

def member_bytes(tf, expected):
    matches = [m for m in tf.getmembers() if m.name.removeprefix("./") == expected]
    if len(matches) != 1 or not matches[0].isfile():
        raise ValueError(f"Missing/duplicate/non-regular member {expected}")
    return tf.extractfile(matches[0]).read()

def check(path, pkg, payload):
    with tarfile.open(path, "r:*") as outer:
        if member_bytes(outer, "debian-binary").strip() != b"2.0":
            raise ValueError("Invalid IPK format")
        control = member_bytes(outer, "control.tar.gz")
        data = member_bytes(outer, "data.tar.gz")
    with tarfile.open(fileobj=io.BytesIO(control), mode="r:gz") as tf:
        fields = {}
        for line in member_bytes(tf, "control").decode().splitlines():
            if line and not line[0].isspace() and ":" in line:
                key, value = line.split(":", 1)
                if key in fields:
                    raise ValueError(f"Duplicate control field: {key}")
                fields[key] = value.strip()
    expected = {"Package": pkg, "Version": VERSION, "Architecture": ARCH}
    for key, value in expected.items():
        if fields.get(key) != value:
            raise ValueError(f"{path.name}: {key}={fields.get(key)!r}, expected {value!r}")
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tf:
        elf = member_bytes(tf, payload)
    if len(elf) < 64 or elf[:4] != b"\x7fELF" or elf[4:6] != b"\x02\x01" or int.from_bytes(elf[18:20], "little") != 183:
        raise ValueError(f"{path.name}: payload is not little-endian AArch64 ELF64")
    print(f"OK {path.name}: {pkg}, {VERSION}, {ARCH}, payload {payload}; Depends: {fields.get('Depends','')}")

def verify(folder):
    expected_paths = {folder / f"{p}_{VERSION}_{ARCH}.ipk" for p in PACKAGES}
    if set(folder.glob("*.ipk")) != expected_paths:
        raise ValueError("Bundle must contain exactly the two expected IPKs")
    for pkg, payload in PACKAGES.items():
        check(folder / f"{pkg}_{VERSION}_{ARCH}.ipk", pkg, payload)

if __name__ == "__main__":
    verify(Path(sys.argv[1]))
