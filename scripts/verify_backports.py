"""Verify old rebased patch edits against mapped upstream ancestors."""
import pathlib
import re
import subprocess
import sys

HUNK = re.compile(r"^@@ -\d+(?:,(\d+))? \+\d+(?:,(\d+))? @@")
HEADER = re.compile(r"^diff --git a/(\S+) b/(\S+)$")

def edits(text):
    result = {}
    path = None
    old = new = 0
    for line in text.splitlines():
        if old or new:
            if not line:
                raise ValueError("Malformed empty hunk line")
            if line[0] == "-":
                result[path].append(line)
                old -= 1
            elif line[0] == "+":
                result[path].append(line)
                new -= 1
            elif line[0] == " ":
                old -= 1
                new -= 1
            elif line.startswith("\\ No newline"):
                continue
            else:
                raise ValueError("Invalid hunk line")
            if old < 0 or new < 0:
                raise ValueError("Hunk line count mismatch")
            continue
        m = HEADER.match(line)
        if m:
            if m[1] != m[2] or m[2] in result:
                raise ValueError("Unexpected rename or duplicate file")
            path = m[2]
            result[path] = []
        m = HUNK.match(line)
        if m:
            if path is None:
                raise ValueError("Hunk without file")
            old, new = (int(v) if v is not None else 1 for v in m.groups())
    if old or new or not result or any(not v for v in result.values()):
        raise ValueError("Incomplete or empty patch")
    return result

def verify(repo, patches, mapping_path, fixed):
    mapping = dict(line.split() for line in mapping_path.read_text().splitlines() if line.strip())
    if len(mapping) != 17:
        raise ValueError("Expected 17 explicit backport mappings")
    seen = set()
    for patch in sorted(patches.glob("*.patch")):
        content = patch.read_text()
        m = re.match(r"From ([0-9a-f]{40}) ", content)
        if not m or m[1] not in mapping or m[1] in seen:
            raise ValueError(f"Unexpected patch {patch.name}")
        old = m[1]
        up = mapping[old]
        subprocess.run(["git", "-C", str(repo), "merge-base", "--is-ancestor", up, fixed], check=True)
        diff = subprocess.check_output(["git", "-C", str(repo), "show", "--format=", "--no-color", "--no-renames", "--patch", up], text=True)
        if edits(content) != edits(diff):
            raise ValueError(f"Old and upstream patch edits differ: {patch.name}")
        print(f"OK {patch.name}: equivalent to upstream {up}")
        seen.add(old)
    if seen != set(mapping):
        raise ValueError("Backport list incomplete")

if __name__ == "__main__":
    verify(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[3]), sys.argv[4])
