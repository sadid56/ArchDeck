"""Invoked with sudo python -ISc. Only the operation and validated paths are arguments."""
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

CONF = Path("/etc/pacman.conf")
MIRRORS = Path("/etc/pacman.d/mirrorlist")
KEY = "EF925EA60F33D0CB85C44AD13056513887B78AEB"
INCLUDE = "Include = /etc/pacman.d/chaotic-mirrorlist"


def run(tool, *args, capture=False):
    return subprocess.run(["/usr/bin/" + tool, *args], check=True, text=True,
                          stdout=subprocess.PIPE if capture else None).stdout


def trusted(path):
    if path.resolve(strict=True) != path or not path.is_file():
        raise ValueError(f"Expected regular file without symlinks: {path}")
    for entry in (path, *path.parents):
        meta = entry.lstat()
        if meta.st_uid or meta.st_mode & 0o022:
            raise ValueError(f"Untrusted permissions: {entry}")


def edit(raw, enable):
    lines = raw.splitlines(keepends=True)
    sections = [(i, m[1].strip()) for i, line in enumerate(lines)
                if (m := re.fullmatch(r"\s*\[([^\]]+)\]\s*(?:#.*)?", line))]
    matches = [i for i, name in sections if name == "chaotic-aur"]
    if enable and not matches:
        return raw.rstrip("\n") + "\n\n[chaotic-aur]\n" + INCLUDE + "\n"
    if enable or len(matches) != 1:
        raise ValueError("Repository state changed or managed via an include. Review pacman.conf.")
    start = matches[0]
    end = next((i for i, _ in sections if i > start), len(lines))
    return "".join(lines[:start] + lines[end:])


def verify(path):
    if path in (CONF, MIRRORS):
        return run("pacman-conf", "--repo-list", capture=True).splitlines()
    if path == Path("/etc/fstab"):
        run("findmnt", "--verify", "--tab-file", path)
    return []


def replace(path, content=None, pending=None, upgrade=False, enable=False):
    exists = os.path.lexists(path)
    if exists:
        trusted(path)
    if pending:
        trusted(pending)
    backup = Path(tempfile.mkdtemp(prefix="archdeck-", dir="/var/lib"))
    print("Recovery directory:", backup, flush=True)
    if exists:
        run("cp", "-a", "--", path, backup / path.name)
    if pending:
        run("cp", "-a", "--", pending, backup / pending.name)
    with tempfile.TemporaryDirectory(dir=path.parent, prefix=".archdeck-") as folder:
        stage = Path(folder) / "new"
        run("cp", "-a", "--", pending or path, stage)
        if content is not None:
            stage.write_text(content)
        if exists and pending:
            # Do not broaden access to an existing private configuration.
            meta = path.stat()
            os.chown(stage, meta.st_uid, meta.st_gid)
            os.chmod(stage, meta.st_mode & 0o777)
        if path == CONF:
            run("pacman-conf", "--config", stage, "--repo-list", capture=True)
        if exists and path.read_bytes() != (backup / path.name).read_bytes():
            raise ValueError("File changed during review")
        os.replace(stage, path)
        try:
            repos = verify(path)
            if upgrade:
                if ("chaotic-aur" in repos) != enable:
                    raise ValueError("Unexpected effective repository list")
                run("pacman", "-Syu")
        except BaseException:
            if path.read_bytes() != (content.encode() if content is not None else pending.read_bytes()):
                raise RuntimeError(f"File changed. Restore manually from {backup}")
            if exists:
                run("cp", "-a", "--", backup / path.name, stage)
                os.replace(stage, path)
            else:
                path.unlink()
            print("Configuration restored. Check package state before retrying.", flush=True)
            raise
        if pending and pending.read_bytes() == (backup / pending.name).read_bytes():
            pending.unlink()


def main(action, *args):
    os.environ["PATH"] = "/usr/bin"
    if action in ("config-use-new", "config-remove"):
        pending = Path(args[0])
        if not pending.is_relative_to("/etc") or pending.suffix not in (".pacnew", ".pacsave"):
            raise ValueError("Invalid pending file")
        trusted(pending)
        if action == "config-remove":
            backup = Path(tempfile.mkdtemp(prefix="archdeck-", dir="/var/lib"))
            run("cp", "-a", "--", pending, backup / pending.name)
            print("Recovery directory:", backup, flush=True)
            pending.unlink()
        else:
            replace(pending.with_suffix(""), pending=pending)
    elif action == "mirrors":
        trusted(MIRRORS)
        if not re.search(r"(?m)^\s*Include\s*=\s*/etc/pacman\.d/mirrorlist\s*$", CONF.read_text()):
            raise ValueError("Custom mirror setup. Standard mirrorlist is not directly included.")
        output = run("reflector", "--latest", "10", "--protocol", "https", "--sort", "rate", capture=True)
        entries = [s.strip() for s in output.splitlines() if s.strip() and not s.lstrip().startswith("#")]
        if not entries or not all(re.fullmatch(r"Server\s*=\s*https://\S+\$repo/\S*\$arch/?", s) for s in entries):
            raise ValueError("Invalid or empty reflector result")
        replace(MIRRORS, output)
    elif action in ("chaotic-enable", "chaotic-disable"):
        enable = action == "chaotic-enable"
        trusted(CONF)
        raw = CONF.read_text()
        content = edit(raw, enable)
        if ("chaotic-aur" in verify(CONF)) == enable:
            raise ValueError("Unexpected repository state. Refresh before retrying.")
        if enable:
            run("pacman-key", "--recv-key", KEY, "--keyserver", "keyserver.ubuntu.com")
            run("pacman-key", "--lsign-key", KEY)
            run("pacman", "-U", *["https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-" + name + ".pkg.tar.zst"
                                  for name in ("keyring", "mirrorlist")])
        if CONF.read_text() != raw:
            raise ValueError("pacman.conf changed during setup")
        replace(CONF, content, upgrade=True, enable=enable)
    else:
        raise ValueError("Unknown configuration action")


if __name__ == "__main__":
    main(*sys.argv[1:])
