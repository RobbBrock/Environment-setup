#!/usr/bin/env bash
# Fail if macOS/Pi update-packages are still identical to Ubuntu (regression guard).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
u="$ROOT/os/ubuntu/bin/update-packages"
m="$ROOT/os/macos/bin/update-packages"
p="$ROOT/os/raspberry-pi/bin/update-packages"
fail=0
if cmp -s "$u" "$m"; then echo "DRIFT FAIL: macos update-packages identical to ubuntu"; fail=1; else echo "OK macos differs"; fi
if cmp -s "$u" "$p"; then echo "DRIFT FAIL: pi update-packages identical to ubuntu"; fail=1; else echo "OK pi differs"; fi
# macOS must not call apt-get
if grep -q 'apt-get' "$m"; then echo "DRIFT FAIL: macos update-packages still references apt-get"; fail=1; else echo "OK macos has no apt-get"; fi
exit "$fail"
