#!/bin/bash
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
"$dir/lint.sh"
echo "lint ok"
"$dir/test.sh"
echo "test ok"
"$dir/build.sh"
echo "build ok"
