"""Extract only the pinned regular files from an operator-provided graph backup."""
import hashlib
from pathlib import Path
import shutil
import sys
import tarfile

archive, destination = map(Path, sys.argv[1:])
expected = {}
for line in Path(__file__).with_name("egypt.sha256").read_text().splitlines():
    digest, name = line.split("  ")
    expected[name] = digest
destination.mkdir(mode=0o755)
with tarfile.open(archive, mode="r:") as src:
    for member in src:
        name = member.name.removeprefix("./")
        if member.isdir():
            continue
        if name not in expected or not member.isfile():
            raise ValueError("Unexpected archive entry")
        target = destination / name
        if not target.resolve().is_relative_to(destination.resolve()):
            raise ValueError("Unsafe path")
        target.parent.mkdir(parents=True, exist_ok=True)
        with src.extractfile(member) as source, target.open("xb") as output:
            shutil.copyfileobj(source, output)
        target.chmod(0o444)
        with target.open("rb") as f:
            digest = hashlib.file_digest(f, "sha256").hexdigest()
        if digest != expected.pop(name):
            raise ValueError("Graph checksum mismatch")
if expected:
    raise ValueError("Incomplete graph")
