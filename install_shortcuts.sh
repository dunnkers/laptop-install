#!/bin/bash
# Builds and imports the Shortcuts in shortcuts/ (they sync to the iPhone via iCloud).
# Skips a shortcut that is already installed (importing again adds a duplicate).
# To update one, delete it in Shortcuts first, or run its build script with --open.

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

echo "Setting up Shortcuts..."

if shortcuts list | grep -qx "Convert to Markdown"; then
	echo "✓ 'Convert to Markdown' shortcut already installed."
else
	"${SCRIPT_DIR}/shortcuts/build-convert-to-markdown" --open
fi
