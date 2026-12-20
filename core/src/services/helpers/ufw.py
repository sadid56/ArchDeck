"""Choose a live rule number. Never reconstruct rules from ports alone."""
import os
import re
import subprocess

os.environ["LC_ALL"] = "C"
os.environ["PATH"] = "/usr/bin"


def listing():
    return subprocess.check_output(["/usr/bin/ufw", "status", "numbered"], text=True)


raw = listing()
print(raw, flush=True)
numbers = re.findall(r"^\[\s*(\d+)\]", raw, re.M)
if not numbers:
    raise SystemExit("No active numbered rules")
number = input("Enter one rule number to review (blank cancels): ").strip()
if number not in numbers or listing() != raw:
    raise SystemExit("Cancelled, invalid number or rules changed")
subprocess.run(["/usr/bin/ufw", "delete", number], check=True)
