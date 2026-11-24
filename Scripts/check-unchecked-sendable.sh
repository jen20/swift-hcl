#!/bin/sh
# Fails if a Swift file uses @unchecked Sendable or nonisolated(unsafe).
# Each turns off a check that the compiler makes for data races.
#
# Usage: Scripts/check-unchecked-sendable.sh file...
#
# prek runs it on the Swift files. It uses grep, so the hook needs no
# Python.
grep -nHE '@unchecked[[:space:]]+Sendable|nonisolated\(unsafe\)' "$@"
status=$?
# grep gives 1 if no line matches, 0 if a line matches and 2 for an error.
if [ "$status" -eq 1 ]; then
  exit 0
fi
exit 1
