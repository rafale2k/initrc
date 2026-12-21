#!/usr/bin/env bats

setup() {
    export OLD_HOME="$HOME"
    export HOME="$(mktemp -d)"

    source common/_backup.sh
}

teardown() {
    rm -rf "$HOME"
    export HOME="$OLD_HOME"
}

@test "bu diff error path: no backup found" {
    local test_file="$HOME/test_no_backup.txt"
    echo "test content" > "$test_file"

    run bu diff "$test_file"

    [ "$status" -eq 0 ]
    [[ "$output" == *"❌ No backup found for $test_file"* ]]
}

@test "bu backs up relative filename with extension and restores after deletion" {
    local orig_pwd="$PWD"
    cd "$HOME"
    echo "original content" > "sample.conf"

    run bu "sample.conf"
    [ "$status" -eq 0 ]
    [[ "$output" == *"✅ Backup created:"* ]]

    rm -f "sample.conf"
    [ ! -e "sample.conf" ]

    run bash -c "export HOME='$HOME'; source '$orig_pwd/common/_backup.sh'; echo y | bu restore '$HOME/sample.conf'"
    [ "$status" -eq 0 ]
    [ -f "$HOME/sample.conf" ]
    [ "$(cat "$HOME/sample.conf")" = "original content" ]

    cd "$orig_pwd"
}
