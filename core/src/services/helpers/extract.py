"""Extract only directories, regular files and contained relative symlinks into a fresh stage."""
import os
import shutil
import sys
import tarfile
from pathlib import Path

RESERVE = 512 * 1024**2
LIMIT = 4 * 1024**3
MAX_FILES = 50000


def extract(source, folder):
    root = Path(folder).resolve(strict=True)
    budget = min(LIMIT, shutil.disk_usage(root).free - RESERVE)
    links = []
    with tarfile.open(source, mode="r|*") as archive:
        for index, member in enumerate(archive):
            path = Path(member.name)
            if index >= MAX_FILES or path.is_absolute() or ".." in path.parts or len(path.parts) > 64:
                raise ValueError("Unsafe archive path or excessive file count")
            target = root / path
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            if member.issym():
                if os.path.isabs(member.linkname) or not (target.parent / member.linkname).resolve().is_relative_to(root):
                    raise ValueError("External symlink")
                links.append((target, member.linkname))
                continue
            if not member.isfile() or member.size < 0 or member.size > budget:
                raise ValueError("Unsupported entry or archive exceeds the extraction limit")
            budget -= member.size
            if shutil.disk_usage(root).free < member.size + RESERVE:
                raise ValueError("Insufficient free space")
            with archive.extractfile(member) as src, target.open("xb") as out:
                shutil.copyfileobj(src, out, 128 * 1024)
            target.chmod(0o755 if member.mode & 0o111 else 0o644)
    for target, link in links:
        target.symlink_to(link)
    for target, _ in links:
        if not target.resolve().is_relative_to(root):
            raise ValueError("Symlink escapes archive")


if __name__ == "__main__":
    if sys.platform.startswith("linux"):
        import resource
        resource.setrlimit(resource.RLIMIT_AS, (512 * 1024**2,) * 2)
        resource.setrlimit(resource.RLIMIT_CPU, (90, 90))
    extract(*sys.argv[1:])
