"""Run with python3 -B tests/safety_test.py. No system file is modified."""
import io
import os
import runpy
import shutil
import subprocess
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

HELPERS = Path(__file__).resolve().parents[1] / "core/src/services/helpers"
sys.path.insert(0, str(HELPERS))
import config
import extract
import unlock
from types import SimpleNamespace


class Safety(unittest.TestCase):
    def test_lock_metadata(self):
        attrs = dict(st_mode=0o100644, st_uid=0, st_nlink=1, st_dev=4, st_ino=5,
                     st_ctime_ns=10, st_mtime_ns=10)
        with patch.object(unlock.time, "time_ns", return_value=301 * 10**9):
            unlock.check_file(SimpleNamespace(**attrs), "4:5:10", 300)
            for changes in (dict(st_mode=0o120777), dict(st_mode=0o100666),
                            dict(st_nlink=2), dict(st_uid=1000), dict(st_ino=6),
                            dict(st_ctime_ns=11), dict(st_mtime_ns=300 * 10**9)):
                with self.assertRaises(RuntimeError):
                    unlock.check_file(SimpleNamespace(**{**attrs, **changes}), "4:5:10", 300)

    def test_lock_contents(self):
        for value in (str(os.getpid()).encode(), b"0", b"-1", b"text", b"123\n777"):
            with self.assertRaises(RuntimeError):
                unlock.check_pid(value)
        unlock.check_pid(b"")
        with patch.object(os, "kill", side_effect=ProcessLookupError):
            unlock.check_pid(b"123\n")
        with patch.object(os, "kill", side_effect=PermissionError), self.assertRaises(PermissionError):
            unlock.check_pid(b"123")

    def test_lock_probe_failure(self):
        for status, output in ((0,b"123"), (1,b"permission denied"), (2,b"")):
            probe=subprocess.CompletedProcess([],status,stdout=output,stderr=b"")
            with patch.object(subprocess,"run",return_value=probe),self.assertRaises(RuntimeError):
                unlock.check_users(Path("db.lck"),None)

    def test_section(self):
        before = "[options]\n[core]\nInclude = /etc/pacman.d/mirrorlist\n"
        after = "[extra]\nInclude = /etc/pacman.d/mirrorlist\n"
        section = "[chaotic-aur]\n# explanation\nSigLevel = Required\n" + config.INCLUDE + "\n"
        self.assertEqual(config.edit(before + section + after, False), before + after)
        with self.assertRaises(ValueError):
            config.edit(before + section * 2, False)
        self.assertIn(config.INCLUDE, config.edit(before, True))

    def test_replacement_and_rollback(self):
        with tempfile.TemporaryDirectory() as root:
            target = Path(root, "test.conf")
            pending = Path(root, "test.conf.pacnew")
            target.write_text("active")
            target.chmod(0o600)
            pending.write_text("next")
            backup = Path(root, "backup")
            backup.mkdir()
            real_mkdtemp = tempfile.mkdtemp
            def temp(*args, **kwargs):
                if kwargs.get("dir") == "/var/lib":
                    return str(backup)
                return real_mkdtemp(*args, **kwargs)
            def copy(tool, *args):
                self.assertEqual(tool, "cp")
                shutil.copy2(*args[-2:])
            with patch.object(config, "trusted"), patch.object(tempfile, "mkdtemp", temp), patch.object(config, "run", copy):
                with patch.object(config, "verify", side_effect=ValueError("bad config")):
                    with self.assertRaises(ValueError):
                        config.replace(target, pending=pending)
                self.assertEqual(target.read_text(), "active")
                self.assertTrue(pending.exists())
                config.replace(target, pending=pending)
                self.assertEqual(target.read_text(), "next")
                self.assertEqual(target.stat().st_mode & 0o777, 0o600)
                self.assertEqual((backup / target.name).read_text(), "active")
                self.assertFalse(pending.exists())

    def test_unsafe_tar_members(self):
        for name, link in [("../outside", ""), ("/absolute", ""), ("link", "../outside")]:
            with tempfile.TemporaryDirectory() as root:
                src = Path(root, "sample.tar")
                stage = Path(root, "stage")
                stage.mkdir()
                with tarfile.open(src, "w") as tar:
                    member = tarfile.TarInfo(name)
                    if link:
                        member.type = tarfile.SYMTYPE
                        member.linkname = link
                    tar.addfile(member)
                with self.assertRaises(ValueError):
                    extract.extract(src, stage)
                self.assertFalse(Path(root, "outside").exists())

    def test_budget(self):
        with tempfile.TemporaryDirectory() as root:
            src = Path(root, "sample.tar")
            with tarfile.open(src, "w") as tar:
                for name in ["a", "b"]:
                    member = tarfile.TarInfo(name)
                    member.size = 3
                    tar.addfile(member, io.BytesIO(b"abc"))
            with patch.object(extract, "LIMIT", 5), self.assertRaises(ValueError):
                extract.extract(src, root)

    def test_numbered_rules(self):
        rules = "[ 1] 22/tcp ALLOW Anywhere\n[ 2] 22/tcp (v6) ALLOW Anywhere (v6)\n"
        for current in [rules, rules.replace("22", "23")]:
            with patch.dict(os.environ), patch("builtins.input", return_value="2"), patch.object(
                subprocess, "check_output", side_effect=[rules, current]
            ), patch.object(subprocess, "run") as call:
                if current == rules:
                    runpy.run_path(str(HELPERS / "ufw.py"))
                    call.assert_called_once_with(["/usr/bin/ufw", "delete", "2"], check=True)
                else:
                    with self.assertRaises(SystemExit):
                        runpy.run_path(str(HELPERS / "ufw.py"))
                    call.assert_not_called()


if __name__ == "__main__":
    unittest.main()
