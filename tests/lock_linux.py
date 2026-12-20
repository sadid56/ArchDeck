"""Opt-in integration test for a disposable Arch container. Only uses a private test folder."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "core/src/services/helpers"))
import unlock


def main():
    if os.geteuid() != 0 or not Path("/.dockerenv").exists():
        raise SystemExit("Run inside a disposable Docker test container only")
    with tempfile.TemporaryDirectory(dir="/var/lib", prefix="archdeck-test-") as name:
        folder = Path(name)
        lock = folder / "db.lck"
        lock.touch()

        def refused(expected, age=0):
            try:
                unlock.recover(folder, expected, age)
            except (RuntimeError, OSError) as error:
                print("Blocked:", error)
            else:
                raise AssertionError("Should have stopped")
            assert lock.exists()

        def token():
            return unlock.identity(lock.stat())

        refused(token(), 300)
        lock.write_text(str(os.getpid()))
        refused(token())
        lock.write_text("")
        with subprocess.Popen(["sleep", "30"], stdin=lock.open()) as holder:
            try:
                refused(token())
            finally:
                holder.terminate()

        def swap(_):
            lock.rename(folder / "old")
            lock.write_text("replacement")

        with patch.object(unlock.time, "sleep", swap):
            refused(token())
        assert lock.read_text() == "replacement"
        lock.write_text("")
        unlock.recover(folder, token(), 0)
        assert not lock.exists()
        print("Removed only the unchanged, idle test lock")


if __name__ == "__main__":
    main()
