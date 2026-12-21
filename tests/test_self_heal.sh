#!/bin/bash

# Setup a clean environment for testing
export HOME
HOME=$(mktemp -d)
trap 'rm -rf "$HOME"' EXIT
unset XDG_CACHE_HOME

export DOTPATH
DOTPATH="$(pwd)"

# Create a temporary directory for isolation
MOCK_HOME="$(mktemp -d)"
export HOME="$MOCK_HOME"
export XDG_CACHE_HOME="$MOCK_HOME/.cache"
mkdir -p "$XDG_CACHE_HOME/dotfiles"

cleanup() {
    rm -rf "$MOCK_HOME"
}
trap cleanup EXIT

# shellcheck source=/dev/null
source scripts/self_heal.sh

# Mock commands for testing
# shellcheck disable=SC2329
command() {
    if [[ "$1" == "-v" ]]; then
        local tool
        for tool in "${MOCK_MISSING_TOOLS[@]}"; do
            if [[ "$tool" == "$2" ]]; then
                return 1
            fi
        done
        return 0
    fi
    builtin command "$@"
}

# shellcheck disable=SC2329
hash() {
    local arg
    for arg in "$@"; do
        for tool in "${MOCK_MISSING_TOOLS[@]}"; do
            if [[ "$tool" == "$arg" ]]; then
                return 1
            fi
        done
    done
    return 0
}

# shellcheck disable=SC2329
date() {
    if [[ "$1" == "+%s" ]]; then
        echo "${MOCK_DATE:-1000000}"
    else
        builtin command date "$@"
    fi
}

# Test cases
test_no_missing_tools() {
    MOCK_MISSING_TOOLS=()
    MOCK_DATE=1000000

    # clean up
    rm -f "$XDG_CACHE_HOME/dotfiles/last_check" "$XDG_CACHE_HOME/dotfiles/dcheck_report"

    dcheck --force

    # wait for background process
    sleep 0.2

    if [[ -f "$XDG_CACHE_HOME/dotfiles/dcheck_report" ]]; then
        echo "FAIL: Report file created when no tools are missing"
        return 1
    fi

    if [[ ! -f "$XDG_CACHE_HOME/dotfiles/last_check" ]]; then
        echo "FAIL: Cache file not created"
        return 1
    fi

    echo "PASS: test_no_missing_tools"
}

test_missing_tools() {
    MOCK_MISSING_TOOLS=("eza" "bat")
    MOCK_DATE=1000000

    # mock install_functions.sh in a separate temp directory to avoid modifying the real source tree
    local TEMP_DOTPATH
    TEMP_DOTPATH="$(mktemp -d)"
    mkdir -p "$TEMP_DOTPATH/scripts"

    cat << 'INNER_EOF' > "$TEMP_DOTPATH/scripts/install_functions.sh"
install_all_packages() {
    echo "mocked install"
}
INNER_EOF

    # temporarily change DOTPATH
    local OLD_DOTPATH="$DOTPATH"
    export DOTPATH="$TEMP_DOTPATH"

    # clean up
    rm -f "$XDG_CACHE_HOME/dotfiles/last_check" "$XDG_CACHE_HOME/dotfiles/dcheck_report"

    dcheck --force

    # wait for background process
    sleep 0.3

    # restore DOTPATH
    export DOTPATH="$OLD_DOTPATH"
    rm -rf "$TEMP_DOTPATH"

    if [[ ! -f "$XDG_CACHE_HOME/dotfiles/dcheck_report" ]]; then
        echo "FAIL: Report file not created when tools are missing"
        return 1
    fi

    local content
    content=$(cat "$XDG_CACHE_HOME/dotfiles/dcheck_report")
    if ! echo "$content" | grep -q "failed:eza"; then
        echo "FAIL: 'failed:eza' not found in report (got: $content)"
        return 1
    fi

    if ! echo "$content" | grep -q "failed:bat"; then
        echo "FAIL: 'failed:bat' not found in report (got: $content)"
        return 1
    fi

    if [[ -f "$XDG_CACHE_HOME/dotfiles/last_check" ]]; then
        echo "FAIL: Cache file should not be updated when tools remain missing"
        return 1
    fi

    echo "PASS: test_missing_tools"
}

test_cache_hit() {
    MOCK_MISSING_TOOLS=()
    MOCK_DATE=1000000

    # clean up and pre-seed cache file
    rm -f "$XDG_CACHE_HOME/dotfiles/last_check" "$XDG_CACHE_HOME/dotfiles/dcheck_report"
    echo "999900" > "$XDG_CACHE_HOME/dotfiles/last_check"

    # This shouldn't run because within threshold (100)
    dcheck

    # wait for background process (if it incorrectly runs)
    sleep 0.2

    # the cache shouldn't have been updated because we hit the cache
    local cache_content
    cache_content=$(cat "$XDG_CACHE_HOME/dotfiles/last_check")
    if [[ "$cache_content" != "999900" ]]; then
        echo "FAIL: Cache file updated when it shouldn't be"
        return 1
    fi

    echo "PASS: test_cache_hit"
}

test_cache_miss() {
    MOCK_MISSING_TOOLS=()
    MOCK_DATE=1000000

    # clean up and pre-seed cache file
    rm -f "$XDG_CACHE_HOME/dotfiles/last_check" "$XDG_CACHE_HOME/dotfiles/dcheck_report"
    echo "100000" > "$XDG_CACHE_HOME/dotfiles/last_check" # older than threshold (3600)

    dcheck

    # wait for background process
    sleep 0.2

    # the cache should have been updated
    local cache_content
    cache_content=$(cat "$XDG_CACHE_HOME/dotfiles/last_check")
    if [[ "$cache_content" != "1000000" ]]; then
        echo "FAIL: Cache file not updated"
        return 1
    fi

    echo "PASS: test_cache_miss"
}

# Run tests
fails=0
test_no_missing_tools || fails=$((fails + 1))
test_missing_tools || fails=$((fails + 1))
test_cache_hit || fails=$((fails + 1))
test_cache_miss || fails=$((fails + 1))

if [[ $fails -gt 0 ]]; then
    echo "$fails tests failed."
    exit 1
else
    echo "All tests passed!"
fi
