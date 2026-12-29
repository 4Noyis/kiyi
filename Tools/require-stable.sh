#!/bin/bash
# Reject non-production checkouts and stale or mismatched release products.
set -euo pipefail
cd "$(dirname "$0")/.."
exec python3 Tools/update_policy.py stable "$@"
