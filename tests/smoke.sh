#!/usr/bin/env bash
set -eu
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
QT_QUICK_BACKEND=software QT_QPA_PLATFORM=offscreen timeout 6s "$1" >"$log" 2>&1 || status=$?
cat "$log"
test "$status" = 124
! grep -E 'failed to load component|ReferenceError|TypeError|Cannot assign to non-existent property|is not a type' "$log"
