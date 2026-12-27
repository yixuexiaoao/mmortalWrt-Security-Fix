"""Select exactly one release SDK from an official SHA256 index."""
import argparse
import re
from pathlib import Path

SDK = re.compile(r"^immortalwrt-sdk-24\.10\.7-mediatek-filogic(?:_[A-Za-z0-9._-]+)?\.Linux-x86_64\.tar\.zst$")
LINE = re.compile(r"^([0-9a-fA-F]{64})\s+\*?([^\s]+)$")

def select(text, buildinfo=False):
    rows = []
    for line in text.splitlines():
        m = LINE.fullmatch(line.strip())
        if not m:
            continue
        digest, name = m.groups()
        if (name == "version.buildinfo" if buildinfo else SDK.fullmatch(name)):
            rows.append((digest.lower(), name))
    if len(rows) != 1:
        raise ValueError(f"Expected exactly one matching {'buildinfo' if buildinfo else 'SDK'} in release SHA256 index; found {len(rows)}")
    return rows[0]

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("index", type=Path)
    p.add_argument("--buildinfo", action="store_true")
    a = p.parse_args()
    print(*select(a.index.read_text(), a.buildinfo), sep="  ")
