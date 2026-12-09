#!/usr/bin/env bash
# Runs the full headless test suite and fails on test failures OR any script error.
# Usage: tools/run_tests.sh [filter]
set -u
cd "$(dirname "$0")/.."
LOG="${TMPDIR:-/tmp}/vareth_tests.log"
godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd ${1:+-- "$1"} > "$LOG" 2>&1
CODE=$?
grep -E "^FAIL|FAILURE|Ran |SCRIPT ERROR|Parse Error" "$LOG"
if grep -qE "SCRIPT ERROR|Parse Error" "$LOG"; then
	echo "Script errors found in $LOG"
	exit 1
fi
exit $CODE
