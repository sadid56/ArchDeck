#!/usr/bin/env bash
set -eu
log=$(mktemp)
home_dir=$(mktemp -d)
trap 'rm -rf "$log" "$home_dir"' EXIT
status=0
HOME="$home_dir" \
XDG_CONFIG_HOME="$home_dir/config" \
XDG_DATA_HOME="$home_dir/data" \
XDG_RUNTIME_DIR="$home_dir/runtime" \
QT_QUICK_BACKEND=software \
QT_QPA_PLATFORM=offscreen \
timeout 6s "$1" >"$log" 2>&1 || status=$?
echo "smoke exit status: $status"
cat "$log"
test "$status" = 124
! grep -E 'failed to load component|ReferenceError|TypeError|Cannot assign to non-existent property|is not a type' "$log"
