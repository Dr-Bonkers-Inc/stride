#!/bin/bash
# Offline Swift tests. No live pointer actions or changes to Stride settings.
set -euo pipefail
cd "$(dirname "$0")"
./test-mapping.sh
./test-ui.sh
