#!/bin/bash
# Keep the historical entry point and positional COMMIT [DIR] interface.
exec python3 "$(dirname "$0")/gate.py" "$@"
