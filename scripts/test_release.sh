#!/bin/bash
# Runs the full test suite including opt-in integration tests.
# Use before bumping the version or creating a release tag.
set -e
cd "$(dirname "$0")/.."
KEYKODE_RUN_INTEGRATION_TESTS=1 swift test "$@"
