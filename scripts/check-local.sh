#!/bin/bash
# Build and test everything. Run from any directory.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/use-xcode.sh
set -x
swift build
swift test
swift run -c release hackerz-sim
