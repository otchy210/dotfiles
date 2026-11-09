#!/bin/bash
set -eu

cd -- "$(dirname "$0")/.."
command_path="$PWD/bin/empty-files"
base=$(mktemp -d "${TMPDIR:-/tmp}/test-empty-files.XXXXXX")
base=$(cd -- "$base" && pwd -P)
trap 'rm -rf -- "$base"' EXIT
trap 'exit 1' HUP INT TERM
case_count=0

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

fixture() {
    case_count=$((case_count + 1))
    root="$base/case-$case_count"
    target="$root/target"
    mkdir -p "$target/child"
    file="$target/写真 with space"$'\n'"and newline.txt"
    printf contents > "$file"
    chmod 640 "$file"
    printf hidden > "$target/.hidden"
    touch "$target/empty"
    printf nested > "$target/child/nested.txt"
    printf outside > "$root/outside.txt"
    ln -s "$root/outside.txt" "$target/symlink"
    ln -s "$target/child" "$target/directory-link"
    ln "$root/outside.txt" "$target/hardlink"
    mkfifo "$target/fifo"
}

fixture
before=$(stat -f '%i:%p:%z:%m:%c' "$file" "$target/.hidden" "$target/empty" "$target/child/nested.txt")
"$command_path" "$target" > "$root/output"
grep -Fq 'Preview: 2 files, 14 bytes; skipped: 4; errors: 0' "$root/output" || fail preview-summary
[[ "$(stat -f '%i:%p:%z:%m:%c' "$file" "$target/.hidden" "$target/empty" "$target/child/nested.txt")" == "$before" ]] || fail preview-metadata
[[ "$(cat "$file")" == contents ]] || fail preview-contents
printf 'PASS: preview changes nothing\n'

fixture
before=$(stat -f '%i:%p' "$file")
empty_before=$(stat -f '%i:%p:%z:%m:%c' "$target/empty")
"$command_path" --execute "$target" > "$root/output"
grep -Fq 'Emptied: 2 files, 14 bytes; skipped: 4; errors: 0' "$root/output" || fail execute-summary
[[ -f "$file" && ! -s "$file" && ! -s "$target/.hidden" ]] || fail execute-contents
[[ "$(stat -f '%i:%p' "$file")" == "$before" ]] || fail execute-inode-permissions
[[ "$(stat -f '%i:%p:%z:%m:%c' "$target/empty")" == "$empty_before" ]] || fail empty-file-modified
[[ "$(cat "$target/child/nested.txt")" == nested ]] || fail nested-changed
[[ "$(cat "$root/outside.txt")" == outside ]] || fail link-target-changed
[[ -L "$target/symlink" && -L "$target/directory-link" && -p "$target/fifo" ]] || fail links-or-fifo-changed
printf 'PASS: execution preserves names, inode, permissions, and links\n'

fixture
"$command_path" -r --execute "$target" > "$root/output"
grep -Fq 'Emptied: 3 files, 20 bytes; skipped: 4; errors: 0' "$root/output" || fail recursive-summary
[[ ! -s "$target/child/nested.txt" ]] || fail recursive-contents
[[ "$(cat "$root/outside.txt")" == outside ]] || fail recursive-link-target
printf 'PASS: recursive execution\n'

fixture
ln -s "$target" "$root/root-link"
if "$command_path" > "$root/output" 2>&1; then fail missing-argument; fi
for invalid in "$root/root-link" "$root/root-link/" "$file" "$root/missing"; do
    if "$command_path" --execute "$invalid" > "$root/output" 2>&1; then
        fail "accepted invalid input: $invalid"
    fi
done
if "$command_path" --unknown "$target" > "$root/output" 2>&1; then fail unknown-option; fi
if "$command_path" --execute "$target" "$target" > "$root/output" 2>&1; then fail extra-directory; fi
[[ "$(cat "$file")" == contents ]] || fail invalid-input-changed-contents
printf 'PASS: invalid inputs are rejected without changing contents\n'

fixture
mv "$target" "$root/-target"
(cd "$root" && "$command_path" --execute -- -target) > "$root/output"
[[ ! -s "$root/-target/.hidden" ]] || fail leading-hyphen-directory
printf 'PASS: -- supports directory names starting with a hyphen\n'

fixture
TMPDIR="$target" "$command_path" --execute "$target" > "$root/output"
grep -Fq 'Emptied: 2 files, 14 bytes; skipped: 4; errors: 0' "$root/output" || fail temporary-list-in-target
[[ ! -s "$file" ]] || fail temporary-list-blocked-execution
shopt -s nullglob
leftovers=("$target"/empty-files.*)
[[ ${#leftovers[@]} == 0 ]] || fail temporary-list-not-removed
printf 'PASS: temporary list is excluded and removed\n'

fixture
chmod 400 "$file"
if "$command_path" --execute "$target" > "$root/output" 2>&1; then
    fail write-error-exit-status
fi
[[ "$(cat "$file")" == contents ]] || fail readonly-file-changed
[[ ! -s "$target/.hidden" ]] || fail write-error-blocked-other-files
grep -Fq 'errors: 1' "$root/output" || fail write-error-summary
printf 'PASS: write errors return failure while other files are processed\n'

fixture
chmod 000 "$target/child"
if "$command_path" -r --execute "$target" > "$root/output" 2>&1; then
    chmod 700 "$target/child"
    fail traversal-error-exit-status
fi
chmod 700 "$target/child"
[[ "$(cat "$file")" == contents && "$(cat "$target/.hidden")" == hidden ]] || fail traversal-error-changed-contents
printf 'PASS: traversal errors abort before any file contents change\n'

mkdir "$base/empty-directory"
"$command_path" --execute "$base/empty-directory" > "$base/empty-output"
grep -Fq 'Emptied: 0 files, 0 bytes; skipped: 0; errors: 0' "$base/empty-output" || fail empty-directory
"$command_path" --help > "$base/help-output"
grep -Fq 'Usage: empty-files' "$base/help-output" || fail help
printf 'PASS: empty directories and help\n'

# Bash 3.2's %q can escape UTF-8 bytes even in a UTF-8 locale. Check the
# actual output bytes, including control characters that must stay escaped.
mkdir "$base/日本語"
japanese_dir="$base/日本語"
japanese_name='日本語と写真'
control_name=$'改行\n横\t復帰\r制御\001\033\177\\末尾\n'
for test_locale in C ja_JP.UTF-8; do
    printf contents > "$japanese_dir/$japanese_name.mp4"
    printf contents > "$japanese_dir/$control_name"
    LC_ALL="$test_locale" "$command_path" "$japanese_dir" > "$base/japanese-output"
    LC_ALL=C grep -Fqx "Would empty: $japanese_dir/$japanese_name.mp4 (8 bytes)" "$base/japanese-output" || fail "Japanese preview in $test_locale"
    LC_ALL=C grep -Fqx "Would empty: $japanese_dir/"'改行\n横\t復帰\r制御\x01\x1b\x7f\\末尾\n (8 bytes)' "$base/japanese-output" || fail "control-character display in $test_locale"
    [[ "$(cat "$japanese_dir/$japanese_name.mp4")" == contents ]] || fail Japanese-preview-modified-contents
    LC_ALL="$test_locale" "$command_path" --execute "$japanese_dir" > "$base/japanese-output"
    LC_ALL=C grep -Fqx "Emptied: $japanese_dir/$japanese_name.mp4 (8 bytes)" "$base/japanese-output" || fail "Japanese execution in $test_locale"
    [[ -f "$japanese_dir/$japanese_name.mp4" && ! -s "$japanese_dir/$japanese_name.mp4" ]] || fail Japanese-name-or-contents-changed
    [[ -f "$japanese_dir/$control_name" && ! -s "$japanese_dir/$control_name" ]] || fail control-name-or-contents-changed
done
printf 'PASS: Japanese names and escaped control characters in C and UTF-8 locales\n'
