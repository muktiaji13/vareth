#!/usr/bin/env bash
# Runs the full headless test suite and fails on test failures OR any script error.
# Usage: tools/run_tests.sh [filter]
set -u
cd "$(dirname "$0")/.."
LOG="$(mktemp "${TMPDIR:-/tmp}/vareth_tests.XXXXXX.log")"
godot --headless --path . --fixed-fps 60 --script res://tests/run_tests.gd ${1:+-- "$1"} > "$LOG" 2>&1
CODE=$?
# Engine shutdown diagnostics about resources still referenced at exit (the test runner keeps a
# static navmesh alive) are not test problems; every other ERROR — including RID leaks — fails.
ERRORS='SCRIPT ERROR|Parse Error|^ERROR'
IGNORED='still in use at exit|Pages in use exist at exit'
grep -E "^FAIL|FAILURE|Ran |$ERRORS" "$LOG" | grep -vE "$IGNORED"
if grep -E "$ERRORS" "$LOG" | grep -vqE "$IGNORED"; then
	echo "Script or engine errors found in $LOG"
	exit 1
fi
exit $CODE
