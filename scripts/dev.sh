#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -d build ]]; then
    cmake -B build -S . -DCMAKE_BUILD_TYPE=Debug -DCMAKE_INSTALL_PREFIX=/usr
fi

cmake --build build -j"$(nproc)"

exec python3 - "$ROOT_DIR" <<'PY'
import os
import signal
import subprocess
import sys
import time

root = sys.argv[1]
bin_path = os.path.join(root, "build", "bin", "archdeck")
watch_exts = (".cpp", ".h", ".hpp")


def snapshot():
    mtimes = {}
    cmake_file = os.path.join(root, "CMakeLists.txt")
    if os.path.exists(cmake_file):
        mtimes[cmake_file] = os.stat(cmake_file).st_mtime_ns
    src_dir = os.path.join(root, "src")
    for dirpath, _, filenames in os.walk(src_dir):
        for name in filenames:
            if name.endswith(watch_exts):
                full = os.path.join(dirpath, name)
                try:
                    mtimes[full] = os.stat(full).st_mtime_ns
                except FileNotFoundError:
                    pass
    return mtimes


def start_app():
    env = os.environ.copy()
    if "QT_LOGGING_RULES" not in env and not os.path.exists("/usr/share/applications/archdeck.desktop"):
        env["QT_LOGGING_RULES"] = "qt.qpa.services.warning=false"
    return subprocess.Popen([bin_path, "--dev"], env=env)


proc = start_app()
last = snapshot()


def shutdown(_signum, _frame):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
    sys.exit(0)


signal.signal(signal.SIGINT, shutdown)
signal.signal(signal.SIGTERM, shutdown)

print("[dev] Running ArchDeck (--dev). QML reloads live; C++ changes auto-rebuild & restart.", flush=True)

while True:
    time.sleep(0.5)
    current = snapshot()
    if current != last:
        last = current
        print("[dev] C++/CMake change detected, rebuilding...", flush=True)
        res = subprocess.run(["cmake", "--build", "build", "-j", str(os.cpu_count() or 4)], cwd=root)
        if res.returncode == 0:
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
            proc = start_app()
            print("[dev] Restarted ArchDeck (--dev).", flush=True)
        else:
            print("[dev] Build failed; keeping previous instance running until fixed.", flush=True)
    elif proc.poll() is not None:
        print(f"[dev] ArchDeck exited with code {proc.returncode}.", flush=True)
        sys.exit(proc.returncode)
PY
