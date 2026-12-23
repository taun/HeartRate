#!/bin/sh
# Runs HeartRateKit's tests. Extra arguments go to swift test, e.g. scripts/test.sh --filter History
set -eu
cd "$(dirname "$0")/.."
swift test --package-path Packages/HeartRateKit --scratch-path "${TMPDIR:-/tmp}/heartrate-kit" "$@"
