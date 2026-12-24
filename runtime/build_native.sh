#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
ZIG="${ZIG:-$HOME/.local/bin/zig}"
"$ZIG" test bard_hybrid.zig -O ReleaseSafe
"$ZIG" build-lib bard_hybrid.zig -dynamic -O ReleaseSafe -femit-bin=libbardhybrid-host.so
"$ZIG" build-lib bard_hybrid.zig -dynamic -target aarch64-linux-android -mcpu baseline -O ReleaseSafe -femit-bin=libbardhybrid-arm64-android.so
file libbardhybrid-{host,arm64-android}.so
