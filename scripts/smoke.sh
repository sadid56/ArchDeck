#!/usr/bin/env bash
set -euo pipefail
export GDK_BACKEND=x11 LIBGL_ALWAYS_SOFTWARE=1 WEBKIT_DISABLE_DMABUF_RENDERER=1
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d)
trap 'rmdir "$XDG_RUNTIME_DIR" 2>/dev/null || true' EXIT
dbus-run-session -- xvfb-run -a timeout 45 "$1" --smoke-test
