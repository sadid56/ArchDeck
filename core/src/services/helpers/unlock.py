"""Manual Pacman recovery. The caller supplies identity, never the removal path."""
import fcntl
import os
import re
import stat
import subprocess
import sys
import time
from pathlib import Path

NAME = "db.lck"
MANAGERS = {"pacman", "pacman-static", "yay", "paru", "pikaur", "makepkg",
            "pamac", "pamac-manager", "packagekitd", "octopi", "trizen"}


def require(ok, reason):
    if not ok:
        raise RuntimeError(reason)


def identity(meta):
    return f"{meta.st_dev}:{meta.st_ino}:{meta.st_ctime_ns}"


def check_file(meta, expected, minimum):
    require(stat.S_ISREG(meta.st_mode) and meta.st_nlink == 1 and meta.st_uid == 0
            and not meta.st_mode & 0o022, "Unexpected lock type, ownership or permissions")
    require(identity(meta) == expected, "Lock changed since review. Refresh Maintenance.")
    require(time.time_ns() - max(meta.st_mtime_ns, meta.st_ctime_ns) >= minimum * 10**9,
            "Lock is too recent or its timestamp is in the future")


def check_pid(data):
    if not data:
        return
    require(re.fullmatch(rb"[1-9][0-9]{0,9}\n?", data), "Unrecognized lock contents")
    try:
        os.kill(int(data), 0)
    except ProcessLookupError:
        return
    raise RuntimeError("The recorded process is still running")


def check_users(path, meta):
    probe = subprocess.run(["/usr/bin/fuser", str(path)], capture_output=True, timeout=10)
    require(probe.returncode == 1 and not (probe.stdout + probe.stderr).strip(),
            "Lock in use or fuser could not verify it")
    # fuser can also return 1 on an error. Check actual file descriptors independently.
    require(Path("/proc/1/status").is_file(), "Process information unavailable")
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit() or int(proc.name) == os.getpid():
            continue
        try:
            name = (proc / "comm").read_bytes().strip().decode(errors="replace")
            require(name not in MANAGERS, f"Close {name} (PID {proc.name}) before recovery")
            for fd in (proc / "fd").iterdir():
                try:
                    opened = fd.stat()
                except (FileNotFoundError, ProcessLookupError):
                    continue  # A descriptor closed while enumerating.
                require(not os.path.samestat(meta, opened), f"Lock held by PID {proc.name}")
        except (FileNotFoundError, ProcessLookupError):
            require(not proc.exists(), "Incomplete process information. Retry later.")


def recover(folder, expected, minimum):
    require(folder.is_absolute() and folder.resolve(strict=True) == folder and folder != Path("/"),
            "Untrusted database location")
    for directory in (folder, *folder.parents):
        meta = directory.lstat()
        require(stat.S_ISDIR(meta.st_mode) and meta.st_uid == 0 and not meta.st_mode & 0o022,
                "Untrusted database directory")
    directory = os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        # Serializes ArchDeck recovery attempts, not external libalpm users.
        fcntl.flock(directory, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for attempt in range(2):
            if attempt:
                time.sleep(1)
            meta = os.stat(NAME, dir_fd=directory, follow_symlinks=False)
            check_file(meta, expected, minimum)
            check_users(folder / NAME, meta)
            fd = os.open(NAME, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=directory)
            try:
                check_file(os.fstat(fd), expected, minimum)
                check_pid(os.read(fd, 32))
                if attempt:
                    require(os.path.samestat(folder.stat(), os.fstat(directory)), "Database moved")
                    check_file(os.stat(NAME, dir_fd=directory, follow_symlinks=False), expected, minimum)
                    # POSIX has no atomic compare-and-unlink. Never retry a failed unlink.
                    os.unlink(NAME, dir_fd=directory)
            finally:
                os.close(fd)
    finally:
        os.close(directory)


if __name__ == "__main__":
    try:
        os.environ["PATH"] = "/usr/bin"
        database = subprocess.check_output(["/usr/bin/pacman-conf", "DBPath"], text=True, timeout=10)
        recover(Path(database.strip()), sys.argv[1], int(sys.argv[2]))
        print("Removed the reviewed lock. Verify the package database before continuing.")
    except (RuntimeError, OSError, ValueError, OverflowError, subprocess.SubprocessError) as error:
        sys.exit(f"Recovery stopped: {error}")
