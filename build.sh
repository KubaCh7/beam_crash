#!/usr/bin/env bash
# runs the tests and packs the mod into dist/
set -euo pipefail
cd "$(dirname "$0")"
python3 tests/generate_jbeam.py
luajit tests/run_tests.lua
luajit tests/body_cases.lua | node tests/jbeam_sim.js
find mod -name '*.json' -print0 | xargs -0 -n1 python3 -m json.tool >/dev/null
mkdir -p dist
rm -f dist/GlobalDestruction.zip
(cd mod && zip -qr ../dist/GlobalDestruction.zip .)
echo "dist/GlobalDestruction.zip"
