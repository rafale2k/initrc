#!/bin/bash
set -euo pipefail

# Verify global command links installed by initrc (shared by Linux & macOS CI jobs)
export PATH="$HOME/bin:$PATH"

if [ "$(uname)" = "Darwin" ]; then
    [ -d "/opt/homebrew/bin" ] && export PATH="/opt/homebrew/bin:$PATH"
    [ -d "/usr/local/bin" ] && export PATH="/usr/local/bin:$PATH"
fi

echo "Current PATH: $PATH"
echo "--- Checking Tools ---"

for tool in eza bat fd; do
    if command -v "$tool" >/dev/null 2>&1 || [ -x "$HOME/bin/$tool" ]; then
        echo "✅ $tool found"
    else
        echo "❌ $tool not found"
        ls -la "$HOME/bin" || echo "bin directory missing"
        exit 1
    fi
done

if [ -x "$HOME/bin/ginv" ]; then
    echo "✅ ginv found"
else
    echo "❌ ginv not found or not executable"
    exit 1
fi
