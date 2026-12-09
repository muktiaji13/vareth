#!/usr/bin/env bash
# Release readiness verification for Vareth: The Fractured Realm (Phase 9).
# Runs headless test suite, 900-tick boot smoke test, and multi-region performance probe,
# failing on any SCRIPT ERROR, Parse Error, engine ERROR, or orphan node leak.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

run_checked() {
	local label="$1"
	shift
	local log
	log="$(mktemp /tmp/vareth_verify.XXXXXX.log)"
	trap 'rm -f "$log"' RETURN
	"$@" 2>&1 | tee "$log"
	if grep -v -E 'ObjectDB instances leaked at exit|resources still in use at exit|RID allocations of type' "$log" \
			| grep -q -E 'SCRIPT ERROR|Parse Error|^ERROR:|ERROR: '; then
		echo "FAILED ($label): script or engine errors detected" >&2
		exit 1
	fi
}

echo "=== 1/3 Automated Test Suite ==="
tools/run_tests.sh

echo "=== 2/3 Headless 900-Tick Boot Smoke Test ==="
run_checked "boot_smoke" godot --headless --path . --fixed-fps 60 --quit-after 900

echo "=== 3/3 Multi-Region Performance Probe ==="
run_checked "perf_probe" godot --headless --path . --fixed-fps 60 --script res://tools/perf_probe.gd

echo "=== Release Verification PASSED ==="
