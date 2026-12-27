"""Select exactly one release SDK from an official SHA256 index."""
import argparse
import re
from pathlib import Path

TARGETS = ("mediatek/filogic", "qualcommax/ipq807x")
LINE = re.compile(r"^([0-9a-fA-F]{64})\s+\*?([^\s]+)$")

def select(text, buildinfo=False, target="mediatek/filogic"):
    if target not in TARGETS:
        raise ValueError(f"Unsupported SDK target: {target}")
    sdk = re.compile(r"^immortalwrt-sdk-24\.10\.7-" + re.escape(target.replace("/", "-")) + r"(?:_[A-Za-z0-9._-]+)?\.Linux-x86_64\.tar\.zst$")
    rows = []
    for line in text.splitlines():
        m = LINE.fullmatch(line.strip())
        if not m:
            continue
        digest, name = m.groups()
        if (name == "version.buildinfo" if buildinfo else sdk.fullmatch(name)):
            rows.append((digest.lower(), name))
    if len(rows) != 1:
        raise ValueError(f"Expected exactly one matching {'buildinfo' if buildinfo else 'SDK'} in release SHA256 index; found {len(rows)}")
    return rows[0]

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("index", type=Path)
    p.add_argument("--buildinfo", action="store_true")
    p.add_argument("--target", choices=TARGETS, default=TARGETS[0])
    a = p.parse_args()
    print(*select(a.index.read_text(), a.buildinfo, a.target), sep="  ")
