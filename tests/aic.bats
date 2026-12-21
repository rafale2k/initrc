#!/usr/bin/env bats

setup() {
    # Create a temporary directory for mocks
    export MOCK_DIR="$(mktemp -d)"
    export PATH="$MOCK_DIR:$PATH"

    # Unset variables that might interfere
    unset GEMINI_API_KEY
    unset AI_ASSIST_MODEL
}

teardown() {
    # Clean up mock directory
    rm -rf "$MOCK_DIR"
}

@test "Fails if GEMINI_API_KEY is not set and not in llm keys" {
    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    exit 1
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    cat << 'EOF' > "$MOCK_DIR/fzf"
#!/bin/bash
exit 0
EOF
    chmod +x "$MOCK_DIR/fzf"

    cat << 'EOF' > "$MOCK_DIR/llm"
#!/bin/bash
if [[ "$1" == "keys" && "$2" == "list" ]]; then
    echo "openai: ***"
    exit 0
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/llm"

    run ./bin/aic

    [ "$status" -eq 1 ]
    [[ "$output" == *"GEMINI_API_KEY is not detected"* ]]
}

@test "Fails if no changes staged" {
    export GEMINI_API_KEY="dummy_key"

    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    # Return 0 (true) to simulate NO changes
    exit 0
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    run ./bin/aic

    [ "$status" -eq 1 ]
    [[ "$output" == *"No changes staged. (Use 'git add' first)"* ]]
}

@test "Fails if missing required tools" {
    export GEMINI_API_KEY="dummy_key"

    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    # Return 1 to simulate changes are staged
    exit 1
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    # Build an isolated PATH without fzf/llm (host CI may have them installed)
    mkdir -p "$MOCK_DIR/cleanbin" "$MOCK_DIR/empty_home"
    local util util_path
    for util in bash sh dirname id getent cut cat mktemp rm grep head tail; do
        util_path=$(command -v "$util" 2>/dev/null || true)
        [ -n "$util_path" ] && ln -sf "$util_path" "$MOCK_DIR/cleanbin/$util"
    done

    run env HOME="$MOCK_DIR/empty_home" PATH="$MOCK_DIR:$MOCK_DIR/cleanbin" bash ./bin/aic

    [ "$status" -eq 1 ]
    [[ "$output" == *"Required tools (fzf, llm) not found."* ]]
}

@test "Fails if AI fails to generate proposals" {
    export GEMINI_API_KEY="dummy_key"

    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    exit 1
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    cat << 'EOF' > "$MOCK_DIR/fzf"
#!/bin/bash
exit 0
EOF
    chmod +x "$MOCK_DIR/fzf"

    cat << 'EOF' > "$MOCK_DIR/llm"
#!/bin/bash
# Simulating llm failing to generate any output
exit 0
EOF
    chmod +x "$MOCK_DIR/llm"

    run ./bin/aic

    [ "$status" -eq 1 ]
    [[ "$output" == *"All AI models failed"* ]]
}

@test "Outputs proposals directly in non-interactive mode" {
    export GEMINI_API_KEY="dummy_key"

    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    exit 1
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    cat << 'EOF' > "$MOCK_DIR/fzf"
#!/bin/bash
echo "should-not-be-called"
exit 1
EOF
    chmod +x "$MOCK_DIR/fzf"

    cat << 'EOF' > "$MOCK_DIR/llm"
#!/bin/bash
if [[ "$1" == "prompt" ]]; then
    echo "feat(test): proposal 1"
    echo "fix(test): proposal 2"
    echo "chore(test): proposal 3"
    exit 0
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/llm"

    run ./bin/aic

    [ "$status" -eq 0 ]
    [[ "$output" == *"feat(test): proposal 1"* ]]
    [[ "$output" == *"fix(test): proposal 2"* ]]
    [[ "$output" == *"chore(test): proposal 3"* ]]
}

@test "Preserves backslashes in git diff passed to llm" {
    export GEMINI_API_KEY="dummy_key"

    cat << 'EOF' > "$MOCK_DIR/git"
#!/bin/bash
if [[ "$1" == "diff" && "$2" == "--cached" && "$3" == "--quiet" ]]; then
    exit 1
elif [[ "$1" == "diff" && "$2" == "--cached" && -z "$3" ]]; then
    printf '+printf "a\\nb\\tc"\n'
    exit 0
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/git"

    cat << 'EOF' > "$MOCK_DIR/fzf"
#!/bin/bash
exit 0
EOF
    chmod +x "$MOCK_DIR/fzf"

    cat << 'EOF' > "$MOCK_DIR/llm"
#!/bin/bash
if [[ "$1" == "prompt" ]]; then
    cat
    exit 0
fi
exit 0
EOF
    chmod +x "$MOCK_DIR/llm"

    run ./bin/aic

    [ "$status" -eq 0 ]
    [[ "$output" == *'a\nb\tc'* ]]
}
