"""Reconstruct the pinned ARM64 root image into a NEW regular file."""
import hashlib
import pathlib
import shutil
import subprocess
import sys

def verify(name, expected):
    with open(name, "rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != expected:
            sys.exit("Wrong v0.6.3 input: " + name)

verify("root.map.json", "b78e13d2e1875ceed78349182d0eb28ed47247436c9774719695e52cb8250acd")
verify("root.blocks.zst", "6e751dc93f26190285174b1b5fd86e8ec443fdf47ce35c2c5b941b7654888f2a")
# This exact map contains one extent, starting at block zero.
with pathlib.Path("omarchy.raw").open("xb") as out:
    with subprocess.Popen(["zstd", "-dc", str(pathlib.Path("root.blocks.zst").resolve())], stdout=subprocess.PIPE) as p:
        shutil.copyfileobj(p.stdout, out)
    if p.returncode or out.tell() != 4362293248:
        sys.exit("Incomplete image, discard omarchy.raw")
    out.truncate(1450862 * 4096)
